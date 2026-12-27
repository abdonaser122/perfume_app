-- الأشخاص اللي بيتسجلوا كسند للمصاريف: المفتاح ثابت (زي ما متسجل في المصاريف)، والاسم والصورة بيتعدلوا
create table if not exists people (
  key   text primary key,
  label text not null,
  photo text
);

insert into people (key, label) values
  ('هشام', 'هشام'), ('يوسف', 'يوسف'), ('اسلام', 'اسلام')
on conflict (key) do nothing;

alter table people enable row level security;
drop policy if exists staff on people;
create policy staff on people for all to authenticated using (true) with check (true);
grant select, insert, update, delete on people to authenticated;
