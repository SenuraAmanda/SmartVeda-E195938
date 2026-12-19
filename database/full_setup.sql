-- SmartVeda: run for a fresh project or matching existing schema.
-- Run once in the SQL editor of a NEW Supabase project.
begin;
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(full_name) between 1 and 100),
  step_goal integer not null default 10000 check (step_goal between 100 and 100000)
);
create table if not exists public.medicines (
  id integer generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 100),
  dose text not null check (char_length(dose) between 1 and 100),
  hour integer not null check (hour between 0 and 23),
  minute integer not null check (minute between 0 and 59)
);
create table if not exists public.dose_logs (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  medicine_id integer not null references public.medicines(id) on delete cascade,
  day date not null,
  primary key (user_id, medicine_id, day)
);
create table if not exists public.vitals (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('Weight','Heart rate','Blood pressure','Water intake')),
  value text not null check (char_length(value) between 1 and 50),
  created_at timestamptz not null default now()
);
create table if not exists public.appointments (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 100),
  scheduled_at timestamptz not null,
  notes text not null default '' check (char_length(notes) <= 500)
);
create table if not exists public.daily_steps (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  day date not null,
  steps integer not null check (steps >= 0),
  primary key (user_id, day)
);
-- Row-level security: an authenticated account can only access its own data.
do $$
declare t text;
begin
  foreach t in array array['profiles','medicines','dose_logs','vitals','appointments','daily_steps'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
    execute format('drop policy if exists own_rows on public.%I', t);
    execute format('create policy own_rows on public.%I for all to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id)', t);
  end loop;
end $$;
-- Prevent dose logging against another account's medicine.
drop policy if exists own_rows on public.dose_logs;
create policy own_rows on public.dose_logs for all to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id and exists (select 1 from public.medicines m where m.id = medicine_id and m.user_id = auth.uid()));
grant usage, select on sequence public.medicines_id_seq, public.vitals_id_seq, public.appointments_id_seq to authenticated;
commit;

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

