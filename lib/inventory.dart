// صفحة الجرد: فلتر بالفترة، وتلت تابات، وصفحة الزيوت
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart';

TextStyle cairo(double size, [FontWeight weight = FontWeight.w400, Color? color]) =>
    GoogleFonts.cairo(fontSize: size, fontWeight: weight, color: color);

// الأيقونات بتتحفظ باسمها، والمعروض في الاختيار بس أول صف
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
const pickIcons = ['drop', 'bottle', 'box', 'flower', 'spa', 'star'];

// كل الألوان من نفس عيلة البنفسجي
const pickColors = [0xFF6A2FC8, 0xFF25134D, 0xFF9D71E8, 0xFF4A1F99, 0xFF8246DD];

// لون قديم متسجل من برة العيلة بيتعرض بالبنفسجي الأساسي
int brandColor(int c) => pickColors.contains(c) ? c : 0xFF6A2FC8;

class InvStyle {
  final String name;
  final int color;
  final String icon;
  const InvStyle(this.name, this.color, this.icon);
  IconData get data => invIcons[icon] ?? Icons.category;
  Color get tint => Color(brandColor(color));
}

const tabIds = ['oil', 'bottle', 'custom'];
const tabDefaults = {
  'oil': InvStyle('زيوت', 0xFF6A2FC8, 'drop'),
  'bottle': InvStyle('ازازة', 0xFF25134D, 'bottle'),
  'custom': InvStyle('إضافات', 0xFF9D71E8, 'box'),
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

num? firstPrice(String n) {
  for (final size in sizes) {
    final p = productOf(n, size);
    if (p != null) return p['price'] as num;
  }
  return null;
}

// ---------- الفترة ----------

const periodNames = ['اليوم', 'الأسبوع', 'الشهر', 'أيام'];

// الفترة من أول يوم لحد دلوقتي
DateTimeRange spanFor(int p, int days, DateTimeRange? custom) {
  final now = DateTime.now();
  if (custom != null) {
    return DateTimeRange(
        start: custom.start,
        end: DateTime(custom.end.year, custom.end.month, custom.end.day, 23, 59, 59));
  }
  final today = DateTime(now.year, now.month, now.day);
  final start = switch (p) {
    0 => today,
    // الأسبوع بيبدأ السبت
    1 => today.subtract(Duration(days: (now.weekday + 1) % 7)),
    2 => DateTime(now.year, now.month),
    _ => today.subtract(Duration(days: days - 1)),
  };
  return DateTimeRange(start: start, end: now);
}

Future<List<Map<String, dynamic>>> salesBetween(DateTimeRange r) async {
  final all = <Map<String, dynamic>>[];
  // السيرفر بيرجع ١٠٠٠ صف بالكتير في المرة
  while (true) {
    final page = await supa
        .from('sales')
        .select('product_id, name, qty, grams')
        .gte('created_at', r.start.toUtc().toIso8601String())
        .lte('created_at', r.end.toUtc().toIso8601String())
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
  int days = 7;
  DateTimeRange? custom;
  String tab = 'oil';

  DateTimeRange get span => spanFor(period, days, custom);

  String get label => custom != null
      ? '${dayKey(custom!.start)}  ←  ${dayKey(custom!.end)}'
      : period == 3
          ? 'آخر $days يوم'
          : periodNames[period];

  void openTab(String id) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => id == 'oil' ? const OilsPage() : ItemsPage(id)));

  void selectPeriod(int i) => setState(() {
        period = i;
        custom = null;
      });

  Future<void> pickDays() async {
    final r = await ask(context, 'عدد الأيام', ['عدد الأيام'], numbers: true);
    if (r == null || !mounted) return;
    final n = int.tryParse(r[0]);
    if (n == null || n < 1 || n > 365) return toast(context, 'اكتب رقم من 1 لـ 365');
    setState(() {
      days = n;
      period = 3;
      custom = null;
    });
  }

  Future<void> pickCustom() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: custom,
      helpText: 'من يوم لحد يوم',
    );
    if (r != null && mounted) setState(() => custom = r);
  }

  Widget periodBar() => Row(children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
                color: lilac, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              for (var i = 0; i < periodNames.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => i == 3 ? pickDays() : selectPeriod(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                          color: period == i && custom == null ? purple : Colors.transparent,
                          borderRadius: BorderRadius.circular(16)),
                      child: Text(
                          i == 3 && period == 3 && custom == null
                              ? '$days يوم'
                              : periodNames[i],
                          textAlign: TextAlign.center,
                          style: cairo(14, FontWeight.w700,
                              period == i && custom == null ? Colors.white : Colors.black54)),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'من تاريخ لتاريخ',
          onPressed: pickCustom,
          icon: Icon(Icons.calendar_month, color: custom != null ? purple : null),
        ),
      ]);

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
                color: selected ? s.tint : Colors.white,
                border: Border.all(color: selected ? s.tint : hairline),
                borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              // الأيقونة بتفتح صفحة التاب على طول
              GestureDetector(
                onTap: () => openTab(id),
                child: CircleAvatar(
                  radius: 28,
                  backgroundColor: selected ? Colors.white : lilac,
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

  Widget line(String text, String value, Color color, {VoidCallback? onTap}) => Card(
        child: ListTile(
          onTap: onTap,
          title: Text(text, style: cairo(15, FontWeight.w600)),
          trailing: Text(value, style: cairo(15, FontWeight.w800, color)),
        ),
      );

  // صف مقاس الزجاجة: عدد المباع في الفترة، والباقي (بيتزود من المشتريات بس)
  Widget bottleRow(int size, num sold, num remaining) {
    final tint = tabStyle('bottle').tint;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Expanded(child: Text('$size مل', style: cairo(16, FontWeight.w800))),
          Column(children: [
            Text('عدد المباع', style: cairo(12, FontWeight.w600, Colors.black54)),
            Text(trim(sold), style: cairo(20, FontWeight.w900, tint)),
          ]),
          const SizedBox(width: 20),
          Column(children: [
            Text('الباقي', style: cairo(12, FontWeight.w600, Colors.black54)),
            Text(trim(remaining), style: cairo(20, FontWeight.w900)),
          ]),
        ]),
      ),
    );
  }

  // ملخص التاب المختار خلال الفترة
  Widget details(List<Map<String, dynamic>> sales) {
    final s = tabStyle(tab);
    final sold = sales.where((x) => x['product_id'] != null);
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
      rows.add(Stat(s.tint, 'الزيت المستهلك - $label', '${trim(total)} جم'));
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
      rows.add(Stat(s.tint, 'الأزايز المتباعة - $label', trim(total)));
      for (final size in sizes) {
        final remaining = (itemRow('bottle', '$size مل')?['qty'] ?? 0) as num;
        rows.add(bottleRow(size, count[size] ?? 0, remaining));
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
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton.filledTonal(
                tooltip: 'تعديل التاب',
                onPressed: () => editSheet(context, tab: tab),
                icon: Icon(Icons.edit_outlined, color: s.tint),
              ),
            ]),
            const SizedBox(height: 12),
            FutureBuilder(
              // مفتاح لكل فترة عشان أرقام فترة ما تظهرش تحت اسم فترة تانية
              key: ValueKey('$label-${span.start}'),
              future: salesBetween(span),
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
            color: Colors.white.withAlpha(230), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: cairo(12, FontWeight.w700, minus)),
      );

  Widget card(String n) {
    final row = itemRow('oil', n);
    final tint = Color(brandColor(row?['color'] ?? tabStyle('oil').color));
    final num grams = oilOf(n);
    final price = firstPrice(n);
    final low = grams < 100;
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: tint.withAlpha(60),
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
                      colors: [tint.withAlpha(40), Colors.white])),
              child: Stack(fit: StackFit.expand, children: [
                Padding(padding: const EdgeInsets.all(12), child: perfumePhoto(n)),
                PositionedDirectional(
                  top: 2,
                  end: 2,
                  child: IconButton(
                    tooltip: 'تعديل الاسم والصورة',
                    onPressed: () => showDialog(
                        context: context, builder: (_) => OilInfoDialog(n)),
                    icon: Icon(Icons.edit_outlined, size: 20, color: tint),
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
                  style: cairo(18, FontWeight.w900, low ? minus : tint)),
              Text(price != null ? money(price) : 'حدد السعر',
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
          final shown =
              perfumes.where((n) => n.toLowerCase().contains(query.toLowerCase())).toList();
          return Scaffold(
            appBar: pageBar(context, s.name),
            body: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                sliver: SliverToBoxAdapter(
                  child: TextField(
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
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      mainAxisExtent: 250),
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

// اسم الزيت وصورته: الاسم بيتغير في كل المكان (المتجر والمبيعات والجرد)
class OilInfoDialog extends StatefulWidget {
  final String name;
  const OilInfoDialog(this.name, {super.key});
  @override
  State<OilInfoDialog> createState() => _OilInfoDialogState();
}

class _OilInfoDialogState extends State<OilInfoDialog> {
  late final name = TextEditingController(text: widget.name);
  Uint8List? picked;
  bool busy = false;
  String error = '';

  Future<void> pick() async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (mounted) setState(() => picked = bytes);
  }

  Future<void> save() async {
    final newName = name.text.trim();
    if (newName.isEmpty) return setState(() => error = 'اكتب الاسم');
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (newName != widget.name) {
        await supa.rpc('rename_perfume', params: {'p_old': widget.name, 'p_new': newName});
      }
      if (picked != null) {
        final path = '${DateTime.now().microsecondsSinceEpoch}.jpg';
        await supa.storage.from('perfumes').uploadBinary(path, picked!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
        final url = supa.storage.from('perfumes').getPublicUrl(path);
        await supa.from('names').upsert({'name': newName, 'image': url});
      }
      try {
        await reload();
      } catch (_) {}
      if (mounted) Navigator.pop(context);
      return;
    } on PostgrestException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'مشكلة في الاتصال، راجع قبل ما تعيد';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('تعديل الزيت', style: cairo(19, FontWeight.w800)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: busy ? null : pick,
              child: Container(
                height: 170,
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: const Color(0xFFF6F3FC),
                    borderRadius: BorderRadius.circular(20)),
                child: picked != null
                    ? Image.memory(picked!, fit: BoxFit.contain)
                    : perfumePhoto(widget.name),
              ),
            ),
            TextButton.icon(
                onPressed: busy ? null : pick,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(picked == null ? 'تغيير الصورة' : 'تم اختيار الصورة',
                    style: cairo(14, FontWeight.w700))),
            const SizedBox(height: 8),
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: 'اسم الزيت',
                labelStyle: cairo(14, FontWeight.w600, Colors.black54),
                filled: true,
                fillColor: pageBg,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
              ),
            ),
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(error,
                    textAlign: TextAlign.center, style: cairo(13, FontWeight.w700, minus)),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: Text('إلغاء', style: cairo(15))),
          FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'استنى...' : 'حفظ', style: cairo(15, FontWeight.w800))),
        ],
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
          return Scaffold(
            appBar: pageBar(context, s.name),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              if (items.isEmpty)
                Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('لسه مفيش حاجة', style: cairo(15)))),
              for (final r in items)
                Card(
                  child: ListTile(
                    onTap: () => editSheet(context, tab: tab, item: r['name']),
                    leading: CircleAvatar(
                      backgroundColor: Color(brandColor(r['color'])),
                      child: Icon(invIcons[r['icon']] ?? Icons.category, color: Colors.white),
                    ),
                    title: Text(r['name'], style: cairo(15, FontWeight.w800)),
                    subtitle: Text(money(r['price']), style: cairo(12)),
                    trailing: Text(trim(r['qty']), style: cairo(18, FontWeight.w900)),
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

// اختيار طريقة الدفع للشراء: المبلغ بيخصم من الخزنة
Future<String?> pickPay(BuildContext context) => showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('الدفع من إيه؟', style: cairo(18, FontWeight.w800)),
        children: [
          for (final m in pays)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, m),
              child: Text(m, style: cairo(16, FontWeight.w700)),
            ),
        ],
      ),
    );

