-- البايع اللي اختاره الكاشير قبل الدفع (مش نفس seller اللي فيه إيميل اليوزر اللي سجل البيع)
alter table sales add column if not exists sales_person text;

drop function if exists public.sell(jsonb, text, numeric, bigint, jsonb);

create or replace function public.sell(p_items jsonb, p_pay text, p_discount numeric default 0,
  p_bill bigint default null, p_pays jsonb default null, p_sales_person text default null)
returns void language plpgsql as $$
declare
  item record; p products%rowtype; used numeric; unit numeric; total numeric := 0; off numeric;
  bill_no bigint := coalesce(p_bill, nextval('bill_seq'));
  rem jsonb := p_pays; part jsonb; m text; need numeric; take numeric; line_pay text;
begin
  if p_pays is not null and (coalesce(p_discount, 0) > 0 or exists (
      select 1 from jsonb_each_text(p_pays) e
      where e.key not in ('كاش', 'فيزا', 'فودافون كاش') or e.value::numeric < 0)) then
    raise exception 'طريقة الدفع غير صحيحة';
  end if;
  for item in select (x->>'id')::bigint as id, (x->>'qty')::int as qty, (x->>'price')::numeric as price, (x->>'g')::numeric as g
    from jsonb_array_elements(p_items) x order by 1
  loop
    if item.qty is null or item.qty <= 0 or item.price < 0 or item.g <= 0 then raise exception 'البيانات غير صحيحة'; end if;
    select * into p from products where id = item.id for update;
    if not found then raise exception 'المنتج مش موجود'; end if;
    unit := coalesce(item.price, p.price);
    if p.size is null then
      used := 0;
      update products set stock = stock - item.qty where id = p.id and stock >= item.qty;
      if not found then raise exception 'الكمية مش كفاية: %', p.name; end if;
    else
      used := coalesce(item.g, p.g, p.size * 2.0 / 5) * item.qty;
      update oils set grams = grams - used where base = p.base and grams >= used;
      if not found then raise exception 'الزيت مش كفاية: %', p.base; end if;
      update inv_items set qty = greatest(qty - item.qty, 0) where tab = 'bottle' and name = p.size::text || ' مل';
    end if;

    need := unit * item.qty;
    part := '{}';
    if p_pays is not null then
      foreach m in array array['كاش', 'فيزا', 'فودافون كاش'] loop
        take := least(coalesce((rem->>m)::numeric, 0), need);
        if take > 0 then
          part := part || jsonb_build_object(m, take);
          rem := jsonb_set(rem, array[m], to_jsonb((rem->>m)::numeric - take));
          need := need - take;
        end if;
      end loop;
      if need > 0 then raise exception 'مجموع الدفع مش مساوي لإجمالي الفاتورة'; end if;
    end if;
    if part = '{}'::jsonb then part := jsonb_build_object(p_pay, unit * item.qty); end if;
    select e.key into line_pay from jsonb_each_text(part) e order by e.value::numeric desc limit 1;

    insert into sales (product_id, name, qty, amount, grams, pay, bill, split, sales_person)
      values (p.id, p.name, item.qty, unit * item.qty, used, line_pay, bill_no,
              case when (select count(*) from jsonb_object_keys(part)) > 1 then part end, p_sales_person);
    insert into ledger (amount, pay, name)
      select e.value::numeric, e.key, 'بيع ' || p.name from jsonb_each_text(part) e;
    total := total + unit * item.qty;
  end loop;

  if p_pays is not null and exists (select 1 from jsonb_each_text(rem) e where e.value::numeric <> 0) then
    raise exception 'مجموع الدفع مش مساوي لإجمالي الفاتورة';
  end if;

  off := least(greatest(coalesce(p_discount, 0), 0), total);
  if off > 0 then
    insert into sales (name, amount, pay, bill, sales_person) values ('خصم', -off, p_pay, bill_no, p_sales_person);
    insert into ledger (amount, pay, name) values (-off, p_pay, 'خصم على بيعة');
  end if;
end $$;

-- التعديل بيحافظ على البايع الأصلي للفاتورة
create or replace function public.edit_bill(p_bill bigint, p_pay text, p_items jsonb, p_pays jsonb default null)
returns void language plpgsql as $$
declare sp text;
begin
  select max(sales_person) into sp from sales where bill = p_bill;
  perform cancel_bill(p_bill);
  perform sell(p_items, p_pay, 0, p_bill, p_pays, sp);
end $$;
