// قسم Sales: لكل بايع تابة فيها الصافي، وتحته السلف والمصاريف والمبيعات
// الصافي = المبيعات − المصاريف − السلف
import 'package:flutter/material.dart';

import 'inventory.dart';
import 'main.dart';

const advanceName = 'سلفة';

bool isAdvance(Map e) => e['name'] == advanceName;

// حركات الخزنة اللي على اسم البايع (من السيرفر كله، مش بس الفترة الظاهرة)
List<Map> ledgerOf(String who) => [
      for (final e in moves('0000-01-01', '9999-12-31'))
        if (e['by'] == who) e
    ];

// كل البيعات اللي البايع اختاره قبل الدفع (حتى اللي اتقفلت)
Future<List<Map<String, dynamic>>> salesOf(String who) async {
  final all = <Map<String, dynamic>>[];
  while (true) {
    final page = await supa
        .from('sales')
        .select('id, name, qty, amount, pay, created_at, bill')
        .eq('sales_person', who)
        .order('id', ascending: false)
        .range(all.length, all.length + 999);
    all.addAll(page);
    if (page.length < 1000) return all;
  }
}

num totalOf(Iterable<Map> rows) => sum(rows);

String timeOf(Object? iso) {
  final t = DateTime.parse('$iso').toLocal();
  return '${dayKey(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

Future<void> newEntry(BuildContext context, String who, {String? name}) async {
  await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => ExpenseSheet(presetName: name, presetWho: who),
  );
}

class SalesPeoplePage extends StatelessWidget {
  const SalesPeoplePage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: peopleList().length,
        child: Scaffold(
          appBar: pageBar(context, 'Sales'),
          body: Column(children: [
            TabBar(tabs: [for (final p in peopleList()) Tab(text: '${p['label']}')]),
            Expanded(
              child: TabBarView(children: [for (final p in peopleList()) PersonSales('${p['key']}', '${p['label']}')]),
            ),
          ]),
        ),
      );
}

class PersonSales extends StatelessWidget {
  final String who; // المفتاح اللي في الداتا
  final String label; // الاسم اللي بيظهر
  const PersonSales(this.who, this.label, {super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, _, __) => FutureBuilder<List<Map<String, dynamic>>>(
          future: salesOf(who),
          builder: (context, snap) {
            final ledger = ledgerOf(who);
            final advances = ledger.where(isAdvance).toList();
            final expenses = ledger.where((e) => !isAdvance(e)).toList();
            final num sales = snap.hasData
                ? snap.data!.fold<num>(0, (a, r) => a + (r['amount'] as num))
                : 0;
            final num spent = -totalOf(expenses);
            final num advance = -totalOf(advances);
            final num net = sales - spent - advance;
            return ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  Text('الصافي', style: cairo(14, FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(signed(net),
                      style: cairo(24, FontWeight.w900, net < 0 ? minus : plus)),
                  const SizedBox(height: 6),
                  Text('مبيعات − مصاريف − سلف', style: cairo(12, FontWeight.w600, Colors.black54)),
                  if (snap.hasError)
                    Text('الأرقام مش محملة، جرب تاني', style: cairo(12, FontWeight.w600, minus)),
                ]),
              ),
              const SizedBox(height: 14),
              _tile(context, Icons.payments_outlined, advanceName, advances.length, advance,
                  () => AdvancesPage(who)),
              _tile(context, Icons.receipt_outlined, 'مصاريف', expenses.length, spent,
                  () => ExpensesOfPage(who)),
              _tile(context, Icons.point_of_sale_outlined, 'مبيعات',
                  snap.data?.length ?? 0, sales, () => SalesOfPage(who)),
            ]);
          },
        ),
      );

  Widget _tile(BuildContext context, IconData icon, String title, int count, num value,
          Widget Function() page) =>
      Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title, style: cairo(16, FontWeight.w800)),
          subtitle: Text('$count حركة'),
          trailing: Text(money(value), style: cairo(16, FontWeight.w900)),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
        ),
      );
}

// سلف البايع: كل سلفة اتسجلت كمصروف باسم "سلفة"
class AdvancesPage extends StatelessWidget {
  final String who;
  const AdvancesPage(this.who, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, '$advanceName · $who'),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (context, _, __) {
            final rows = ledgerOf(who).where(isAdvance).toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              FilledButton.icon(
                onPressed: () => newEntry(context, who, name: advanceName),
                icon: const Icon(Icons.add),
                label: const Text('سلفة جديدة'),
              ),
              const SizedBox(height: 14),
              if (rows.isEmpty) Text('مفيش سلف على $who', style: cairo(14)),
              for (final e in rows) moveTile(e),
            ]);
          },
        ),
      );
}

// مصاريف البايع (من غير السلف)
class ExpensesOfPage extends StatelessWidget {
  final String who;
  const ExpensesOfPage(this.who, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'مصاريف · $who'),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (context, _, __) {
            final rows = ledgerOf(who).where((e) => !isAdvance(e)).toList();
            return ListView(padding: const EdgeInsets.all(16), children: [
              FilledButton.icon(
                onPressed: () => newEntry(context, who),
                icon: const Icon(Icons.add),
                label: const Text('مصروف جديد'),
              ),
              const SizedBox(height: 14),
              if (rows.isEmpty) Text('مفيش مصاريف على $who', style: cairo(14)),
              for (final e in rows) moveTile(e),
            ]);
          },
        ),
      );
}

// مبيعات البايع: كل بيعة اتسجلت باسمه من شاشة البيع
class SalesOfPage extends StatelessWidget {
  final String who;
  const SalesOfPage(this.who, {super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'مبيعات · $who'),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (context, _, __) => FutureBuilder<List<Map<String, dynamic>>>(
            future: salesOf(who),
            builder: (context, snap) {
              if (snap.hasError) return const Center(child: Text('حصلت مشكلة في تحميل المبيعات'));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final rows = snap.data!;
              if (rows.isEmpty) {
                return Center(child: Text('مفيش مبيعات على $who', style: cairo(14)));
              }
              return ListView(padding: const EdgeInsets.all(16), children: [
                for (final r in rows)
                  Card(
                    child: ListTile(
                      leading: Icon(
                          (r['amount'] as num) < 0 ? Icons.remove_circle : Icons.add_circle,
                          color: (r['amount'] as num) < 0 ? minus : plus),
                      title: Text('${r['name']}'),
                      subtitle: Text('${timeOf(r['created_at'])} · ${r['pay'] ?? ''}'),
                      trailing: Text(signed(r['amount'] as num),
                          style: cairo(16, FontWeight.w900)),
                    ),
                  ),
              ]);
            },
          ),
        ),
      );
}
