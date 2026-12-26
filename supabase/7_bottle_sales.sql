-- الخطوة 7: البيع بيخصم الزجاجة من مخزن الأزايز بنفس المقاس، والإلغاء بيرجعها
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
      -- الزجاجة بتتخصم من مخزن الأزايز بنفس المقاس (ما بتنزلش تحت الصفر)
      update inv_items set qty = greatest(qty - item.qty, 0)
        where tab = 'bottle' and name = p.size::text || ' مل';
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
      update inv_items set qty = qty + s.qty
        where tab = 'bottle' and name = p.size::text || ' مل';
    end if;
  end if;
  insert into ledger (amount, pay, name) values (-s.amount, s.pay, 'إلغاء ' || s.name);
end $$;
