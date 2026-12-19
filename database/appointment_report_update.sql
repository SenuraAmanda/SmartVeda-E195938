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
