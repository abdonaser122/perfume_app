// صفحة الجرد: فلتر (اليوم / الأسبوع / الشهر) وتلت تابات: زيوت، ازازة، وتاب تعدله براحتك
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'main.dart';

TextStyle cairo(double size, [FontWeight weight = FontWeight.w400, Color? color]) =>
    GoogleFonts.cairo(fontSize: size, fontWeight: weight, color: color);

// الأيقونات بتتحفظ باسمها، ولازم تفضل const عشان النسخة النهائية تتبني
const invIcons = <String, IconData>{
  'drop': Icons.water_drop,
  'bottle': Icons.liquor,
  'box': Icons.inventory_2,
  'flower': Icons.local_florist,
  'spa': Icons.spa,
  'star': Icons.star,
  'heart': Icons.favorite,
  'diamond': Icons.diamond,
  'fire': Icons.local_fire_department,
  'leaf': Icons.eco,
  'science': Icons.science,
  'gift': Icons.card_giftcard,
  'bag': Icons.shopping_bag,
  'tag': Icons.sell,
  'sun': Icons.wb_sunny,
  'moon': Icons.nightlight_round,
};

const invColors = [
  0xFF6A2C9B, 0xFF4F46E5, 0xFF1565C0, 0xFF00838F, 0xFF2E7D32, 0xFF9E9D24,
  0xFFB7791F, 0xFFE65100, 0xFFC62828, 0xFFAD1457, 0xFF6D4C41, 0xFF37474F,
];

class InvStyle {
  final String name;
  final int color;
  final String icon;
  const InvStyle(this.name, this.color, this.icon);
  IconData get data => invIcons[icon] ?? Icons.category;
  Color get tint => Color(color);
}

const tabIds = ['oil', 'bottle', 'custom'];
const tabDefaults = {
  'oil': InvStyle('زيوت', 0xFFB7791F, 'drop'),
  'bottle': InvStyle('ازازة', 0xFF1565C0, 'bottle'),
  'custom': InvStyle('إضافات', 0xFF2E7D32, 'box'),
};

List get _tabRows => store.value?['inv_tabs'] ?? [];
List get _itemRows => store.value?['inv_items'] ?? [];

InvStyle tabStyle(String id) {
  for (final r in _tabRows) {
    if (r['id'] == id) return InvStyle(r['name'], r['color'], r['icon']);
  }
  return tabDefaults[id]!;
}

Map? itemRow(String tab, String name) {
  for (final r in _itemRows) {
    if (r['tab'] == tab && r['name'] == name) return r as Map;
  }
  return null;
}

