// التقرير الشامل، وتنبيه "متنساش" أول ما البرنامج يفتح
import 'package:flutter/material.dart';

import 'inventory.dart';
import 'main.dart';
import 'sales.dart';

// أقل من كده بيطلع في التنبيه
const lowBottles = 20;

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

// ---------- التقرير الشامل ----------

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  DateTimeRange range = DateTimeRange(start: _today(), end: _today());
  late Future<List<Map<String, dynamic>>> sales = load();

  // آخر يوم بيتحسب لحد آخر ثانية فيه
  Future<List<Map<String, dynamic>>> load() => salesRows(DateTimeRange(
      start: range.start,
      end: DateTime(range.end.year, range.end.month, range.end.day, 23, 59, 59)));

  void show(DateTime start, DateTime end) => setState(() {
        range = DateTimeRange(start: start, end: end);
        sales = load();
      });

  Future<void> pick(String kind) async {
    if (kind == 'today') return show(_today(), _today());
    if (kind == 'day') {
      final d = await showDatePicker(
        context: context,
        initialDate: range.start,
        firstDate: DateTime(2024),
        lastDate: _today(),
        helpText: 'اختار يوم',
      );
      if (d != null && mounted) show(d, d);
      return;
    }
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: _today(),
      initialDateRange: range,
      helpText: 'من يوم لحد يوم',
    );
    if (r != null && mounted) show(r.start, r.end);
  }

  String get label {
    final from = dayKey(range.start), to = dayKey(range.end);
    if (from != to) return 'من $from لـ $to';
    return from == dayKey(_today()) ? 'النهارده · $from' : from;
  }

  Widget figure(String title, String value, IconData icon, Color color) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(children: [
              CircleAvatar(
                  backgroundColor: color.withAlpha(28), child: Icon(icon, color: color)),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center, style: cairo(13, FontWeight.w600, muted)),
              FittedBox(child: Text(value, style: cairo(20, FontWeight.w900, color))),
            ]),
          ),
        ),
      );

  Widget heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(text, style: cairo(17, FontWeight.w800)),
      );

  Widget row(String title, String value, [String? sub]) => Card(
        child: ListTile(
          title: Text(title, style: cairo(15, FontWeight.w700)),
          subtitle: sub == null ? null : Text(sub, style: cairo(12, FontWeight.w500, muted)),
          trailing: Text(value, style: cairo(15, FontWeight.w900, purple)),
        ),
      );

  List<Widget> body(List<Map<String, dynamic>> lines) {
    // المبيعات والمصاريف من الخزنة، زي صفحة المصاريف بالظبط
    final period = moves(dayKey(range.start), dayKey(range.end));
    final expenses = period.where(isExpense).toList();
    final num sold = sum(period.where((e) => !isExpense(e) && !isHandover(e)));
    final num spent = -sum(expenses);

    final size = RegExp(r' (\d+) مل$');
    final bottles = <int, num>{for (final s in sizes) s: 0};
    final oils = <String, (num, num)>{}; // الاسم: (عبوات، جرامات)
    for (final x in lines) {
      if (x['product_id'] == null) continue;
      final m = size.firstMatch('${x['name']}');
      if (m == null) continue;
      final num qty = x['qty'] ?? 1;
      final s = int.parse(m[1]!);
      bottles[s] = (bottles[s] ?? 0) + qty;
      final base = '${x['name']}'.replaceFirst(size, '');
      final old = oils[base] ?? (0, 0);
      oils[base] = (old.$1 + qty, old.$2 + (x['grams'] ?? 0));
    }
    final list = oils.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2));
    final num grams = list.fold<num>(0, (a, e) => a + e.value.$2);
    final num count = bottles.values.fold<num>(0, (a, v) => a + v);

    return [
      Row(children: [
        figure('قيمة المبيعات', money(sold), Icons.trending_up, plus),
        figure('قيمة المصروفات', money(spent), Icons.trending_down, minus),
      ]),
      Row(children: [
        figure('الزيوت المباعة', '${list.length} صنف', Icons.water_drop_outlined, purple),
        figure('الأزايز المتباعة', trim(count), Icons.liquor_outlined, purple),
      ]),
      Row(children: [
        figure('الزيت المستهلك', '${trim(grams)} جم', Icons.scale_outlined, purpleDark),
        figure('الصافي', money(sold - spent), Icons.account_balance_wallet_outlined,
            sold - spent < 0 ? minus : plus),
      ]),
      heading('الأزايز حسب المقاس'),
      for (final s in sizes) row('$s مل', trim(bottles[s] ?? 0)),
      heading('الزيوت المباعة'),
      if (list.isEmpty) const Text('مفيش مبيعات في المدة دي'),
      for (final e in list)
        row(e.key, '${trim(e.value.$2)} جم', '${trim(e.value.$1)} عبوة'),
      heading('المصروفات'),
      if (expenses.isEmpty) const Text('مفيش مصروفات في المدة دي'),
      for (final e in expenses) moveTile(e),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'التقرير الشامل', actions: [
          PopupMenuButton<String>(
            tooltip: 'اختار المدة',
            icon: const Icon(Icons.calendar_month, color: purple),
            onSelected: pick,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'today', child: Text('النهارده')),
              PopupMenuItem(value: 'day', child: Text('يوم معين')),
              PopupMenuItem(value: 'range', child: Text('من يوم لحد يوم')),
            ],
          ),
        ]),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (_, __, ___) => FutureBuilder(
            future: sales,
            builder: (_, snap) {
              if (snap.hasError) {
                return Center(
                    child: TextButton(
                        onPressed: () => show(range.start, range.end),
                        child: const Text('مش قادر أجيب التقرير، حاول تاني')));
              }
              if (snap.connectionState != ConnectionState.done || snap.data == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView(padding: const EdgeInsets.all(16), children: [
                Text(label,
                    textAlign: TextAlign.center, style: cairo(15, FontWeight.w800, purple)),
                const SizedBox(height: 8),
                ...body(snap.data!),
              ]);
            },
          ),
        ),
      );
}

