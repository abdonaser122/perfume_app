-- الخطوة 2: شغّل الملف ده مرة واحدة بعد الملف الأول
create table if not exists names (name text primary key);
alter table names enable row level security;
drop policy if exists staff on names;
create policy staff on names for all to authenticated using (true) with check (true);
grant select, insert, update, delete on names to authenticated;

-- كل بيانات التطبيق في طلب واحد
create or replace function app_data() returns jsonb language sql stable as $$
select jsonb_build_object(
  'products', coalesce((select jsonb_agg(to_jsonb(p) order by p.id) from products p), '[]'::jsonb),
  'oil', coalesce((select jsonb_object_agg(base, grams) from oils), '{}'::jsonb),
  'names', coalesce((select jsonb_agg(name order by name) from names), '[]'::jsonb),
  'sales', coalesce((select jsonb_agg(to_jsonb(s) || jsonb_build_object('date',
      to_char(s.created_at at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI')) order by s.id)
      from sales s where not s.closed), '[]'::jsonb),
  'expenses', coalesce((select jsonb_agg(to_jsonb(e) || jsonb_build_object('by', e.taken_by, 'date',
      to_char(e.created_at at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI')) order by e.id)
      from expenses e where not e.closed), '[]'::jsonb),
  'ledger', coalesce((select jsonb_agg(to_jsonb(l) || jsonb_build_object('by', l.taken_by, 'date',
      to_char(l.created_at at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI')) order by l.id)
      from ledger l), '[]'::jsonb),
  'history', coalesce((select jsonb_agg(to_jsonb(h) order by h.id desc) from history h), '[]'::jsonb)
)
$$;

-- البيع (مع إمكانية تغيير سعر القطعة)
create or replace function sell(p_items jsonb, p_pay text, p_discount numeric default 0)
returns void language plpgsql as $$
declare
  item  record;
  p     products%rowtype;
  used  numeric;
  unit  numeric;
  total numeric := 0;
  off   numeric;
begin
  for item in
    select (x->>'id')::bigint as id, (x->>'qty')::int as qty, (x->>'price')::numeric as price
    from jsonb_array_elements(p_items) x
    order by 1
  loop
    if item.qty is null or item.qty <= 0 or item.price < 0 then
      raise exception 'البيانات غير صحيحة';
    end if;
    select * into p from products where id = item.id for update;
    if not found then raise exception 'المنتج مش موجود'; end if;
    unit := coalesce(item.price, p.price);

    if p.size is null then
      used := 0;
      update products set stock = stock - item.qty where id = p.id and stock >= item.qty;
      if not found then raise exception 'الكمية مش كفاية: %', p.name; end if;
    else
      used := coalesce(p.g, p.size * 2.0 / 5) * item.qty;
      update oils set grams = grams - used where base = p.base and grams >= used;
      if not found then raise exception 'الزيت مش كفاية: %', p.base; end if;
    end if;

    insert into sales (product_id, name, qty, amount, grams, pay)
      values (p.id, p.name, item.qty, unit * item.qty, used, p_pay);
    insert into ledger (amount, pay, name) values (unit * item.qty, p_pay, 'بيع ' || p.name);
    total := total + unit * item.qty;
  end loop;

  off := least(greatest(coalesce(p_discount, 0), 0), total);
  if off > 0 then
    insert into sales (name, amount, pay) values ('خصم', -off, p_pay);
    insert into ledger (amount, pay, name) values (-off, p_pay, 'خصم على بيعة');
  end if;
end $$;

create or replace function cancel_sale(p_id bigint) returns void language plpgsql as $$
declare s sales%rowtype; p products%rowtype;
begin
  delete from sales where id = p_id and not closed returning * into s;
  if not found then raise exception 'البيعة اتلغت أو اتقفلت قبل كده'; end if;
  if s.product_id is not null then
    select * into p from products where id = s.product_id;
    if p.size is null then
      update products set stock = stock + s.qty where id = p.id;
    else
      update oils set grams = grams + s.grams where base = p.base;
    end if;
  end if;
  insert into ledger (amount, pay, name) values (-s.amount, s.pay, 'إلغاء ' || s.name);
end $$;

create or replace function add_expense(p_name text, p_amount numeric, p_by text, p_pay text)
returns void language plpgsql as $$
begin
  lock table ledger in exclusive mode;
  if p_amount > (select coalesce(sum(amount), 0) from ledger where pay = p_pay) then
    raise exception 'رصيد % مش كفاية', p_pay;
  end if;
  insert into expenses (name, amount, taken_by, pay) values (p_name, p_amount, p_by, p_pay);
  insert into ledger (amount, pay, name, taken_by) values (-p_amount, p_pay, p_name, p_by);
end $$;

create or replace function cancel_expense(p_id bigint) returns void language plpgsql as $$
declare e expenses%rowtype;
begin
  delete from expenses where id = p_id and not closed returning * into e;
  if not found then raise exception 'المصروف اتلغى أو اتقفل قبل كده'; end if;
  insert into ledger (amount, pay, name) values (e.amount, e.pay, 'إلغاء ' || e.name);
end $$;

create or replace function add_oil(p_base text, p_grams numeric) returns void language sql as $$
  insert into oils (base, grams) values (p_base, p_grams)
  on conflict (base) do update set grams = oils.grams + excluded.grams
$$;

create or replace function add_stock(p_id bigint, p_qty int) returns void language sql as $$
  update products set stock = stock + p_qty where id = p_id and p_qty > 0
$$;

create or replace function close_stock(p_oils jsonb, p_counts jsonb) returns void language plpgsql as $$
declare r record; old numeric; nm text; lines text[] := '{}';
begin
  for r in select key, value::numeric as v from jsonb_each_text(p_oils) loop
    select grams into old from oils where base = r.key for update;
    if found and r.v <> old then
      lines := lines || format('زيت %s: %s %s جم', r.key,
        case when r.v > old then 'زيادة' else 'عجز' end, trim_scale(abs(r.v - old)));
      update oils set grams = r.v where base = r.key;
    end if;
  end loop;
  for r in select key::bigint as id, value::int as v from jsonb_each_text(p_counts) loop
    select stock, name into old, nm from products where id = r.id and size is null for update;
    if found and r.v <> old then
      lines := lines || format('%s: %s %s', nm,
        case when r.v > old then 'زيادة' else 'عجز' end, abs(r.v - old));
      update products set stock = r.v where id = r.id;
    end if;
  end loop;
  insert into history (title, body) values (
    'تقفيل جرد - ' || to_char(now() at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI'),
    case when cardinality(lines) = 0 then 'الجرد مطابق' else array_to_string(lines, E'\n') end);
end $$;

create or replace function close_cash() returns void language plpgsql as $$
declare s numeric; e numeric; body text;
begin
  lock table sales, expenses in exclusive mode;
  if not exists (select 1 from sales where not closed)
     and not exists (select 1 from expenses where not closed) then
    raise exception 'مفيش حاجة تتقفل';
  end if;
  select coalesce(sum(amount), 0) into s from sales where not closed;
  select coalesce(sum(amount), 0) into e from expenses where not closed;
  body := concat_ws(E'\n',
    format('المبيعات: %s ج.م', round(s)),
    format('المصاريف: %s ج.م', round(e)),
    format('الصافي: %s ج.م', round(s - e)),
    (select string_agg(format('• %s: %s ج.م', name, round(amount)), E'\n' order by id)
       from sales where not closed),
    (select string_agg(format('تم خصم %s ج.م من قبل %s: %s', round(amount), taken_by, name), E'\n' order by id)
       from expenses where not closed),
    (select string_agg(format('رصيد %s: %s ج.م', m, round(coalesce(
        (select sum(amount) from ledger where pay = m), 0))), E'\n' order by n)
       from unnest(array['كاش','فيزا','فودافون كاش']) with ordinality as t(m, n)));
  insert into history (title, body) values (
    'تقفيل مصاريف - ' || to_char(now() at time zone 'Africa/Cairo', 'YYYY-MM-DD HH24:MI'), body);
  update sales set closed = true where not closed;
  update expenses set closed = true where not closed;
end $$;