String trim(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

// ---------- الفترة ----------

const periods = ['اليوم', 'الأسبوع', 'الشهر'];

DateTime periodStart(int p) {
  final now = DateTime.now();
  if (p == 0) return DateTime(now.year, now.month, now.day);
  // الأسبوع بيبدأ السبت
  if (p == 1) return DateTime(now.year, now.month, now.day - (now.weekday + 1) % 7);
  return DateTime(now.year, now.month);
}

Future<List<Map<String, dynamic>>> salesSince(DateTime start) async {
  final all = <Map<String, dynamic>>[];
  // السيرفر بيرجع ١٠٠٠ صف بالكتير في المرة
  while (true) {
    final page = await supa
        .from('sales')
        .select('product_id, name, qty, grams')
        .gte('created_at', start.toUtc().toIso8601String())
        .order('id')
        .range(all.length, all.length + 999);
    all.addAll(page);
    if (page.length < 1000) return all;
  }
}

final _sizeSuffix = RegExp(r' (\d+) مل$');

// ---------- صفحة الجرد ----------

class StockPage extends StatefulWidget {
  const StockPage({super.key});
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  int period = 0;
  String tab = 'oil';

  void openTab(String id) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => id == 'oil' ? const OilsPage() : ItemsPage(id)));

  Widget periodBar() => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
            color: const Color(0xFFF4F1F8), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          for (var i = 0; i < periods.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => period = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                      color: period == i ? purple : Colors.transparent,
                      borderRadius: BorderRadius.circular(16)),
                  child: Text(periods[i],
                      textAlign: TextAlign.center,
                      style: cairo(15, FontWeight.w700,
                          period == i ? Colors.white : Colors.black54)),
                ),
              ),
            ),
        ]),
      );

  Widget tabCard(String id) {
    final s = tabStyle(id);
    final selected = tab == id;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: GestureDetector(
          onTap: () => setState(() => tab = id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
                color: selected ? s.tint : s.tint.withAlpha(24),
                borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              // الأيقونة بتفتح صفحة التاب على طول
              GestureDetector(
                onTap: () => openTab(id),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.white,
                  child: Icon(s.data, size: 30, color: s.tint),
                ),
              ),
              const SizedBox(height: 8),
              Text(s.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cairo(15, FontWeight.w700, selected ? Colors.white : Colors.black87)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget line(String label, String value, Color color, {VoidCallback? onTap}) => Card(
        elevation: 0,
        color: color.withAlpha(18),
        child: ListTile(
          onTap: onTap,
          title: Text(label, style: cairo(15, FontWeight.w600)),
          trailing: Text(value, style: cairo(15, FontWeight.w800, color)),
        ),
      );

  // ملخص التاب المختار خلال الفترة
  Widget details(List<Map<String, dynamic>> sales) {
    final s = tabStyle(tab);
    final sold = sales.where((x) => x['product_id'] != null);
    final when = periods[period];
    final rows = <Widget>[];

    if (tab == 'oil') {
      final used = <String, num>{};
      for (final x in sold) {
        final base = '${x['name']}'.replaceFirst(_sizeSuffix, '');
        used[base] = (used[base] ?? 0) + (x['grams'] as num);
      }
      final list = used.entries.where((e) => e.value > 0).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final total = list.fold<num>(0, (a, e) => a + e.value);
      rows.add(Stat(s.tint, 'الزيت المستهلك - $when', '${trim(total)} جم'));
      for (final e in list) {
        rows.add(line(e.key, '${trim(e.value)} جم', s.tint,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => MonthPage(e.key)))));
      }
    } else if (tab == 'bottle') {
      final count = <int, num>{for (final size in sizes) size: 0};
      for (final x in sold) {
        final m = _sizeSuffix.firstMatch('${x['name']}');
        if (m == null) continue;
        final size = int.parse(m[1]!);
        count[size] = (count[size] ?? 0) + (x['qty'] as num);
      }
      final total = count.values.fold<num>(0, (a, v) => a + v);
      rows.add(Stat(s.tint, 'الأزايز المتباعة - $when', trim(total)));
      for (final e in count.entries) {
        rows.add(line('${e.key} مل', trim(e.value), s.tint));
      }
    } else {
      final items = _itemRows.where((r) => r['tab'] == tab).toList();
      final total = items.fold<num>(0, (a, r) => a + (r['qty'] as num));
      rows.add(Stat(s.tint, 'الموجود دلوقتي', trim(total)));
      for (final r in items) {
        rows.add(line('${r['name']}', trim(r['qty']), s.tint));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (_, __, ___) {
          final s = tabStyle(tab);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 110), children: [
            periodBar(),
            const SizedBox(height: 16),
            Row(children: [for (final id in tabIds) tabCard(id)]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: s.tint, minimumSize: const Size.fromHeight(48)),
                  onPressed: () => openTab(tab),
                  icon: Icon(s.data),
                  label: Text('فتح ${s.name}', style: cairo(15, FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'تعديل التاب',
                onPressed: () => editSheet(context, tab: tab),
                icon: const Icon(Icons.edit_outlined),
              ),
            ]),
            const SizedBox(height: 16),
            FutureBuilder(
              // مفتاح لكل فترة عشان أرقام فترة ما تظهرش تحت اسم فترة تانية
              key: ValueKey(period),
              future: salesSince(periodStart(period)),
              builder: (_, snap) {
                if (snap.data != null) return details(snap.data!);
                if (snap.hasError) return const Center(child: Text('مش قادر أجيب المبيعات'));
                return const Center(child: CircularProgressIndicator());
              },
            ),
          ]);
        },
      );
}

class Stat extends StatelessWidget {
  final Color color;
  final String label;
  final String value;
  const Stat(this.color, this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, .3)!])),
        child: Column(children: [
          Text(label, style: cairo(14, FontWeight.w600, Colors.white70)),
          Text(value, style: cairo(34, FontWeight.w900, Colors.white)),
        ]),
      );
}

// ---------- صفحة الزيوت ----------

class OilsPage extends StatefulWidget {
  const OilsPage({super.key});
  @override
  State<OilsPage> createState() => _OilsPageState();
}

class _OilsPageState extends State<OilsPage> {
  String query = '';

