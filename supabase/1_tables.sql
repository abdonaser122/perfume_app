-- قاعدة بيانات تطبيق العطور (Supabase)
-- شغّل الملف ده مرة واحدة من SQL Editor

create table oils (
  base  text primary key,
  grams numeric not null default 0 check (grams >= 0)
);

create table products (
  id    bigint generated always as identity primary key,
  name  text not null unique,
  base  text,
  size  int,
  g     numeric check (g > 0),          -- جرامات الزيت لو معدلة
  cat   text not null default 'للجنسين',
  price numeric not null check (price > 0),
  stock int not null default 0 check (stock >= 0), -- للمنتجات من غير حجم
  fav   boolean not null default false,
  check (size is null or base is not null)
);

create table sales (
  id         bigint generated always as identity primary key,
  product_id bigint references products(id),
  name       text not null,
  qty        int not null default 1,
  amount     numeric not null,
  grams      numeric not null default 0,
  pay        text not null check (pay in ('كاش', 'فيزا', 'فودافون كاش')),
  created_at timestamptz not null default now(),
  closed     boolean not null default false     -- بعد تقفيل المصاريف
);

create table expenses (
  id         bigint generated always as identity primary key,
  name       text not null,
  amount     numeric not null check (amount > 0),
  taken_by   text not null,
  pay        text not null check (pay in ('كاش', 'فيزا', 'فودافون كاش')),
  created_at timestamptz not null default now(),
  closed     boolean not null default false
);

-- الخزنة: دخول (+) وخروج (-)
create table ledger (
  id         bigint generated always as identity primary key,
  amount     numeric not null,
  pay        text not null check (pay in ('كاش', 'فيزا', 'فودافون كاش')),
  name       text not null,
  taken_by   text not null default '',
  created_at timestamptz not null default now()
);

-- تقارير التقفيل
create table history (
  id         bigint generated always as identity primary key,
  title      text not null,
  body       text not null,
  created_at timestamptz not null default now()
);

-- الحماية: المستخدمين المسجلين دخول فقط
do $$
declare t text;
begin
  foreach t in array array['oils','products','sales','expenses','ledger','history'] loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy staff on %I for all to authenticated using (true) with check (true)', t);
    execute format('grant select, insert, update, delete on %I to authenticated', t);
  end loop;
end $$;

-- البيع كله في خطوة واحدة، عشان موبايلين ما يبيعوش نفس الزيت
-- p_items مثال: [{"id":1,"qty":2}]
create function sell(p_items jsonb, p_pay text, p_discount numeric default 0)
returns void language plpgsql as $$
declare
  item   record;
  p      products%rowtype;
  used   numeric;
  total  numeric := 0;
  off    numeric;
begin
  for item in
    select (x->>'id')::bigint as id, (x->>'qty')::int as qty
    from jsonb_array_elements(p_items) x
    order by 1
  loop
    if item.qty is null or item.qty <= 0 then
      raise exception 'الكمية غير صحيحة';
    end if;

    select * into p from products where id = item.id for update;
    if not found then raise exception 'المنتج مش موجود'; end if;

    if p.size is null then
      used := 0;
      update products set stock = stock - item.qty
        where id = p.id and stock >= item.qty;
      if not found then raise exception 'الكمية مش كفاية: %', p.name; end if;
    else
      used := coalesce(p.g, p.size * 2.0 / 5) * item.qty;
      update oils set grams = grams - used
        where base = p.base and grams >= used;
      if not found then raise exception 'الزيت مش كفاية: %', p.base; end if;
    end if;

    insert into sales (product_id, name, qty, amount, grams, pay)
      values (p.id, p.name, item.qty, p.price * item.qty, used, p_pay);
    insert into ledger (amount, pay, name)
      values (p.price * item.qty, p_pay, 'بيع ' || p.name);
    total := total + p.price * item.qty;
  end loop;

  off := least(greatest(coalesce(p_discount, 0), 0), total);
  if off > 0 then
    insert into sales (name, amount, pay) values ('خصم', -off, p_pay);
    insert into ledger (amount, pay, name) values (-off, p_pay, 'خصم على بيعة');
  end if;
end $$;

-- بيانات البداية
insert into oils values ('Velvet Noir', 1000), ('Ocean Mist', 1000), ('Rose Aura', 1000);
insert into products (name, base, size, cat, price) values
  ('Velvet Noir 100 مل', 'Velvet Noir', 100, 'حريمي', 450),
  ('Ocean Mist 100 مل',  'Ocean Mist',  100, 'رجالي', 480),
  ('Rose Aura 50 مل',    'Rose Aura',    50, 'للجنسين', 420);
