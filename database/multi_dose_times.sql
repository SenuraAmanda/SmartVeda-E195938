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
