-- Read-only diagnostic: missing tables/columns will appear as MISSING.
with required(table_name, column_name) as (
  values ('profiles','user_id'), ('profiles','full_name'), ('profiles','step_goal'),
    ('approved_doctors','user_id'), ('doctor_patients','doctor_id'),
    ('doctor_patients','patient_id'), ('profile_health','user_id'),
    ('profile_health','height_cm'), ('profile_health','weight_kg'),
    ('profile_health','blood_group'), ('profile_health','water_goal_ml'),
    ('medicines','user_id'), ('medicines','hour'), ('medicines','minute'),
    ('medicines','dose_times'), ('medicines','stock_quantity'),
    ('medicine_doses','user_id'), ('medicine_doses','day'),
    ('medicine_doses','scheduled_at'), ('medicine_doses','status'),
    ('medicine_doses','stock_debited'), ('vitals','user_id'),
    ('vitals','kind'), ('vitals','value'), ('vitals','created_at'),
    ('daily_steps','user_id'), ('daily_steps','day'), ('daily_steps','steps'),
    ('appointments','user_id')
)
select r.table_name, r.column_name,
  case when c.column_name is null then 'MISSING' else 'OK' end as status
from required r
left join information_schema.columns c
 on c.table_schema='public' and c.table_name=r.table_name
 and c.column_name=r.column_name
order by status, r.table_name, r.column_name;