  Widget chip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
            color: Colors.white.withAlpha(45), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: cairo(12, FontWeight.w700, Colors.white)),
      );

  Widget card(String n) {
    final row = itemRow('oil', n);
    final tab = tabStyle('oil');
    final style = InvStyle(n, row?['color'] ?? tab.color, row?['icon'] ?? tab.icon);
    final num grams = oilOf(n);
    final num price = row?['price'] ?? 0;
    final low = grams < 100;
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: style.tint.withAlpha(60),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => MonthPage(n))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [style.tint, Color.lerp(style.tint, Colors.white, .35)!])),
              child: Stack(children: [
                Center(child: Icon(style.data, size: 52, color: Colors.white)),
                PositionedDirectional(
                  top: 2,
                  end: 2,
                  child: IconButton(
                    onPressed: () => editSheet(context, tab: 'oil', item: n),
                    icon: const Icon(Icons.edit_outlined, size: 20, color: Colors.white),
                  ),
                ),
                if (low)
                  PositionedDirectional(top: 12, start: 10, child: chip('قرب يخلص')),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cairo(14, FontWeight.w800)),
              Text('${trim(grams)} جم',
                  style: cairo(18, FontWeight.w900, low ? minus : style.tint)),
              Text(price > 0 ? money(price) : 'من غير سعر',
                  style: cairo(12, FontWeight.w600, Colors.black45)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, _, __) {
          final s = tabStyle('oil');
          final all = perfumes;
          final shown =
              all.where((n) => n.toLowerCase().contains(query.toLowerCase())).toList();
          final total = all.fold<num>(0, (a, n) => a + oilOf(n));
          final low = all.where((n) => oilOf(n) < 100).length;
          return Scaffold(
            backgroundColor: const Color(0xFFF8F6FB),
            appBar: AppBar(
              title: Text(s.name, style: cairo(22, FontWeight.w800)),
              backgroundColor: const Color(0xFFF8F6FB),
            ),
            body: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                sliver: SliverList.list(children: [
                  Stat(s.tint, '${all.length} نوع  •  $low قرب يخلص', '${trim(total)} جم'),
                  TextField(
                    onChanged: (v) => setState(() => query = v),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن زيت',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28),
                          borderSide: BorderSide.none),
                    ),
                  ),
                ]),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      mainAxisExtent: 224),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => card(shown[i]),
                ),
              ),
            ]),
            bottomNavigationBar: AddButton(
                color: s.tint,
                label: 'إضافة زيت',
                onPressed: () => editSheet(context, tab: 'oil', adding: true)),
          );
        },
      );
}

class AddButton extends StatelessWidget {
  final Color color;
  final String label;
  final VoidCallback onPressed;
  const AddButton(
      {super.key, required this.color, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: color, minimumSize: const Size.fromHeight(56)),
            onPressed: onPressed,
            icon: const Icon(Icons.add),
            label: Text(label, style: cairo(17, FontWeight.w800)),
          ),
        ),
      );
}

// ---------- صفحة الازازة والتاب التالت ----------

class ItemsPage extends StatelessWidget {
  final String tab;
  const ItemsPage(this.tab, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, _, __) {
          final s = tabStyle(tab);
          final items = _itemRows.where((r) => r['tab'] == tab).toList();

          Future<void> change(Map r, int by) => send(
              context,
              () => supa
                  .from('inv_items')
                  .update({'qty': (r['qty'] as num) + by})
                  .eq('tab', tab)
                  .eq('name', r['name']));

          return Scaffold(
            appBar: AppBar(title: Text(s.name, style: cairo(22, FontWeight.w800))),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (items.isEmpty)
                Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('لسه مفيش حاجة', style: cairo(15)))),
              for (final r in items)
                Card(
                  elevation: 0,
                  color: Color(r['color']).withAlpha(24),
                  child: ListTile(
                    onTap: () => editSheet(context, tab: tab, item: r['name']),
                    leading: CircleAvatar(
                      backgroundColor: Color(r['color']),
                      child: Icon(invIcons[r['icon']] ?? Icons.category, color: Colors.white),
                    ),
                    title: Text(r['name'], style: cairo(15, FontWeight.w800)),
                    subtitle: Text(money(r['price']), style: cairo(12)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          onPressed: (r['qty'] as num) < 1 ? null : () => change(r, -1),
                          icon: const Icon(Icons.remove_circle_outline)),
                      Text(trim(r['qty']), style: cairo(17, FontWeight.w900)),
                      IconButton(
                          onPressed: () => change(r, 1),
                          icon: const Icon(Icons.add_circle_outline)),
                    ]),
                  ),
                ),
            ]),
            bottomNavigationBar: AddButton(
                color: s.tint,
                label: 'إضافة',
                onPressed: () => editSheet(context, tab: tab, adding: true)),
          );
        },
      );
}

// ---------- شاشة الإضافة والتعديل ----------

// من غير item و adding: تعديل التاب نفسه (الاسم واللون والأيقونة)
Future<void> editSheet(BuildContext context,
        {required String tab, String? item, bool adding = false}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => EditSheet(tab: tab, item: item, adding: adding),
    );

