-- النسخ الاحتياطي والاسترجاع (للمدير بس)
create table if not exists backups (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  data jsonb not null
);
alter table backups enable row level security; -- من غير أي صلاحية مباشرة، الدخول بالدوال بس

create or replace function require_admin() returns void language plpgsql set search_path = public as $$
begin
  if coalesce(auth.jwt()->'app_metadata'->>'role', '') <> 'admin' then
    raise exception 'للمدير بس';
  end if;
end $$;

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
    'history', coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from history t), '[]'));
end $$;

-- نسخة تلقائية مرة كل يوم، ونحتفظ بآخر 7
create or replace function auto_backup(p_force boolean default false) returns void language plpgsql security definer set search_path = public as $$
begin
  perform require_admin();
  if p_force or not exists (select 1 from backups where created_at > now() - interval '24 hours') then
    insert into backups (data) values (backup_data());
    delete from backups where id not in (select id from backups order by id desc limit 7);
  end if;
end $$;

create or replace function auto_backups() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform require_admin();
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'at', created_at) order by id desc) from backups), '[]');
end $$;

-- الاسترجاع كله خطوة واحدة: لو أي حاجة فشلت، البيانات تفضل زي ما هي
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
end $$;

create or replace function restore_auto(p_id bigint) returns void language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  perform require_admin();
  select data into d from backups where id = p_id;
  if d is null then raise exception 'النسخة مش موجودة'; end if;
  perform restore_data(d);
end $$;

revoke execute on function backup_data(), auto_backup(boolean), auto_backups(), restore_data(jsonb), restore_auto(bigint) from public, anon;
grant execute on function backup_data(), auto_backup(boolean), auto_backups(), restore_data(jsonb), restore_auto(bigint) to authenticated;
