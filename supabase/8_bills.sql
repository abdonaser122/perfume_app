-- الخطوة 8: رقم الفاتورة، وتعديل وحذف الفاتورة كلها
alter table sales add column if not exists bill bigint;
create sequence if not exists bill_seq;
-- المبيعات القديمة: كل بيعة فاتورة لوحدها، وأرقام الفواتير الجديدة بعد آخر رقم
update sales set bill = id where bill is null;
select setval('bill_seq', (select coalesce(max(id), 0) + 1 from sales), false);

drop function if exists sell(jsonb, text, numeric);
create or replace function sell(p_items jsonb, p_pay text, p_discount numeric default 0,
                                p_bill bigint default null)
returns void language plpgsql as $$
declare
  item    record;
  p       products%rowtype;
  used    numeric;
  unit    numeric;
  total   numeric := 0;
  off     numeric;
  bill_no bigint := coalesce(p_bill, nextval('bill_seq'));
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
      update inv_items set qty = greatest(qty - item.qty, 0)
        where tab = 'bottle' and name = p.size::text || ' مل';
    end if;

    insert into sales (product_id, name, qty, amount, grams, pay, bill)
      values (p.id, p.name, item.qty, unit * item.qty, used, p_pay, bill_no);
    insert into ledger (amount, pay, name) values (unit * item.qty, p_pay, 'بيع ' || p.name);
    total := total + unit * item.qty;
  end loop;

  off := least(greatest(coalesce(p_discount, 0), 0), total);
  if off > 0 then
    insert into sales (name, amount, pay, bill) values ('خصم', -off, p_pay, bill_no);
    insert into ledger (amount, pay, name) values (-off, p_pay, 'خصم على بيعة');
  end if;
end $$;

-- حذف الفاتورة كلها: كل صنف بيرجع للمخزون والزيت والأزايز
create or replace function cancel_bill(p_bill bigint) returns void language plpgsql as $$
declare r record;
begin
  if exists (select 1 from sales where bill = p_bill and closed) then
    raise exception 'الفاتورة اتقفلت قبل كده';
  end if;
  for r in select id from sales where bill = p_bill order by id loop
    perform cancel_sale(r.id);
  end loop;
end $$;

-- تعديل الفاتورة: نرجّع اللي فيها، وبعدين نبيعها تاني بالأصناف والأسعار الجديدة بنفس الرقم
create or replace function edit_bill(p_bill bigint, p_pay text, p_items jsonb) returns void language plpgsql as $$
begin
  perform cancel_bill(p_bill);
  perform sell(p_items, p_pay, 0, p_bill);
end $$;

-- صلاحية استخدام عداد أرقام الفواتير للمستخدمين (بدونها البيع بيفشل)
grant usage, select on sequence bill_seq to authenticated;