-- Run after full_setup.sql (or the previous medicine_alarm_doctor.sql).
begin;
alter table public.medicines add column if not exists condition_name text not null default '' check (char_length(condition_name)<=100);
alter table public.medicines add column if not exists frequency text not null default 'daily' check (frequency in ('daily','weekly','monthly','custom'));
alter table public.medicines add column if not exists weekly_days integer[] not null default '{}' check (weekly_days <@ array[1,2,3,4,5,6,7]);
alter table public.medicines add column if not exists monthly_day integer not null default 1 check (monthly_day between 1 and 31);
alter table public.medicines add column if not exists custom_days date[] not null default '{}' check (cardinality(custom_days)<=60);
alter table public.medicines add column if not exists schedule_start date;
alter table public.medicines add column if not exists stock_quantity integer check (stock_quantity between 0 and 1000000);
alter table public.medicines add column if not exists units_per_dose integer not null default 1 check (units_per_dose between 1 and 1000000);
alter table public.medicines add column if not exists low_stock_threshold integer not null default 5 check (low_stock_threshold between 0 and 1000000);
alter table public.medicine_doses add column if not exists units_per_dose integer not null default 1 check (units_per_dose between 1 and 1000000);
alter table public.medicine_doses add column if not exists stock_debited integer not null default 0 check (stock_debited>=0);
-- Private profile: existing doctor profile-sharing policy does not expose these fields.
create table if not exists public.profile_health (
 user_id uuid primary key references auth.users(id) on delete cascade,
 height_cm numeric check (height_cm between 30 and 300),
 weight_kg numeric check (weight_kg between 2 and 500),
 blood_group text check (blood_group in ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
 water_goal_ml integer check (water_goal_ml between 100 and 10000)
);
alter table public.profile_health enable row level security;
revoke all on public.profile_health from anon, authenticated;
grant select, insert, update, delete on public.profile_health to authenticated;
drop policy if exists own_health on public.profile_health;
create policy own_health on public.profile_health for all to authenticated
 using (user_id=auth.uid()) with check (user_id=auth.uid());

-- Update inventory in the same transaction as dose confirmation.
-- Replays of the same status never subtract stock twice.
create or replace function public.apply_dose_stock()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
 available integer;
 amount integer;
begin
 if TG_OP = 'INSERT' then
   new.stock_debited := 0;
   select m.units_per_dose into amount from public.medicines m
     where m.id=new.medicine_id and m.user_id=new.user_id;
   if found then new.units_per_dose := amount; end if;
   return new;
 end if;
 if old.status = new.status then return new; end if;
 select m.stock_quantity into available from public.medicines m
   where m.id=new.medicine_id and m.user_id=new.user_id for update;
 if not found or available is null then
   new.stock_debited := 0;
   return new;
 end if;
 if new.status='taken' and old.status<>'taken' then
   amount := least(available,new.units_per_dose);
   update public.medicines set stock_quantity=stock_quantity-amount
    where id=new.medicine_id and user_id=new.user_id;
   new.stock_debited := amount;
 elsif old.status='taken' and new.status<>'taken' then
   update public.medicines set stock_quantity=least(1000000,stock_quantity+old.stock_debited)
    where id=new.medicine_id and user_id=new.user_id;
   new.stock_debited := 0;
 end if;
 return new;
end;
$$;
revoke all on function public.apply_dose_stock() from public, anon, authenticated;
drop trigger if exists dose_stock_insert on public.medicine_doses;
create trigger dose_stock_insert before insert on public.medicine_doses
 for each row execute function public.apply_dose_stock();
drop trigger if exists dose_stock_update on public.medicine_doses;
create trigger dose_stock_update before update of status on public.medicine_doses
 for each row execute function public.apply_dose_stock();
commit;

-- Run after the health_stock_update.sql migration.
-- Preserve all existing medicines and dose history; do not drop tables.
begin;
alter table public.medicines
 add column if not exists dose_times integer[]
 check (dose_times is null or (
   cardinality(dose_times) between 1 and 6
   and array_position(dose_times, null::integer) is null
   and 0 <= all(dose_times)
   and 1440 > all(dose_times)
 ));
update public.medicines
 set dose_times = array[hour * 60 + minute]
 where dose_times is null;

-- Allow multiple separate doses on a single calendar day.
alter table public.medicine_doses
 drop constraint if exists medicine_doses_user_id_medicine_id_day_key;
create unique index if not exists medicine_doses_user_medicine_time_idx
 on public.medicine_doses (user_id, medicine_id, scheduled_at);
commit;

-- Apply after the existing SmartVeda database migrations.
-- Adds appointment reminder offsets and optional sharing by exact doctor email.
begin;
alter table public.appointments
 add column if not exists reminder_minutes integer not null default 0
 check (reminder_minutes in (0,15,30,60,1440));

-- No patient data is disclosed by this RPC. Only the current patient
-- can grant access, and only to an administrator-approved doctor.
create or replace function public.share_report_with_doctor_email(doctor_email text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  doctor uuid;
begin
  if caller is null or doctor_email is null or length(doctor_email) > 320 then
    return false;
  end if;
  select u.id into doctor
  from auth.users u join public.approved_doctors a on a.user_id = u.id
  where lower(u.email) = lower(btrim(doctor_email))
    and u.email_confirmed_at is not null
    and u.id <> caller;
  if doctor is null then return false; end if;
  insert into public.doctor_patients(doctor_id, patient_id)
    values (doctor, caller) on conflict do nothing;
  return true;
end;
$$;
revoke all on function public.share_report_with_doctor_email(text) from public, anon, authenticated;
grant execute on function public.share_report_with_doctor_email(text) to authenticated;

-- Only return email addresses of doctors already linked to this patient.
create or replace function public.my_shared_doctors()
returns table(doctor_id uuid, doctor_email text)
language sql stable security definer set search_path = '' as $$
  select dp.doctor_id, u.email::text
  from public.doctor_patients dp
  join auth.users u on u.id = dp.doctor_id
  where dp.patient_id = auth.uid()
  order by u.email;
$$;
revoke all on function public.my_shared_doctors() from public, anon, authenticated;
grant execute on function public.my_shared_doctors() to authenticated;
commit;
notify pgrst, 'reload schema';
