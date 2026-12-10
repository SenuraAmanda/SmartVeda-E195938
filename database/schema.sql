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
