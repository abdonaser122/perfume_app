import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const purple = Color(0xFF6A2C9B);
const dark = Color(0xFF24123F);
const lilac = Color(0xFFEEE3F8);
const cats = ['الكل', 'حريمي', 'رجالي', 'للجنسين'];
const catIcons = [Icons.grid_view, Icons.woman, Icons.man, Icons.people_outline];
const colors = {'حريمي': purple, 'رجالي': Color(0xFF1D3466), 'للجنسين': Color(0xFFE58FA8)};
const notes = {
  'Velvet Noir': ['برغموت، كمثرى', 'أوركيد أسود، ورد', 'فانيليا، باتشولي'],
};

const supabaseUrl = 'https://zhgbuvvdhnfzuazwztrn.supabase.co';
const supabaseKey = 'sb_publishable_7thJ3jdsgwfVMGRf3h9dlg_12hDEQ9k';
SupabaseClient get supa => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: purple,
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(backgroundColor: Colors.white, surfaceTintColor: Colors.white),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFFF6F1FB),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
      ),
      builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: StreamBuilder<AuthState>(
        stream: supa.auth.onAuthStateChange,
        builder: (_, __) =>
            supa.auth.currentSession == null ? const Login() : const Shell(),
      ),
    );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String error = '';

  Future<void> signIn() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await supa.auth
          .signInWithPassword(email: email.text.trim(), password: password.text);
    } on AuthException catch (e) {
      error = 'فشل الدخول: ${e.message}';
    } catch (_) {
      error = 'مفيش اتصال بالإنترنت';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Text('متجر العطور', style: TextStyle(fontSize: 28, color: purple)),
              const SizedBox(height: 24),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الإيميل'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الباسورد'),
              ),
              const SizedBox(height: 16),
              if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: busy ? null : signIn,
                child: Text(busy ? 'استنى...' : 'دخول'),
              ),
            ]),
          ),
        ),
      );
}

String money(num v) => '${v.toStringAsFixed(0)} ج.م';
String today() => DateTime.now().toString().substring(0, 16);
const pays = ['كاش', 'فيزا', 'فودافون كاش'];

Widget payChips(String selected, void Function(String) onPick) => Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        for (final m in pays)
          ChoiceChip(label: Text(m), selected: selected == m, onSelected: (_) => onPick(m)),
      ],
    );

