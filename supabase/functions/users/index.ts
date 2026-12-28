import { createClient } from 'jsr:@supabase/supabase-js@2';

const admin = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
);

// الويب بيبعت طلب تحقق (OPTIONS) قبل كل طلب، لازم يرد عليه ويقبل الطلب
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

// إدارة المستخدمين: للمدير بس
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const token = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
  const { data: me } = await admin.auth.getUser(token);
  if (me.user?.app_metadata?.role !== 'admin') return reply({ error: 'للمدير بس' }, 403);

  const { action, username, password, id, active } = await req.json();

  if (action === 'list') {
    const { data, error } = await admin.auth.admin.listUsers({ perPage: 200 });
    if (error) return reply({ error: error.message }, 500);
    const now = Date.now();
    return reply({
      users: data.users.map((u) => ({
        id: u.id,
        name: (u.email ?? '').replace('@perfume.app', ''),
        role: u.app_metadata?.role ?? '',
        created: u.created_at,
        // الحساب بيتعطل لو banned_until لسه جاية في المستقبل
        active: !(u.banned_until && new Date(u.banned_until).getTime() > now),
      })),
    });
  }

  if (action === 'create') {
    const name = String(username ?? '').trim().toLowerCase();
    if (!/^[a-z0-9._-]{3,30}$/.test(name)) {
      return reply({ error: 'اليوزر حروف إنجليزي وأرقام، من 3 لـ 30' }, 400);
    }
    if (String(password ?? '').length < 8) {
      return reply({ error: 'الباسورد 8 حروف على الأقل' }, 400);
    }
    const { error } = await admin.auth.admin.createUser({
      email: `${name}@perfume.app`,
      password: String(password),
      email_confirm: true,
      app_metadata: { role: 'staff' },
    });
    if (error) {
      return reply({ error: error.code === 'email_exists' ? 'اليوزر متسجل قبل كده' : error.message }, 400);
    }
    return reply({ ok: true });
  }

  if (action === 'delete') {
    const { data: target } = await admin.auth.admin.getUserById(String(id));
    if (!target.user) return reply({ error: 'المستخدم مش موجود' }, 404);
    if (target.user.app_metadata?.role === 'admin') return reply({ error: 'المدير محمي' }, 400);
    const { error } = await admin.auth.admin.deleteUser(target.user.id);
    if (error) return reply({ error: error.message }, 500);
    return reply({ ok: true });
  }

  // تفعيل/تعطيل: التعطيل بيمنع الدخول وتجديد الجلسة (الجلسة القديمة بتفضل لحد ساعة)
  if (action === 'setActive') {
    const { data: target } = await admin.auth.admin.getUserById(String(id));
    if (!target.user) return reply({ error: 'المستخدم مش موجود' }, 404);
    if (target.user.app_metadata?.role === 'admin') return reply({ error: 'المدير محمي' }, 400);
    const { error } = await admin.auth.admin.updateUserById(target.user.id, {
      ban_duration: active ? 'none' : '876000h',
    });
    if (error) return reply({ error: error.message }, 500);
    return reply({ ok: true });
  }

  // تغيير باسورد أي يوزر من المدير
  if (action === 'setPassword') {
    if (String(password ?? '').length < 8) {
      return reply({ error: 'الباسورد 8 حروف على الأقل' }, 400);
    }
    const { data: target } = await admin.auth.admin.getUserById(String(id));
    if (!target.user) return reply({ error: 'المستخدم مش موجود' }, 404);
    const { error } = await admin.auth.admin.updateUserById(target.user.id, {
      password: String(password),
    });
    if (error) return reply({ error: error.message }, 500);
    return reply({ ok: true });
  }

  return reply({ error: 'طلب غير معروف' }, 400);
});
