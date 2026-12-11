-- Apply after your existing schema.sql. Safe to rerun.
begin;
create table if not exists public.approved_doctors (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.approved_doctors enable row level security;
revoke all on public.approved_doctors from anon, authenticated;
grant select on public.approved_doctors to authenticated;
drop policy if exists doctor_ids on public.approved_doctors;
-- Contains only approved account UUIDs, never patient health data.
create policy doctor_ids on public.approved_doctors for select to authenticated using (true);

create table if not exists public.doctor_patients (
  doctor_id uuid not null references public.approved_doctors(user_id) on delete cascade,
  patient_id uuid not null references auth.users(id) on delete cascade,
  primary key (doctor_id, patient_id),
  check (doctor_id <> patient_id)
);
alter table public.doctor_patients enable row level security;
revoke all on public.doctor_patients from anon, authenticated;
grant select, insert, delete on public.doctor_patients to authenticated;
drop policy if exists read_links on public.doctor_patients;
drop policy if exists patient_share on public.doctor_patients;
drop policy if exists patient_revoke on public.doctor_patients;
create policy read_links on public.doctor_patients for select to authenticated
  using (patient_id = auth.uid() or doctor_id = auth.uid());
create policy patient_share on public.doctor_patients for insert to authenticated
  with check (patient_id = auth.uid());
create policy patient_revoke on public.doctor_patients for delete to authenticated
  using (patient_id = auth.uid());

-- A separate table preserves medicine names, prescribed dose and scheduled time
-- even after the patient edits or deletes a medicine. No new data is fabricated
-- for days before an alarm was scheduled.
create table if not exists public.medicine_doses (
  id integer generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  medicine_id integer not null,
  medicine_name text not null check (char_length(medicine_name) between 1 and 100),
  dose text not null check (char_length(dose) between 1 and 100),
  day date not null,
  scheduled_at timestamptz not null,
  status text not null default 'pending' check (status in ('pending','taken','skipped')),
  recorded_at timestamptz,
  unique(user_id, medicine_id, day),
  check ((status = 'pending' and recorded_at is null) or
         (status <> 'pending' and recorded_at is not null))
);
alter table public.medicine_doses enable row level security;
revoke all on public.medicine_doses from anon, authenticated;
grant select, insert, delete on public.medicine_doses to authenticated;
grant update(status, recorded_at) on public.medicine_doses to authenticated;
grant usage, select on sequence public.medicine_doses_id_seq to authenticated;
drop policy if exists patient_doses_read on public.medicine_doses;
drop policy if exists patient_doses_insert on public.medicine_doses;
drop policy if exists patient_doses_update on public.medicine_doses;
drop policy if exists patient_doses_delete_future on public.medicine_doses;
drop policy if exists doctor_doses_read on public.medicine_doses;
create policy patient_doses_read on public.medicine_doses for select to authenticated
  using (user_id = auth.uid());
create policy patient_doses_insert on public.medicine_doses for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending' and exists (
    select 1 from public.medicines m where m.id = medicine_id and m.user_id = auth.uid()));
create policy patient_doses_update on public.medicine_doses for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and status in ('taken','skipped'));
create policy patient_doses_delete_future on public.medicine_doses for delete to authenticated
  using (user_id = auth.uid() and status = 'pending' and scheduled_at > now());
create policy doctor_doses_read on public.medicine_doses for select to authenticated
  using (exists (select 1 from public.doctor_patients dp
    where dp.patient_id = medicine_doses.user_id and dp.doctor_id = auth.uid()));
drop policy if exists doctor_linked_profiles on public.profiles;
create policy doctor_linked_profiles on public.profiles for select to authenticated
  using (exists (select 1 from public.doctor_patients dp
    where dp.patient_id = profiles.user_id and dp.doctor_id = auth.uid()));
commit;
-- Approve a doctor only as the database administrator, using a verified account:
-- insert into public.approved_doctors(user_id) values ('DOCTOR_USER_UUID') on conflict do nothing;
