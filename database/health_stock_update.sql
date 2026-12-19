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