num total(List l) => l.fold<num>(0, (s, e) => s + e['amount']);

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  String query = '';
  num discount = 0;
  String cartPay = pays.first;

  // الخزنة: كل حركة دخول (+) أو خروج (-) بتفضل محفوظة حتى بعد التقفيل
  List get ledger => db['ledger'] ??= [];
  num balance(String pay) => total(ledger.where((e) => e['pay'] == pay).toList());

  Future<String?> pickPay() => showDialog<String>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('طريقة الدفع'), children: [
          for (final m in pays)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, m), child: Text(m)),
        ]),
      );
  String cat = cats.first;
  bool loading = true;
  final Map<int, int> counts = {};
  final Map<int, int> cart = {};
  Map<String, dynamic> db = {
    'products': [],
    'sales': [],
    'expenses': [],
    'history': [],
    'oil': <String, dynamic>{},
  };

  final Map<String, num> oilCounts = {};
  Map get oil => db['oil'] ??= <String, dynamic>{};
  num oilOf(String base) => oil[base] ?? 0;
  // 50 مل = 20 جم زيت، والباقي بنفس النسبة لحد ما تعدله
  num gramsOf(Map p) => p['g'] ?? p['size'] * 2 / 5;

  // عدد الزجاجات الممكنة من الزيت المتبقي
  void sync() {
    for (final p in products) {
      if (p['size'] != null) p['stock'] = oilOf(p['base']) ~/ gramsOf(p);
    }
  }

  List get products => db['products'];
  List get sales => db['sales'];
  List get expenses => db['expenses'];
  List get history => db['history'];

  Timer? timer;
  bool busy = false;
  bool offline = false;
  int version = 0;

  @override
  void initState() {
    super.initState();
    load();
    // تحديث دوري عشان تشوف شغل الموبايلات التانية
    timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!busy) load();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final mine = ++version;
    try {
      final data = await supa.rpc('app_data');
      if (!mounted || mine != version) return;
      setState(() {
        db = Map<String, dynamic>.from(data as Map);
        sync();
        loading = false;
        offline = false;
      });
    } catch (_) {
      if (mounted && mine == version) setState(() => offline = true);
    }
  }

  // أي تعديل بيتبعت للسيرفر وبعدين نقرا البيانات من جديد
  Future<bool> send(Future<dynamic> Function() action) async {
    if (busy) return false;
    setState(() => busy = true);
    var ok = false;
    try {
      await action();
      ok = true;
    } on PostgrestException catch (e) {
      if (mounted) toast(e.code == '23505' ? 'الاسم متسجل قبل كده' : e.message);
    } catch (_) {
      if (mounted) toast('مشكلة في الاتصال، راجع البيانات قبل ما تعيد العملية');
    }
    await load();
    if (mounted) setState(() => busy = false);
    return ok;
  }

  Future<bool> run(String fn, [Map<String, dynamic>? params]) =>
      send(() => supa.rpc(fn, params: params));

  Future<bool> sellOne(Map p, int q, String pay, [num? price]) => run('sell', {
        'p_items': [
          {'id': p['id'], 'qty': q, 'price': price}
        ],
        'p_pay': pay,
      });

  void toast(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(content: Text(text), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأكيد')),
        ]),
      ) ??
      false;

  // ديالوج عام: اسم + رقم أو أكتر
  Future<List<String>?> ask(String title, List<String> labels) {
    final c = labels.map((_) => TextEditingController()).toList();
    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < labels.length; i++)
              TextField(
                controller: c[i],
                keyboardType: ['الاسم', 'البيان', 'مين اللي سحب'].contains(labels[i])
                    ? TextInputType.text
                    : TextInputType.number,
                decoration: InputDecoration(labelText: labels[i]),
              ),
          ]),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.map((e) => e.text.trim()).toList()),
            child: const Text('حفظ'),
          )
        ],
      ),
    );
  }

  Future<void> addProduct() async {
    final r = await ask('إضافة عطر', ['الاسم', 'السعر', 'الكمية']);
    if (r == null) return;
    final price = num.tryParse(r[1]), stock = int.tryParse(r[2]);
    if (r[0].isEmpty || price == null || price <= 0 || stock == null || stock < 0) {
      return toast('البيانات غير صحيحة');
    }
    await send(() => supa.from('products').insert({
          'name': r[0],
          'cat': colors.containsKey(cat) ? cat : 'للجنسين',
          'price': price,
          'stock': stock
        }));
  }

  Future<void> addExpense() async {
    final r = await ask('سحب / مصروف', ['البيان', 'المبلغ', 'مين اللي سحب']);
    if (r == null) return;
    final v = num.tryParse(r[1]);
    if (r[0].isEmpty || r[2].isEmpty || v == null || v <= 0) return toast('اكمل البيانات');
    final pay = await pickPay();
    if (pay == null) return;
    await run('add_expense', {'p_name': r[0], 'p_amount': v, 'p_by': r[2], 'p_pay': pay});
  }

  Future<void> deposit() async {
    final r = await ask('إيداع / رصيد افتتاحي', ['البيان', 'المبلغ']);
    if (r == null) return;
    final v = num.tryParse(r[1]);
    if (r[0].isEmpty || v == null || v <= 0) return toast('البيانات غير صحيحة');
    final pay = await pickPay();
    if (pay != null) {
      await send(() => supa.from('ledger').insert({'amount': v, 'pay': pay, 'name': r[0]}));
    }
  }

  Future<void> closeStock() async {
    if (!await confirm('تقفيل الجرد وتعديل الأرصدة للعدد الفعلي؟')) return;
    final sent = <String, int>{
      for (var i = 0; i < products.length; i++)
        if (products[i]['size'] == null && counts[i] != null) '${products[i]['id']}': counts[i]!
    };
    if (!await run('close_stock', {'p_oils': oilCounts, 'p_counts': sent})) return;
    oilCounts.clear();
    counts.clear();
    cart.clear();
    toast('تم تقفيل الجرد');
  }

  Future<void> closeCash() async {
    if (!await confirm('تقفيل المبيعات والمصاريف الحالية؟')) return;
    if (await run('close_cash')) toast('تم التقفيل');
  }

  void open(Map p) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Details(p, (q) async {
            final pay = await pickPay();
            if (pay == null) return;
            if (!await sellOne(p, q, pay)) return;
            counts.clear();
            cart.clear();
            toast('تم تسجيل البيع');
          }),
        ),
      );

  num get cartTotal => cart.entries
      .fold<num>(0, (s, e) => s + products[e.key]['price'] * e.value);

  num get net => (cartTotal - discount).clamp(0, cartTotal);

  Future<void> sellCart() async {
    final need = <String, num>{};
    cart.forEach((i, q) {
      final p = products[i];
      if (p['size'] != null) need[p['base']] = (need[p['base']] ?? 0) + gramsOf(p) * q;
    });
    for (final e in need.entries) {
      if (e.value > oilOf(e.key)) return toast('الزيت مش كفاية: ${e.key}');
    }
    if (!await confirm('تأكيد البيع بمبلغ ${money(net)}؟')) return;
    final ok = await run('sell', {
      'p_items': [
        for (final e in cart.entries) {'id': products[e.key]['id'], 'qty': e.value}
      ],
      'p_pay': cartPay,
      'p_discount': discount,
    });
    if (!ok) return;
    setState(() {
      cart.clear();
      discount = 0;
      counts.clear();
    });
    toast('تم تسجيل البيع');
  }

  List<Widget> sell() => [
        title('السلة'),
        if (cart.isEmpty) const Text('السلة فاضية، ضيف عطور من المتجر.'),
        for (final i in cart.keys.toList())
          luxe(
            child: Row(children: [
              Bottle(purple, 70, label: products[i]['name']),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(products[i]['name']),
                  Text(money(products[i]['price']), style: const TextStyle(color: purple)),
                  Row(children: [
                    IconButton(
                      icon: const Icon(Icons.remove),
                      onPressed: cart[i]! > 1 ? () => setState(() => cart[i] = cart[i]! - 1) : null,
                    ),
                    Text('${cart[i]}'),
                    IconButton(
                      icon: const Icon(Icons.add),
                      onPressed: cart[i]! < products[i]['stock']
                          ? () => setState(() => cart[i] = cart[i]! + 1)
                          : null,
                    ),
                  ]),
                ]),
              ),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => cart.remove(i)),
              ),
            ]),
          ),
        if (cart.isNotEmpty) ...[
          const SizedBox(height: 12),
          TextFormField(
            initialValue: discount == 0 ? '' : '$discount',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'خصم (ج.م)'),
            onChanged: (v) => setState(() {
              final n = num.tryParse(v) ?? 0;
              discount = n > 0 ? n : 0;
            }),
          ),
          const SizedBox(height: 12),
          Text('الإجمالي ${money(cartTotal)}'),
          Text('المطلوب ${money(net)}', style: const TextStyle(fontSize: 22, color: purple)),
        ],
        if (cart.isNotEmpty) payChips(cartPay, (m) => setState(() => cartPay = m)),
        button('إتمام البيع', cart.isEmpty ? null : sellCart),
        title('مبيعات الفترة: ${money(total(sales))}'),
        for (final x in sales.reversed)
          ListTile(
            title: Text('${x['name']} × ${x['qty'] ?? 1}'),
            subtitle: Text('${x['date'] ?? ''}  ${x['pay'] ?? ''}'),
            trailing: Text(money(x['amount'])),
            onLongPress: () async {
              if (!await confirm('إلغاء البيعة وإرجاعها للمخزون؟')) return;
              if (await run('cancel_sale', {'p_id': x['id']})) counts.clear();
            },
          ),
      ];

  String baseOf(Map p) => p['base'] ?? p['name'];

  Future<void> addSize(String base, int size) async {
    final r = await ask('$base - $size مل', ['السعر']);
    if (r == null) return;
    final price = num.tryParse(r[0]);
    if (price == null || price <= 0) return toast('السعر غير صحيح');
    await send(() => supa.from('products').insert({
          'name': '$base $size مل',
          'base': base,
          'size': size,
          'cat': 'للجنسين',
          'price': price,
          'stock': 0
        }));
  }

  Future<void> addOil(String base) async {
    final r = await ask('إضافة زيت: $base', ['الجرامات (الكيلو = 1000)']);
    if (r == null) return;
    final g = num.tryParse(r[0]);
    if (g == null || g <= 0) return toast('البيانات غير صحيحة');
    if (await run('add_oil', {'p_base': base, 'p_grams': g})) showSizes(base);
  }

  Future<void> editGrams(Map p) async {
    final r = await ask('جرامات الزيت في ${p['name']}', ['الجرامات']);
    if (r == null) return;
    final g = num.tryParse(r[0]);
    if (g == null || g <= 0) return toast('البيانات غير صحيحة');
    await send(() => supa.from('products').update({'g': g}).eq('id', p['id']));
  }

  void openSale(Map p) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SalePage(p, oilOf(p['base']), gramsOf(p), (q, price, pay) async {
            if (!await sellOne(p, q, pay, price)) return;
            cart.clear();
            oilCounts.clear();
            toast('تم البيع');
          }),
        ),
      );

  Future<void> addStock(Map p) async {
    final r = await ask('كمية جديدة: ${p['name']}', ['الكمية']);
    if (r == null) return;
    final q = int.tryParse(r[0]);
    if (q == null || q <= 0) return toast('البيانات غير صحيحة');
    if (await run('add_stock', {'p_id': p['id'], 'p_qty': q})) counts.clear();
  }

  void showSizes(String base) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (sheet) {
          final items = products.where((p) => baseOf(p) == base).toList();
          Widget row(int size) {
            final found = items.where((p) => p['size'] == size).toList();
            final p = found.isEmpty ? null : found.first;
            return ListTile(
              title: Text('$size مل'),
              subtitle: Text(p == null
                  ? 'مش متسجل'
                  : '${money(p['price'])}  |  ${gramsOf(p)} جم زيت  |  يكفي ${p['stock']}'),
              onLongPress: p == null
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      editGrams(p);
                    },
              trailing: FilledButton(
                onPressed: p != null && p['stock'] < 1
                    ? null
                    : () {
                        Navigator.pop(sheet);
                        p == null ? addSize(base, size) : openSale(p);
                      },
                child: Text(p == null ? 'تسجيل' : 'بيع'),
              ),
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                title(base),
                ListTile(
                  leading: const Icon(Icons.water_drop, color: purple),
                  title: Text('الزيت المتبقي ${oilOf(base)} جم'),
                  trailing: TextButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      addOil(base);
                    },
                    child: const Text('إضافة زيت'),
                  ),
                ),
                for (final size in [50, 100, 200]) row(size),
                for (final p in items.where((p) => p['size'] == null))
                  ListTile(
                      title: const Text('بدون حجم'), subtitle: Text('الموجود ${p['stock']}')),
              ]),
            ),
          );
        },
      );

  Future<void> newSquare() async {
    final r = await ask('اسم العطر', ['الاسم']);
    if (r == null || r[0].isEmpty) return;
    final ok = await send(() => supa.from('names').upsert({'name': r[0]}));
    if (ok && mounted) showSizes(r[0]);
  }

  List<Widget> catalog() {
    final names = <String>{
      for (final p in products) baseOf(p),
      for (final n in db['names'] ?? []) n as String,
    }.toList();
    final count = names.length < 50 ? 50 : names.length + 1;
    return [
      title('العطور المتاحة'),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (var i = 0; i < count; i++)
            Material(
              color: i >= names.length
                  ? const Color(0xFFF6F1FB)
                  : products.any((p) => baseOf(p) == names[i] && p['stock'] > 0)
                      ? lilac
                      : const Color(0xFFFFE0E0),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                onTap: i < names.length ? () => showSizes(names[i]) : newSquare,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(i < names.length ? names[i] : '+',
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
        ],
      ),
    ];
  }

  Widget title(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  Widget button(String t, VoidCallback? f) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: purple, minimumSize: const Size.fromHeight(52)),
          onPressed: f,
          child: Text(t),
        ),
      );

  void addToCart(Map p) {
    final i = products.indexOf(p);
    if ((cart[i] ?? 0) >= p['stock']) return toast('الكمية غير متاحة');
    setState(() => cart[i] = (cart[i] ?? 0) + 1);
    toast('اتضاف للسلة، أكد البيع من صفحة البيع');
  }

  Widget luxe({required Widget child, VoidCallback? onTap}) => Card(
        color: lilac,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            side: BorderSide(color: purple.withAlpha(80)),
            borderRadius: BorderRadius.circular(18)),
        child: InkWell(
            onTap: onTap, child: Padding(padding: const EdgeInsets.all(12), child: child)),
      );

  List<Widget> home() {
    final shown = products
        .where((p) =>
            (cat == cats.first || p['cat'] == cat || (cat == 'المفضلة' && p['fav'] == true)) &&
            p['name'].toString().toLowerCase().contains(query.toLowerCase()))
        .toList();
    return [
      button('العطور المتاحة والأحجام', () => setState(() => tab = 5)),
      const SizedBox(height: 12),
      luxe(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('عطور فاخرة', style: TextStyle(fontSize: 26)),
              const Text('ريحة بتسيب أثر', style: TextStyle(color: purple)),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: () => setState(() => tab = 1), child: const Text('افتح السلة')),
            ]),
          ),
          const Bottle(purple, 150, label: 'NOIR'),
        ]),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          Column(children: [Icon(Icons.diamond_outlined, color: purple), Text('أصلي 100%')]),
          Column(children: [Icon(Icons.local_shipping_outlined, color: purple), Text('توصيل')]),
          Column(children: [Icon(Icons.card_giftcard, color: purple), Text('تغليف فاخر')]),
        ]),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final c in [...cats, 'المفضلة'])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                  label: Text(c),
                  selected: cat == c,
                  onSelected: (_) => setState(() => cat = c)),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      TextFormField(
        initialValue: query,
        onChanged: (v) => setState(() => query = v),
        decoration:
            const InputDecoration(hintText: 'ابحث هنا...', suffixIcon: Icon(Icons.search)),
      ),
      if (shown.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('مفيش نتائج')),
      if (shown.isNotEmpty) ...[
        title('الأكثر طلباً'),
        luxe(
          onTap: () => open(shown.first),
          child: Row(children: [
            Bottle(purple, 130, label: shown.first['name']),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shown.first['name'], style: const TextStyle(fontSize: 22)),
                Text(money(shown.first['price']),
                    style: const TextStyle(fontSize: 20, color: purple)),
                OutlinedButton(
                    onPressed: () => addToCart(shown.first), child: const Text('أضف للسلة')),
              ]),
            ),
          ]),
        ),
        title('كل العطور'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: .66,
          children: [
            for (final p in shown)
              luxe(
                onTap: () => open(p),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: InkWell(
                      onTap: () => send(() => supa
                          .from('products')
                          .update({'fav': p['fav'] != true}).eq('id', p['id'])),
                      child: Icon(p['fav'] == true ? Icons.favorite : Icons.favorite_border,
                          color: purple, size: 20),
                    ),
                  ),
                  Bottle(purple, 90, label: p['name']),
                  const SizedBox(height: 8),
                  Text(p['name'], maxLines: 1, overflow: TextOverflow.ellipsis),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(money(p['price']), style: const TextStyle(color: purple)),
                    IconButton.filled(
                        onPressed: () => addToCart(p), icon: const Icon(Icons.add)),
                  ]),
                ]),
              ),
          ],
        ),
      ],
      button('إضافة عطر', addProduct),
    ];
  }

  List<Widget> stock() => [
        title('الجرد: اكتب العدد الفعلي'),
        for (final base in oil.keys.toList())
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('زيت $base'),
            subtitle: Text('على السيستم ${oilOf(base)} جم  |  الفرق '
                '${(oilCounts[base] ?? oilOf(base)) - oilOf(base)}'),
            trailing: SizedBox(
              width: 80,
              child: TextFormField(
                key: ValueKey('$base-${oilOf(base)}-${history.length}'),
                initialValue: '${oilCounts[base] ?? oilOf(base)}',
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                onChanged: (v) => setState(() {
                  final n = num.tryParse(v);
                  if (n != null && n >= 0) {
                    oilCounts[base] = n;
                  } else {
                    oilCounts.remove(base);
                  }
                }),
              ),
            ),
          ),
        for (var i = 0; i < products.length; i++)
          if (products[i]['size'] == null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(products[i]['name']),
            subtitle: Text('على السيستم ${products[i]['stock']}  |  الفرق '
                '${(counts[i] ?? products[i]['stock']) - products[i]['stock']}'),
            trailing: SizedBox(
              width: 70,
              child: TextFormField(
                key: ValueKey('$i-${products[i]['stock']}-${history.length}'),
                initialValue: '${counts[i] ?? products[i]['stock']}',
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                onChanged: (v) => setState(() {
                  final n = int.tryParse(v);
                  if (n != null && n >= 0) {
                    counts[i] = n;
                  } else {
                    counts.remove(i);
                  }
                }),
              ),
            ),
          ),
        button('تقفيل الجرد', closeStock),
      ];

  List<Widget> money_() => [
        title('الخزنة'),
        for (final m in pays)
          ListTile(
            tileColor: lilac,
            title: Text(m),
            trailing: Text(money(balance(m)), style: const TextStyle(fontSize: 18)),
          ),
        Text('الإجمالي ${money(total(ledger))}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        button('إيداع / رصيد افتتاحي', deposit),
        title('مبيعات النهارده'),
        for (final x in sales.where((x) => '${x['date']}'.startsWith(today().substring(0, 10))))
          ListTile(
            leading: const Icon(Icons.receipt, color: purple),
            title: Text('${x['name']} × ${x['qty']}'),
            subtitle: Text('${x['date']}  |  ${x['pay'] ?? ''}'),
            trailing: Text(money(x['amount'])),
          ),
        title('مصاريف الفترة: ${money(total(expenses))}'),
        if (expenses.isEmpty) const Text('مفيش مصاريف لسه، ضيف أول مصروف.'),
        for (final e in expenses)
          ListTile(
            title: Text(e['name']),
            subtitle: Text('${e['by'] ?? ''}  |  ${e['pay'] ?? ''}  |  ${e['date']}'),
            trailing: Text(money(e['amount'])),
            onLongPress: () async {
              if (await confirm('حذف المصروف وإرجاع المبلغ للخزنة؟')) {
                await run('cancel_expense', {'p_id': e['id']});
              }
            },
          ),
        button('سحب / مصروف', addExpense),
        button('تقفيل المصاريف', sales.isEmpty && expenses.isEmpty ? null : closeCash),
        title('حركة السحب خلال الشهر'),
        for (final e in ledger.reversed.where((e) =>
            e['by'] != '' && '${e['date']}'.startsWith(today().substring(0, 7))))
          ListTile(
            title: Text('تم خصم ${money(-e['amount'])} من قبل ${e['by']}'),
            subtitle: Text('${e['name']}  |  ${e['pay']}  |  ${e['date']}'),
          ),
      ];

  List<Widget> reports() => [
        title('سجل التقفيلات'),
        if (history.isEmpty) const Text('أول تقفيل هيظهر هنا.'),
        for (final h in history)
          Card(
            color: lilac,
            child: ListTile(title: Text(h['title']), subtitle: Text(h['body'])),
          ),
      ];

  Widget sideMenu() {
    const items = [
      (Icons.home_outlined, 'الرئيسية'),
      (Icons.point_of_sale, 'البيع'),
      (Icons.account_balance_wallet_outlined, 'المصاريف'),
      (Icons.inventory_2_outlined, 'الجرد'),
      (Icons.description_outlined, 'التقارير'),
      (Icons.grid_view, 'العطور المتاحة'),
    ];
    final low = products.where((p) => p['stock'] <= 3).length;
    return Drawer(
      child: Container(
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF2B1F6B), Color(0xFF1A1040)])),
        child: SafeArea(
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('متجر العطور',
                  style: TextStyle(
                      color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i == 3) const Divider(color: Colors.white24),
                  Material(
                    color: Colors.transparent,
                    child: ListTile(
                      selected: tab == i,
                      selectedTileColor: Colors.white.withAlpha(40),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      iconColor: Colors.white,
                      textColor: Colors.white,
                      selectedColor: Colors.white,
                      leading: Icon(items[i].$1),
                      title: Text(items[i].$2),
                      trailing: i == 3 && low > 0 ? Badge(label: Text('$low')) : null,
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => tab = i);
                      },
                    ),
                  ),
                ],
              ]),
            ),
            const Divider(color: Colors.white24),
            ListTile(
              iconColor: Colors.white,
              textColor: Colors.white,
              leading: const Icon(Icons.logout),
              title: const Text('تسجيل الخروج'),
              subtitle: Text(supa.auth.currentUser?.email ?? ''),
              onTap: () => supa.auth.signOut(),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        body: Center(
          child: offline
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('مش قادر أوصل للبيانات'),
                  button('حاول تاني', load),
                  TextButton(
                      onPressed: () => supa.auth.signOut(), child: const Text('تسجيل الخروج')),
                ])
              : const CircularProgressIndicator(),
        ),
      );
    }
    final pages = [home, sell, money_, stock, reports, catalog];
    return Scaffold(
      appBar: AppBar(
        title: offline
            ? const Text('مفيش اتصال', style: TextStyle(fontSize: 14, color: Colors.red))
            : null,
        actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))],
        bottom: busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4), child: LinearProgressIndicator())
            : null,
      ),
      drawer: sideMenu(),
      body: SafeArea(
        child: ListView(
          key: ValueKey(tab),
          padding: const EdgeInsets.all(20),
          children: pages[tab](),
        ),
      ),
      bottomNavigationBar: Builder(builder: bottomBar),
    );
  }

  static const accent = Color(0xFF6366F1);
  static const grey = Color(0xFF6B6F8E);

  Widget navItem(IconData icon, String label, bool on, VoidCallback f, [int badge = 0]) =>
      Expanded(
        child: InkWell(
          onTap: f,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              child: Icon(icon, color: on ? accent : grey),
            ),
            Text(label, style: TextStyle(fontSize: 12, color: on ? accent : grey)),
          ]),
        ),
      );

  Widget bottomBar(BuildContext ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: SizedBox(
            height: 100,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: BarPainter())),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 72,
                child: Row(children: [
                  navItem(Icons.shopping_bag_outlined, 'السلة', tab == 1,
                      () => setState(() => tab = 1), cart.values.fold(0, (a, b) => a + b)),
                  navItem(Icons.account_balance_wallet_outlined, 'المصاريف', tab == 2,
                      () => setState(() => tab = 2)),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => tab = 0),
                      child: const Align(
                        alignment: Alignment(0, .7),
                        child: Text('المتجر', style: TextStyle(fontSize: 12, color: accent)),
                      ),
                    ),
                  ),
                  navItem(Icons.inventory_2_outlined, 'الجرد', tab == 3,
                      () => setState(() => tab = 3)),
                  navItem(Icons.menu, 'الإعدادات', false, () => Scaffold.of(ctx).openDrawer()),
                ]),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: GestureDetector(
                  onTap: () => setState(() => tab = 0),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [accent, Color(0xFFC026D3)]),
                      boxShadow: [BoxShadow(color: Color(0x556366F1), blurRadius: 12)],
                    ),
                    child: const Icon(Icons.storefront_outlined, color: Colors.white),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

