-- الخطوة 10: الحضور والانصراف (سجل واحد لكل موظف في اليوم)
create table if not exists attendance (
  id bigserial primary key,
  employee text not null,
  day date not null,
  check_in timestamptz not null,
  check_out timestamptz,
  unique (employee, day)
);

alter table attendance enable row level security;

drop policy if exists staff on attendance;
create policy staff on attendance for all to authenticated using (true) with check (true);

grant select, insert, update, delete on attendance to authenticated;
grant usage, select on sequence attendance_id_seq to authenticated;
