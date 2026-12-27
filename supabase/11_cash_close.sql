-- الخطوة 11: إغلاق اليوم للخزنة (المتوقع مقابل الفعلي لكل طريقة دفع)
create table if not exists cash_closes (
  id bigserial primary key,
  day date not null,
  created_at timestamptz not null default now(),
  by text,
  expected jsonb not null,
  counted jsonb not null,
  diff numeric not null default 0
);

alter table cash_closes enable row level security;

drop policy if exists staff on cash_closes;
create policy staff on cash_closes for all to authenticated using (true) with check (true);

grant select, insert, update, delete on cash_closes to authenticated;
grant usage, select on sequence cash_closes_id_seq to authenticated;
