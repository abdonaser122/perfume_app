-- الخطوة 6: المشتريات (كل إضافة كمية بتتعمل من هنا بس)
create table if not exists purchases (
  id         bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  kind       text not null check (kind in ('oil', 'bottle', 'custom')),
  name       text not null,
  amount     numeric not null check (amount > 0),
  by         text not null default ''
);

alter table purchases enable row level security;
drop policy if exists staff on purchases;
create policy staff on purchases for all to authenticated using (true) with check (true);
grant select, insert, update, delete on purchases to authenticated;

-- إضافة كمية: الزيت بالجرام، والأزايز والأصناف بالعدد
create or replace function add_purchase(p_kind text, p_name text, p_amount numeric, p_by text)
returns void language plpgsql as $$
begin
  if p_amount is null or p_amount <= 0 then raise exception 'الكمية لازم تكون أكبر من صفر'; end if;
  if p_kind = 'oil' then
    insert into oils (base, grams) values (p_name, p_amount)
      on conflict (base) do update set grams = oils.grams + excluded.grams;
  elsif p_kind = 'bottle' then
    insert into inv_items (tab, name, color, icon, price, qty)
      values ('bottle', p_name,
        coalesce((select color from inv_tabs where id = 'bottle'), 4279592384),
        coalesce((select icon from inv_tabs where id = 'bottle'), 'bottle'), 0, p_amount)
      on conflict (tab, name) do update set qty = inv_items.qty + excluded.qty;
  elsif p_kind = 'custom' then
    update inv_items set qty = qty + p_amount where tab = 'custom' and name = p_name;
    if not found then raise exception 'الصنف مش موجود'; end if;
  else
    raise exception 'نوع الإضافة مش معروف';
  end if;
  insert into purchases (kind, name, amount, by) values (p_kind, p_name, p_amount, p_by);
end $$;