// الشريط الأبيض وفيه تجويف ثابت للزرار اللي في النص
class BarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const top = 28.0;
    final cx = size.width / 2;
    final bar = Path()
      ..addRRect(RRect.fromLTRBR(0, top, size.width, size.height, const Radius.circular(30)));
    final hole = Path()..addOval(Rect.fromCircle(center: Offset(cx, top), radius: 36));
    final path = Path.combine(PathOperation.difference, bar, hole);
    canvas.drawShadow(path, Colors.black38, 8, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(BarPainter old) => false;
}

class Details extends StatefulWidget {
  final Map p;
  final void Function(int) onSell;
  const Details(this.p, this.onSell, {super.key});
  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  int q = 1;
  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final int stock = p['stock'];
    return Scaffold(
      appBar: AppBar(),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          height: 300,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(24)),
          child: Bottle(colors[p['cat']]!, 220, label: p['name']),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: Text(p['name'],
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          ),
          Text(money(p['price']),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        ]),
        Text('${p['cat']}  |  المخزون $stock'),
        if (notes[p['base'] ?? p['name']] != null) ...[
          const Divider(),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Column(children: [
                  Icon([Icons.eco, Icons.local_florist, Icons.spa][i], color: purple),
                  Text(['المقدمة', 'القلب', 'القاعدة'][i],
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(notes[p['base'] ?? p['name']]![i], textAlign: TextAlign.center),
                ]),
              ),
          ]),
        ],
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(
              onPressed: q > 1 ? () => setState(() => q--) : null,
              icon: const Icon(Icons.remove)),
          Padding(padding: const EdgeInsets.all(16), child: Text('$q')),
          IconButton.filledTonal(
              onPressed: q < stock ? () => setState(() => q++) : null,
              icon: const Icon(Icons.add)),
        ]),
        FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: purple, minimumSize: const Size.fromHeight(52)),
          onPressed: stock < q
              ? null
              : () {
                  Navigator.pop(context);
                  widget.onSell(q);
                },
          icon: const Icon(Icons.shopping_bag_outlined),
          label: Text(stock == 0 ? 'خلصان' : 'تسجيل بيع'),
        ),
      ]),
    );
  }
}

