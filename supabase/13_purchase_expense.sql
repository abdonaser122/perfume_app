-- الشراء بيتسجل كمصروف من الخزنة بسعره، والكمية بتزيد المخزون زي قبل كده
alter table purchases add column if not exists price numeric not null default 0 check (price >= 0);
alter table purchases add column if not exists pay text;

drop function if exists add_purchase(text, text, numeric, text);

create or replace function add_purchase(p_kind text, p_name text, p_amount numeric, p_by text,
  p_price numeric default 0, p_pay text default null)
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
  insert into purchases (kind, name, amount, by, price, pay)
    values (p_kind, p_name, p_amount, p_by, coalesce(p_price, 0), p_pay);

  if coalesce(p_price, 0) > 0 then
    if p_pay is null or p_pay not in ('كاش', 'فيزا', 'فودافون كاش') then
      raise exception 'اختار طريقة الدفع';
    end if;
    lock table ledger in exclusive mode;
    if p_price > (select coalesce(sum(amount), 0) from ledger where pay = p_pay) then
      raise exception 'رصيد % مش كفاية', p_pay;
    end if;
    insert into expenses (name, amount, taken_by, pay)
      values ('شراء: ' || p_name, p_price, 'مشتريات', p_pay);
    insert into ledger (amount, pay, name, taken_by)
      values (-p_price, p_pay, 'شراء: ' || p_name, 'مشتريات');
  end if;
end $$;
