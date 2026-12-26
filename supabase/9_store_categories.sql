-- الخطوة 9: أقسام المتجر الجديدة (تونة وجيفت)، كل قسم جدول منفصل
create table if not exists tuna_items (
  name text primary key,
  price numeric not null default 0 check (price >= 0),
  size int,
  qty numeric not null default 0,
  created_at timestamptz default now()
);
create table if not exists gift_items (
  name text primary key,
  price numeric not null default 0 check (price >= 0),
  size int,
  qty numeric not null default 0,
  created_at timestamptz default now()
);

alter table tuna_items enable row level security;
alter table gift_items enable row level security;

drop policy if exists staff on tuna_items;
create policy staff on tuna_items for all to authenticated using (true) with check (true);
drop policy if exists staff on gift_items;
create policy staff on gift_items for all to authenticated using (true) with check (true);

grant select, insert, update, delete on tuna_items, gift_items to authenticated;