/// زجاجة عطر بلمسة دهبي، مرسومة بدل الصور
class Bottle extends StatelessWidget {
  final Color color;
  final double h;
  final String label;
  const Bottle(this.color, this.h, {this.label = '', super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: h * .68,
        height: h,
        child: CustomPaint(
          painter: BottlePainter(color),
          child: Padding(
            padding: EdgeInsets.fromLTRB(h * .08, h * .42, h * .08, h * .25),
            child: FittedBox(
              child: Text(label.toUpperCase(),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Color(0xFFF3D9A4), letterSpacing: 2)),
            ),
          ),
        ),
      );
}

class BottlePainter extends CustomPainter {
  final Color color;
  BottlePainter(this.color);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    const gold = LinearGradient(colors: [Color(0xFF8A602C), Color(0xFFFFE2A8), Color(0xFF8A602C)]);
    Paint g(Rect r) => Paint()..shader = gold.createShader(r);
    final neck = Rect.fromLTWH(w * .33, h * .18, w * .34, h * .08);
    c.drawRect(neck, g(neck));
    c.drawRRect(
        RRect.fromLTRBR(w * .23, 0, w * .77, h * .19, Radius.circular(w * .16)),
        Paint()..color = const Color(0xFF2B2622));
    final body = RRect.fromLTRBR(0, h * .25, w, h, Radius.circular(w * .22));
    c.drawShadow(Path()..addRRect(body), purple, 10, false);
    c.drawRRect(body, Paint()..color = color);
    final swoosh = Path()
      ..moveTo(w, h * .42)
      ..cubicTo(w * .55, h * .68, w * .9, h * .8, w * .45, h * .97)
      ..cubicTo(w, h * .9, w * .9, h * .7, w, h * .42);
    c.drawPath(swoosh, g(body.outerRect));
  }

  @override
  bool shouldRepaint(BottlePainter old) => old.color != color;
}