class EditSheet extends StatefulWidget {
  final String tab;
  final String? item;
  final bool adding;
  const EditSheet({super.key, required this.tab, this.item, this.adding = false});
  @override
  State<EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<EditSheet> {
  bool get isTab => widget.item == null && !widget.adding;
  bool get isOil => !isTab && widget.tab == 'oil';

  late final Map? row = widget.item == null ? null : itemRow(widget.tab, widget.item!);
  late final style = tabStyle(widget.tab);
  late int color = row?['color'] ?? style.color;
  late String icon = row?['icon'] ?? style.icon;
  late final name = TextEditingController(text: isTab ? style.name : widget.item ?? '');
  late final price =
      TextEditingController(text: row == null ? '' : trim(row!['price']));
  late final qty = TextEditingController(text: row == null ? '' : trim(row!['qty']));
  bool busy = false;
  String error = '';

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
      try {
        await reload();
      } catch (_) {}
      if (mounted) Navigator.pop(context);
      return;
    } catch (e) {
      error = '$e'.contains('23505')
          ? 'الاسم ده متسجل قبل كده'
          : 'الحفظ ما تمش. اتأكد من النت وإن ملف 5_inventory.sql اتشغل';
    }
    if (mounted) setState(() => busy = false);
  }

  void save() {
    final n = name.text.trim();
    if (n.isEmpty) return setState(() => error = 'اكتب الاسم');
    if (isTab) {
      run(() => supa
          .from('inv_tabs')
          .upsert({'id': widget.tab, 'name': n, 'color': color, 'icon': icon}));
      return;
    }
    final p = price.text.trim().isEmpty ? 0 : num.tryParse(price.text.trim());
    final q = qty.text.trim().isEmpty ? 0 : num.tryParse(qty.text.trim());
    if (p == null || p < 0) return setState(() => error = 'السعر غير صحيح');
    if (q == null || q < 0) return setState(() => error = 'العدد غير صحيح');
    final data = {'tab': widget.tab, 'name': n, 'color': color, 'icon': icon, 'price': p};

    if (isOil) {
      if (widget.adding && perfumes.any((x) => x.toLowerCase() == n.toLowerCase())) {
        return setState(() => error = 'الزيت ده متسجل قبل كده');
      }
      run(() async {
        if (widget.adding) {
          await supa.from('names').upsert({'name': n});
          await supa.rpc('add_oil', params: {'p_base': n, 'p_grams': 0});
        }
        await supa.from('inv_items').upsert(data);
      });
      return;
    }
    data['qty'] = q;
    run(() => widget.adding
        ? supa.from('inv_items').insert(data)
        : supa.from('inv_items').update(data).eq('tab', widget.tab).eq('name', widget.item!));
  }

  void remove() => run(
      () => supa.from('inv_items').delete().eq('tab', widget.tab).eq('name', widget.item!));

  InputDecoration field(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: const Color(0xFFF6F3FA),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final title = isTab
        ? 'تعديل التاب'
        : widget.adding
            ? (isOil ? 'إضافة زيت' : 'إضافة')
            : (isOil ? widget.item! : 'تعديل');
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, textAlign: TextAlign.center, style: cairo(19, FontWeight.w800)),
            const SizedBox(height: 14),
            Text('اللون', style: cairo(14, FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (final c in invColors)
                GestureDetector(
                  onTap: () => setState(() => color = c),
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: Color(c),
                    child: color == c ? const Icon(Icons.check, color: Colors.white) : null,
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            Text('الأيقونة', style: cairo(14, FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in invIcons.entries)
                GestureDetector(
                  onTap: () => setState(() => icon = e.key),
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: icon == e.key ? Color(color) : const Color(0xFFF1EEF5),
                    child: Icon(e.value,
                        color: icon == e.key ? Colors.white : Colors.black54),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            // اسم الزيت الموجود بيتغير من تعديل العطر في المتجر
            if (!isOil || widget.adding)
              TextField(
                  controller: name, decoration: field(isOil ? 'اسم الزيت' : 'الاسم')),
            if (!isTab) ...[
              const SizedBox(height: 10),
              TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: field('السعر')),
              if (!isOil) ...[
                const SizedBox(height: 10),
                TextField(
                    controller: qty,
                    keyboardType: TextInputType.number,
                    decoration: field('العدد')),
              ],
            ],
            if (error.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error,
                      textAlign: TextAlign.center, style: cairo(13, FontWeight.w700, minus))),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Color(color), minimumSize: const Size.fromHeight(54)),
              onPressed: busy ? null : save,
              child: Text(busy ? 'استنى...' : 'حفظ', style: cairo(17, FontWeight.w800)),
            ),
            if (!isTab && !isOil && !widget.adding)
              TextButton(
                  onPressed: busy ? null : remove,
                  child: Text('حذف', style: cairo(14, FontWeight.w700, minus))),
          ]),
        ),
      ),
    );
  }
}
