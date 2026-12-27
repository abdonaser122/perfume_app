// إغلاق اليوم: المتوقع في كل طريقة دفع من الحركات، ومقارنته بالفلوس الفعلية
import 'package:flutter/material.dart';

import 'cart.dart';
import 'inventory.dart';
import 'main.dart';

class CashClosePage extends StatefulWidget {
  const CashClosePage({super.key});
  @override
  State<CashClosePage> createState() => _CashClosePageState();
}

class _CashClosePageState extends State<CashClosePage> {
  final today = dayKey(DateTime.now());
  final counted = {for (final m in pays) m: TextEditingController()};
  late Future<Map<String, num>> expected = expectedToday();
  late Future<List<Map<String, dynamic>>> history = closes();
  bool busy = false;

  @override
  void dispose() {
    for (final c in counted.values) {
      c.dispose();
    }
    super.dispose();
  }

  // كل الحركات اللي اتسجلت النهارده في الخزنة، مجمّعة حسب طريقة الدفع
  Future<Map<String, num>> expectedToday() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final end = start.add(const Duration(days: 1));
    final rows = await supa
        .from('ledger')
        .select('amount, pay')
        .gte('created_at', start.toUtc().toIso8601String())
        .lt('created_at', end.toUtc().toIso8601String());
    final sums = {for (final m in pays) m: 0.0};
    for (final r in rows) {
      final m = r['pay'] as String?;
      if (m != null && sums.containsKey(m)) {
        sums[m] = sums[m]! + (r['amount'] as num).toDouble();
      }
    }
    return sums.map((k, v) => MapEntry(k, round2(v)));
  }

  Future<List<Map<String, dynamic>>> closes() async => [
        for (final r in await supa
            .from('cash_closes')
            .select()
            .order('id', ascending: false)
            .limit(10))
          Map<String, dynamic>.from(r as Map)
      ];

  void refresh() => setState(() {
        expected = expectedToday();
        history = closes();
      });

  Future<void> save(Map<String, num> exp) async {
    final cnt = {for (final m in pays) m: round2(parseNum(counted[m]!.text) ?? 0)};
    final diff = round2(cnt.values.fold<num>(0, (a, v) => a + v) -
        exp.values.fold<num>(0, (a, v) => a + v));
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تقفل اليوم؟', style: cairo(18, FontWeight.w800)),
        content: Text('الفلوس كلها هتتطلع من الدرج ويبقى صفر', style: cairo(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('اقفل')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    setState(() => busy = true);
    // الجرد بيتحفظ، وبعدين رصيد كل طريقة دفع بيتطلع من الخزنة كتسليم
    final ok = await send(
        context,
        () => supa.rpc('close_day', params: {
              'p_day': today,
              'p_expected': exp,
              'p_counted': cnt,
              'p_diff': diff,
            }));
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      for (final c in counted.values) {
        c.clear();
      }
      toast(context, 'اتحفظ إغلاق اليوم');
      refresh();
    }
  }

  Widget box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFECE6F3)),
        ),
        child: child,
      );

  Widget methodCard(String m, num expected) => box(Column(children: [
        Row(children: [
          payIcon(m, purple),
          const SizedBox(width: 10),
          Expanded(child: Text(m, style: cairo(15, FontWeight.w800))),
          Text('متوقع ${money(expected)}',
              style: cairo(13, FontWeight.w700, Colors.black54)),
        ]),
        const SizedBox(height: 10),
        TextField(
          controller: counted[m],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'الفعلي في $m',
            filled: true,
            fillColor: const Color(0xFFF6F3FA),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
      ]));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'إغلاق اليوم', onRefresh: refresh),
        body: FutureBuilder<Map<String, num>>(
          future: expected,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('مش قادر أحسب الخزنة', style: cairo(15)));
            }
            final exp = snap.data;
            if (exp == null) return const Center(child: CircularProgressIndicator());
            final expTotal = exp.values.fold<num>(0, (a, v) => a + v);

            return ListView(padding: const EdgeInsets.all(16), children: [
              Text('النهارده $today', style: cairo(14, FontWeight.w700)),
              const SizedBox(height: 12),
              for (final m in pays) methodCard(m, exp[m]!),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: busy ? null : () => save(exp),
                child: Text(busy ? 'استنى...' : 'حفظ الإغلاق (متوقع ${money(expTotal)})',
                    style: cairo(16, FontWeight.w800)),
              ),
              const SizedBox(height: 24),
              Text('آخر الإغلاقات', style: cairo(18, FontWeight.w800)),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: history,
                builder: (context, hs) {
                  final list = hs.data;
                  if (list == null) return const Center(child: CircularProgressIndicator());
                  if (list.isEmpty) return Text('لسه مفيش إغلاقات', style: cairo(14));
                  return Column(children: [
                    for (final c in list)
                      Card(
                        elevation: 0,
                        child: ListTile(
                          title: Text('${c['day']} · ${c['by'] ?? ''}',
                              style: cairo(14, FontWeight.w700)),
                          subtitle: Text(
                              'الفرق ${trim(c['diff'] as num)} ج.م',
                              style: cairo(12, FontWeight.w600,
                                  (c['diff'] as num) == 0 ? const Color(0xFF1B8A4B) : minus)),
                        ),
                      ),
                  ]);
                },
              ),
            ]);
          },
        ),
      );
}