// ---------- تنبيه "متنساش" ----------

class ReminderDialog extends StatelessWidget {
  final VoidCallback onExpenses;
  const ReminderDialog({super.key, required this.onExpenses});

  Widget section(String title, IconData icon, Color color, VoidCallback onTap,
          List<(String, String)> lines) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: color.withAlpha(90), width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Row(children: [
                  CircleAvatar(
                      radius: 18,
                      backgroundColor: color,
                      child: Icon(icon, color: Colors.white, size: 20)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(title, style: cairo(16, FontWeight.w800, color))),
                  Icon(Icons.chevron_right, color: color),
                ]),
                for (final (name, value) in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Expanded(child: Text(name, style: cairo(14, FontWeight.w700))),
                      Text(value, style: cairo(13, FontWeight.w600, muted)),
                    ]),
                  ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final oils = [
      for (final n in lowOil) (n, oilOf(n)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final bottles = <(String, num)>[
      for (final s in sizes) ('ازازة $s مل', (itemRow('bottle', '$s مل')?['qty'] ?? 0) as num),
    ].where((b) => b.$2 < lowBottles).toList();
    final now = DateTime.now();
    final today = dayKey(now);
    num spent(String from) => -sum(moves(from, today).where(isExpense));
    final num safe = sum((store.value?['ledger'] ?? []) as List);

    // بنقفل التنبيه وبعدين نفتح الصفحة
    void go(Widget page) {
      final nav = Navigator.of(context);
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => page));
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      clipBehavior: Clip.antiAlias,
      backgroundColor: pageBg,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [purpleDark, purple, purpleLight])),
          child: Column(children: [
            CircleAvatar(
                radius: 30,
                backgroundColor: Colors.white.withAlpha(60),
                child: const Icon(Icons.notifications_active, color: Colors.white, size: 30)),
            const SizedBox(height: 6),
            Text('متنساش!', style: cairo(26, FontWeight.w900, Colors.white)),
            Text('دي الحاجات اللي مستنياك',
                style: cairo(14, FontWeight.w600, Colors.white70)),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            child: Column(children: [
              if (oils.isNotEmpty)
                section('زيوت قربت تخلص (${oils.length})', Icons.water_drop, purple,
                    () => go(const OilsPage()),
                    [for (final (n, g) in oils) (n, '${trim(g)} جم')]),
              if (bottles.isNotEmpty)
                section('أزايز قربت تخلص (${bottles.length})', Icons.liquor,
                    const Color(0xFF5B5BD6), () => go(const ItemsPage('bottle')),
                    [for (final (n, q) in bottles) (n, 'باقي ${trim(q)}')]),
              section('المصاريف', Icons.account_balance_wallet, plus, () {
                Navigator.pop(context);
                onExpenses();
              }, [
                ('اتصرف النهارده', money(spent(today))),
                ('اتصرف الشهر ده', money(spent(dayKey(DateTime(now.year, now.month))))),
                ('الباقي في الخزنة', money(safe)),
              ]),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () => Navigator.pop(context),
            child: Text('افتكرت ✓', style: cairo(18, FontWeight.w800, Colors.white)),
          ),
        ),
      ]),
    );
  }
}
