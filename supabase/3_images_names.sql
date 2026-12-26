-- الخطوة 3: صور العطور وتغيير الاسم و30 عطر (بعد الخطوة 2)
alter table names add column if not exists image text;

insert into storage.buckets (id, name, public) values ('perfumes', 'perfumes', true)
  on conflict (id) do nothing;
drop policy if exists perfume_upload on storage.objects;
create policy perfume_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'perfumes');

create or replace function app_data() returns jsonb language sql stable as $$
select jsonb_build_object(
  'products', coalesce((select jsonb_agg(to_jsonb(p) order by p.id) from products p), '[]'::jsonb),
  'oil', coalesce((select jsonb_object_agg(base, grams) from oils), '{}'::jsonb),
  'images', coalesce((select jsonb_object_agg(name, image) from names where image is not null), '{}'::jsonb),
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

create or replace function rename_perfume(p_old text, p_new text) returns void language plpgsql as $$
begin
  if exists (select 1 from names where name = p_new)
     or exists (select 1 from oils where base = p_new)
     or exists (select 1 from products where base = p_new) then
    raise exception 'الاسم متسجل قبل كده';
  end if;
  update products set base = p_new,
    name = case when size is null then p_new else p_new || ' ' || size || ' مل' end
    where base = p_old;
  update oils set base = p_new where base = p_old;
  update names set name = p_new where name = p_old;
  insert into names (name) values (p_new) on conflict do nothing;
end $$;

insert into names (name) values
  ('Dior Sauvage'),
  ('Bleu de Chanel'),
  ('Creed Aventus'),
  ('Versace Eros'),
  ('Acqua di Gio'),
  ('Paco Rabanne 1 Million'),
  ('Invictus'),
  ('Jean Paul Gaultier Le Male'),
  ('Stronger With You'),
  ('Allure Homme Sport'),
  ('Boss Bottled'),
  ('Dunhill Desire'),
  ('Azzaro Wanted'),
  ('Terre d Hermes'),
  ('Lacoste Blanc'),
  ('Good Girl'),
  ('La Vie Est Belle'),
  ('Chanel No 5'),
  ('Coco Mademoiselle'),
  ('Black Opium'),
  ('Miss Dior'),
  ('J adore'),
  ('YSL Libre'),
  ('Armani Si'),
  ('Flowerbomb'),
  ('Armani My Way'),
  ('Light Blue'),
  ('Baccarat Rouge 540'),
  ('Tom Ford Oud Wood'),
  ('Tobacco Vanille')
on conflict do nothing;