class SalePage extends StatefulWidget {
  final Map p;
  final num oil, grams;
  final void Function(int q, num price, String pay) onSell;
  const SalePage(this.p, this.oil, this.grams, this.onSell, {super.key});
  @override
  State<SalePage> createState() => _SalePageState();
}

class _SalePageState extends State<SalePage> {
  int q = 1;
  late num price = widget.p['price'];
  String pay = pays.first;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final left = widget.oil - widget.grams * q;
    return Scaffold(
      appBar: AppBar(title: const Text('بيع')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(child: Bottle(purple, 200, label: p['base'])),
        const SizedBox(height: 12),
        Text('${p['base']}  -  ${p['size']} مل',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        TextFormField(
          initialValue: '$price',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'سعر الزجاجة (ج.م)'),
          onChanged: (v) => setState(() => price = num.tryParse(v) ?? 0),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              onPressed: q > 1 ? () => setState(() => q--) : null,
              icon: const Icon(Icons.remove)),
          Text('$q'),
          IconButton(
              onPressed: left >= widget.grams ? () => setState(() => q++) : null,
              icon: const Icon(Icons.add)),
        ]),
        Text('هيتخصم ${widget.grams * q} جم زيت، والمتبقي $left جم', textAlign: TextAlign.center),
        Text('الفاتورة ${money(price * q)}',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, color: purple)),
        const SizedBox(height: 12),
        payChips(pay, (m) => setState(() => pay = m)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: price > 0 && left >= 0
              ? () {
                  Navigator.pop(context);
                  widget.onSell(q, price, pay);
                }
              : null,
          child: const Text('تأكيد البيع'),
        ),
      ]),
    );
  }
}