// ---------- المشتريات: كل الإضافات من هنا بس ----------

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});
  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  static const kindNames = {'oil': 'زيت', 'bottle': 'ازازة', 'custom': 'صنف'};

  Future<List<Map<String, dynamic>>> log() async => supa
      .from('purchases')
      .select()
      .order('id', ascending: false)
      .limit(100);

  Future<void> add(String kind, String name, String unit) async {
    final r = await ask(context, 'إضافة $name', [unit, 'سعر الشراء (ج.م)'], numbers: true);
    if (r == null || !mounted) return;
    final v = num.tryParse(r[0].trim());
    if (v == null || v <= 0) return toast(context, 'اكتب الكمية صح');
    final price = r[1].trim().isEmpty ? 0 : num.tryParse(r[1].trim());
    if (price == null || price < 0) return toast(context, 'سعر الشراء غير صحيح');
    String? pay;
    if (price > 0) {
      pay = await pickPay(context);
      if (pay == null || !mounted) return;
    }
    final ok = await send(
        context,
        () => supa.rpc('add_purchase', params: {
              'p_kind': kind,
              'p_name': name,
              'p_amount': v,
              'p_by': supa.auth.currentUser?.email ?? '-',
              'p_price': price,
              'p_pay': pay,
            }));
    if (ok && mounted) {
      toast(context, 'تمت الإضافة');
      setState(() {});
    }
  }

  int tab = 1; // يبدأ على الزيوت
  String query = '';

  // تاب تفاصيل العطر: أسعار الأحجام وكمية الزيت. من غير اسم يبقى عطر جديد
  Future<void> openPerfume([String? name]) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => PerfumeSheet(name),
    );
    if (ok == true && mounted) {
      toast(context, 'تم الحفظ');
      setState(() {});
    }
  }

  Widget section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(title, style: cairo(18, FontWeight.w800)),
      );

  // شريط التقسيم: زيوت / أزايز / أصناف
  Widget tabBar() => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
            color: lilac, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                      color: tab == i ? purple : Colors.transparent,
                      borderRadius: BorderRadius.circular(16)),
                  child: Text(const ['الإضافات', 'الزيوت', 'الأزايز', 'الأصناف'][i],
                      textAlign: TextAlign.center,
                      style: cairo(14, FontWeight.w700,
                          tab == i ? Colors.white : Colors.black54)),
                ),
              ),
            ),
        ]),
      );

  // كارت زي كروت المتجر: صورة أو أيقونة فوق، والاسم والرصيد تحت، وزرار + لما تضغط تضيف كمية
  Widget gridCard({
    required String title,
    required String sub,
    required Color color,
    required Widget child,
    required VoidCallback onTap,
  }) =>
      Card(
        elevation: 0,
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: hairline)),
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Container(
                color: color.withAlpha(18),
                padding: const EdgeInsets.all(12),
                child: child,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: cairo(14, FontWeight.w800)),
                Row(children: [
                  Expanded(
                      child: Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: cairo(12, FontWeight.w700, color))),
                  Icon(Icons.add_circle, color: color, size: 24),
                ]),
              ]),
            ),
          ]),
        ),
      );

  Widget grid(List<Widget> cards) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.74,
        children: cards,
      );

  Widget empty(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text(text, style: cairo(14))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'المشتريات'),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (_, __, ___) {
            // كل الزيوت والأزايز والأصناف اللي في البرنامج بتظهر هنا تلقائي
            final allNames = <String>{
              ...perfumes,
              ...((store.value?['oil'] ?? {}) as Map).keys.cast<String>(),
            }.toList()
              ..sort();
            final oilNames = allNames
                .where((n) => n.toLowerCase().contains(query.toLowerCase()))
                .toList();
            final customs = _itemRows.where((r) => r['tab'] == 'custom').toList();
            final oilTint = tabStyle('oil').tint;
            final bottleTint = tabStyle('bottle').tint;
            final customTint = tabStyle('custom').tint;

            final Widget logs = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              section('آخر الإضافات'),
            FutureBuilder(
              future: log(),
              builder: (_, snap) {
                if (snap.hasError) return Text('مش قادر أجيب الإضافات', style: cairo(14));
                final list = snap.data;
                if (list == null) return const Center(child: CircularProgressIndicator());
                if (list.isEmpty) {
                    return emptyNote(
                      icon: Icons.add_box_outlined,
                      text: 'لسه مفيش إضافات',
                      hint: 'كل إضافة للمخزون هتظهر هنا.',
                      button: 'عطر جديد',
                      onTap: () => openPerfume(),
                    );
                  }
                return Column(children: [
                  for (final e in list)
                    Card(
                      elevation: 0,
                      child: ListTile(
                        title: Text('${kindNames[e['kind']]} · ${e['name']}',
                            style: cairo(14, FontWeight.w700)),
                        subtitle: Text(when(e['created_at']), style: cairo(12)),
                        trailing: Text('+${trim(e['amount'])}',
                            style: cairo(16, FontWeight.w900, const Color(0xFF1B8A4B))),
                      ),
                    ),
                ]);
              },
            ),

            ]);
            final Widget content = switch (tab) {
              0 => logs,
              1 => Column(children: [
                  TextFormField(
                    initialValue: query,
                    onChanged: (v) => setState(() => query = v),
                    decoration: const InputDecoration(
                        hintText: 'ابحث عن عطر', prefixIcon: Icon(Icons.search)),
                  ),
                  const SizedBox(height: 12),
                  grid([
                    gridCard(
                      title: 'عطر جديد',
                      sub: 'إضافة',
                      color: oilTint,
                      child: Icon(Icons.add, size: 72, color: oilTint),
                      onTap: () => openPerfume(),
                    ),
                    for (final n in oilNames)
                      gridCard(
                        title: n,
                        sub: '${trim(oilOf(n))} جم',
                        color: oilTint,
                        child: perfumePhoto(n),
                        onTap: () => openPerfume(n),
                      ),
                  ]),
                ]),
              2 => grid([
                  for (final size in sizes)
                    gridCard(
                      title: '$size مل',
                      sub: '${trim((itemRow('bottle', '$size مل')?['qty'] ?? 0) as num)} باقي',
                      color: bottleTint,
                      child: Icon(Icons.local_drink_outlined, size: 72, color: bottleTint),
                      onTap: () => add('bottle', '$size مل', 'عدد الأزايز'),
                    ),
                ]),
              _ => customs.isEmpty
                  ? emptyNote(
                      icon: Icons.inventory_2_outlined,
                      text: 'مفيش أصناف لسه',
                      hint: 'ضيف الأصناف من تاب الإضافات في المخزون، وبعدين تظهر هنا.',
                    )
                  : grid([
                      for (final r in customs)
                        gridCard(
                          title: '${r['name']}',
                          sub: '${trim(r['qty'])} متاح',
                          color: customTint,
                          child: Icon(Icons.inventory_2_outlined, size: 64, color: customTint),
                          onTap: () => add('custom', '${r['name']}', 'العدد'),
                        ),
                    ]),
            };

            return ListView(padding: const EdgeInsets.all(16), children: [
              tabBar(),
              const SizedBox(height: 14),
              content,
            ]);
          },
        ),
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
  late int color = brandColor(row?['color'] ?? style.color);
  late String icon = row?['icon'] ?? style.icon;
  late final name = TextEditingController(text: isTab ? style.name : widget.item ?? '');
  late final price =
      TextEditingController(text: row == null ? '' : trim(row!['price']));
  late final qty = TextEditingController(text: row == null ? '' : trim(row!['qty']));
  // أسعار الزيت لكل حجم، بتتحفظ في المنتجات زي المتجر
  late final sizePrices = {
    for (final s in sizes)
      s: TextEditingController(
          text: widget.item == null ? '' : '${productOf(widget.item!, s)?['price'] ?? ''}')
  };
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
    if (isTab) {
      if (n.isEmpty) return setState(() => error = 'اكتب الاسم');
      run(() => supa
          .from('inv_tabs')
          .upsert({'id': widget.tab, 'name': n, 'color': color, 'icon': icon}));
      return;
    }

    if (isOil) {
      final base = widget.adding ? n : widget.item!;
      if (base.isEmpty) return setState(() => error = 'اكتب اسم الزيت');
      if (widget.adding && perfumes.any((x) => x.toLowerCase() == base.toLowerCase())) {
        return setState(() => error = 'الزيت ده متسجل قبل كده');
      }
      final values = <int, num>{};
      for (final s in sizes) {
        final text = sizePrices[s]!.text.trim();
        if (text.isEmpty) continue;
        final v = num.tryParse(text);
        if (v == null || v <= 0) return setState(() => error = 'السعر غير صحيح');
        values[s] = v;
      }
      run(() async {
        if (widget.adding) {
          await supa.from('names').upsert({'name': base});
          await supa.rpc('add_oil', params: {'p_base': base, 'p_grams': 0});
        }
        await supa.from('inv_items').upsert({
          'tab': 'oil',
          'name': base,
          'color': color,
          'icon': icon,
          'price': 0,
          'qty': 0,
        });
        for (final e in values.entries) {
          final p = productOf(base, e.key);
          if (p == null) {
            await supa.from('products').insert({
              'name': '$base ${e.key} مل',
              'base': base,
              'size': e.key,
              'price': e.value,
            });
          } else if (p['price'] != e.value) {
            await supa.from('products').update({'price': e.value}).eq('id', p['id']);
          }
        }
      });
      return;
    }

    if (n.isEmpty) return setState(() => error = 'اكتب الاسم');
    final p = price.text.trim().isEmpty ? 0 : num.tryParse(price.text.trim());
    final q = qty.text.trim().isEmpty ? 0 : num.tryParse(qty.text.trim());
    if (p == null || p < 0) return setState(() => error = 'السعر غير صحيح');
    if (q == null || q < 0) return setState(() => error = 'العدد غير صحيح');
    final data = {
      'tab': widget.tab,
      'name': n,
      'color': color,
      'icon': icon,
      'price': p,
      'qty': q,
    };
    run(() => widget.adding
        ? supa.from('inv_items').insert(data)
        : supa.from('inv_items').update(data).eq('tab', widget.tab).eq('name', widget.item!));
  }

  void remove() => run(
      () => supa.from('inv_items').delete().eq('tab', widget.tab).eq('name', widget.item!));

  InputDecoration field(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: pageBg,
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
              for (final c in pickColors)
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
              for (final k in pickIcons)
                GestureDetector(
                  onTap: () => setState(() => icon = k),
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: icon == k ? Color(color) : const Color(0xFFF2E9FF),
                    child: Icon(invIcons[k],
                        color: icon == k ? Colors.white : Colors.black54),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            if (isOil) ...[
              if (widget.adding) ...[
                TextField(controller: name, decoration: field('اسم الزيت')),
                const SizedBox(height: 10),
              ],
              for (final s in sizes) ...[
                TextField(
                  controller: sizePrices[s],
                  keyboardType: TextInputType.number,
                  decoration: field('سعر $s مل'),
                ),
                const SizedBox(height: 10),
              ],
            ] else ...[
              if (!isTab) TextField(controller: name, decoration: field('الاسم')),
              if (isTab) TextField(controller: name, decoration: field('اسم التاب')),
              if (!isTab) ...[
                const SizedBox(height: 10),
                TextField(
                    controller: price,
                    keyboardType: TextInputType.number,
                    decoration: field('السعر')),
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

class PerfumeSheet extends StatefulWidget {
  final String? name;
  const PerfumeSheet(this.name, {super.key});
  @override
  State<PerfumeSheet> createState() => _PerfumeSheetState();
}

class _PerfumeSheetState extends State<PerfumeSheet> {
  late final name = TextEditingController(text: widget.name ?? '');
  late final prices = {
    for (final size in sizes)
      size: TextEditingController(
          text: widget.name == null ? '' : '${productOf(widget.name!, size)?['price'] ?? ''}')
  };
  final grams = TextEditingController();
  final buyPrice = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    grams.dispose();
    buyPrice.dispose();
    for (final c in prices.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    final base = name.text.trim();
    if (base.isEmpty) return toast(context, 'اكتب اسم العطر');
    if (widget.name == null && perfumes.contains(base)) {
      return toast(context, 'العطر موجود قبل كده');
    }
    // الخانة الفاضية معناها من غير تغيير
    final values = <int, num>{};
    for (final size in sizes) {
      final text = prices[size]!.text.trim();
      if (text.isEmpty) continue;
      final v = num.tryParse(text);
      if (v == null || v <= 0) return toast(context, 'سعر $size مل غير صحيح');
      values[size] = v;
    }
    final g = grams.text.trim().isEmpty ? 0 : num.tryParse(grams.text.trim());
    if (g == null || g < 0) return toast(context, 'الكمية غير صحيحة');
    final bp = buyPrice.text.trim().isEmpty ? 0 : num.tryParse(buyPrice.text.trim());
    if (bp == null || bp < 0) return toast(context, 'سعر الشراء غير صحيح');
    if (bp > 0 && g <= 0) return toast(context, 'اكتب كمية الزيت مع سعر الشراء');
    String? pay;
    if (bp > 0) {
      pay = await pickPay(context);
      if (pay == null || !mounted) return;
    }

    setState(() => busy = true);
    final ok = await send(context, () async {
      if (widget.name == null) await supa.from('names').insert({'name': base});
      for (final e in values.entries) {
        final p = productOf(base, e.key);
        if (p == null) {
          await supa.from('products').insert({
            'name': '$base ${e.key} مل',
            'base': base,
            'size': e.key,
            'price': e.value,
          });
        } else if (p['price'] != e.value) {
          await supa.from('products').update({'price': e.value}).eq('id', p['id']);
        }
      }
      if (g > 0) {
        await supa.rpc('add_purchase', params: {
          'p_kind': 'oil',
          'p_name': base,
          'p_amount': g,
          'p_by': supa.auth.currentUser?.email ?? '-',
          'p_price': bp,
          'p_pay': pay,
        });
      }
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget field(TextEditingController c, String label, {bool numbers = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType:
              numbers ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.name ?? 'عطر جديد',
              textAlign: TextAlign.center, style: cairo(19, FontWeight.w800)),
          const SizedBox(height: 14),
          if (widget.name == null) field(name, 'اسم العطر', numbers: false),
          for (final size in sizes) field(prices[size]!, 'سعر $size مل (ج.م)'),
          field(
              grams,
              widget.name == null
                  ? 'كمية الزيت بالجرام'
                  : 'إضافة زيت بالجرام (الموجود ${trim(oilOf(widget.name!))})'),
          field(buyPrice, 'سعر شراء الكمية دي (ج.م) - اختياري'),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: busy ? null : save,
            child: Text(busy ? 'استنى...' : 'حفظ', style: cairo(16, FontWeight.w800, Colors.white)),
          ),
        ]),
      );
}
