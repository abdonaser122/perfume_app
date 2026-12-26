-- الخطوة 5: تابات الجرد (شغّل الملف ده مرة واحدة من SQL Editor قبل تحديث التطبيق)
create table if not exists inv_tabs (
  id    text primary key check (id in ('oil', 'bottle', 'custom')),
  name  text not null,
  color bigint not null,
  icon  text not null
);

create table if not exists inv_items (
  tab   text not null check (tab in ('oil', 'bottle', 'custom')),
  name  text not null,
  color bigint not null,
  icon  text not null,
  price numeric not null default 0 check (price >= 0),
  qty   numeric not null default 0 check (qty >= 0),
  primary key (tab, name)
);

do $$
declare t text;
begin
  foreach t in array array['inv_tabs', 'inv_items'] loop
    execute format('alter table %I enable row level security', t);
    execute format('drop policy if exists staff on %I', t);
    execute format('create policy staff on %I for all to authenticated using (true) with check (true)', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
  end loop;
end $$;

-- لو اسم العطر اتغير، لون وسعر الزيت بيتنقلوا معاه
create or replace function move_oil_style() returns trigger language plpgsql as $$
declare old_name text; new_name text;
begin
  if tg_table_name = 'oils' then old_name := old.base; new_name := new.base;
  else old_name := old.name; new_name := new.name;
  end if;
  if old_name <> new_name then
    delete from inv_items where tab = 'oil' and name = new_name
      and exists (select 1 from inv_items where tab = 'oil' and name = old_name);
    update inv_items set name = new_name where tab = 'oil' and name = old_name;
  end if;
  return new;
end $$;

drop trigger if exists oil_renamed on oils;
create trigger oil_renamed after update on oils for each row execute function move_oil_style();
drop trigger if exists name_renamed on names;
create trigger name_renamed after update on names for each row execute function move_oil_style();

-- النسخ الاحتياطي والاسترجاع يشملوا الجدولين الجداد
create or replace function backup_data() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform require_admin();
  return jsonb_build_object('app', 'perfume', 'version', 1, 'at', now(),
    'oils', coalesce((select jsonb_agg(to_jsonb(t)) from oils t), '[]'),
    'names', coalesce((select jsonb_agg(to_jsonb(t)) from names t), '[]'),
    'products', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from products t), '[]'),
    'sales', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from sales t), '[]'),
    'expenses', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from expenses t), '[]'),
    'ledger', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from ledger t), '[]'),
    'history', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from history t), '[]'),
    'inv_tabs', coalesce((select jsonb_agg(to_jsonb(t)) from inv_tabs t), '[]'),
    'inv_items', coalesce((select jsonb_agg(to_jsonb(t)) from inv_items t), '[]'));
end $$;

create or replace function restore_data(p jsonb) returns void language plpgsql security definer set search_path = public as $$
declare t text;
begin
  perform require_admin();
  if p->>'app' is distinct from 'perfume' then raise exception 'ده مش ملف نسخة احتياطية'; end if;
  foreach t in array array['oils','names','products','sales','expenses','ledger','history'] loop
    if jsonb_typeof(p->t) is distinct from 'array' then raise exception 'ملف النسخة ناقص'; end if;
  end loop;
  perform auto_backup(true); -- نسخة من الحالي قبل ما نستبدله
  delete from sales where true;
  delete from expenses where true;
  delete from ledger where true;
  delete from history where true;
  delete from products where true;
  delete from oils where true;
  delete from names where true;
  insert into oils select * from jsonb_populate_recordset(null::oils, p->'oils');
  insert into names select * from jsonb_populate_recordset(null::names, p->'names');
  foreach t in array array['products','sales','expenses','ledger','history'] loop
    execute format('insert into %1$I overriding system value select * from jsonb_populate_recordset(null::%1$I, $1)', t) using p->t;
    execute format('select setval(pg_get_serial_sequence(%1$L, ''id''), coalesce((select max(id) from %1$I), 0) + 1, false)', t);
  end loop;
  -- النسخ القديمة مفيهاش التابات، فنسيب اللي موجود زي ما هو
  if jsonb_typeof(p->'inv_tabs') = 'array' then
    delete from inv_tabs where true;
    insert into inv_tabs select * from jsonb_populate_recordset(null::inv_tabs, p->'inv_tabs');
  end if;
  if jsonb_typeof(p->'inv_items') = 'array' then
    delete from inv_items where true;
    insert into inv_items select * from jsonb_populate_recordset(null::inv_items, p->'inv_items');
  end if;
end $$;
