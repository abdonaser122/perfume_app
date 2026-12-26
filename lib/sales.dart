// صفحة المبيعات: الفواتير، وتفاصيل كل فاتورة، وتعديلها أو حذفها
import 'package:flutter/material.dart';

import 'cart.dart';
import 'inventory.dart';
import 'main.dart';

// كل صفوف المبيعات في الفترة، الأحدث الأول
Future<List<Map<String, dynamic>>> salesRows(DateTimeRange r) async {
  final all = <Map<String, dynamic>>[];
  while (true) {
    final page = await supa
        .from('sales')
        .select('id, bill, product_id, name, qty, amount, grams, pay, split, seller, created_at')
        .gte('created_at', r.start.toUtc().toIso8601String())
        .lte('created_at', r.end.toUtc().toIso8601String())
        .order('id', ascending: false)
        .range(all.length, all.length + 999);
    all.addAll(page);
    if (page.length < 1000) return all;
  }
}

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  int period = 0;
  int days = 7;
  DateTimeRange? custom;

  DateTimeRange get span => spanFor(period, days, custom);

  String get label => custom != null
      ? '${dayKey(custom!.start)}  ←  ${dayKey(custom!.end)}'
      : period == 3
          ? 'آخر $days يوم'
          : periodNames[period];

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

  Widget filterBar() => Row(children: [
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
                    onTap: () => i == 3
                        ? pickDays()
                        : setState(() {
                            period = i;
                            custom = null;
                          }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                          color: period == i && custom == null ? purple : Colors.transparent,
                          borderRadius: BorderRadius.circular(16)),
                      child: Text(
                          i == 3 && period == 3 && custom == null ? '$days يوم' : periodNames[i],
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'المبيعات'),
        body: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: filterBar()),
          Expanded(
            child: FutureBuilder(
              key: ValueKey('$label-${span.start}'),
              future: salesRows(span),
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('مش قادر أجيب الفواتير'));
                }
                final rows = snap.data;
                if (rows == null) return const Center(child: CircularProgressIndicator());
                // نجمّع الصفوف في فواتير
                final bills = <int, List<Map<String, dynamic>>>{};
                for (final r in rows) {
                  final b = (r['bill'] ?? r['id']) as int;
                  bills.putIfAbsent(b, () => []).add(r);
                }
                if (bills.isEmpty) {
                  return emptyNote(
                    icon: Icons.point_of_sale_outlined,
                    text: 'مفيش مبيعات في الفترة دي',
                    hint: 'ابدأ بيع من المتجر، وكل فاتورة هتظهر هنا.',
                    button: 'روح للمتجر',
                    onTap: () => Navigator.popUntil(context, (r) => r.isFirst),
                  );
                }
                final total = rows.fold<num>(0, (a, r) => a + (r['amount'] as num));
                return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                  Stat(purple, 'إجمالي المبيعات - $label', money(total)),
                  for (final e in bills.entries) billCard(e.key, e.value),
                ]);
              },
            ),
          ),
        ]),
      );

  Widget billCard(int bill, List<Map<String, dynamic>> lines) {
    final total = lines.fold<num>(0, (a, r) => a + (r['amount'] as num));
    final count = lines.where((r) => r['product_id'] != null).length;
    final pay = lines.first['pay'] as String;
    final payIco = payIcons[pay]!;
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: hairline)),
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: payIco.$2.withAlpha(28),
          child: payIcon(pay, payIco.$2),
        ),
        title: Text('#$bill',
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            style: cairo(17, FontWeight.w900)),
        subtitle: Text('${when(lines.first['created_at'])}\n$count صنف · ${payLabel(lines)}', style: cairo(12)),
        trailing: Text(money(total), style: cairo(16, FontWeight.w900, purple)),
        onTap: () async {
          await Navigator.push(
              context, MaterialPageRoute(builder: (_) => BillPage(bill, lines)));
          if (mounted) setState(() {});
        },
      ),
    );
  }
}

// الباسورد اللي بيفتح نسبة الزيت في الفاتورة
const billPassword = 'سارود';

// تفاصيل الفاتورة: البائع، ونسبة الزيت المقفولة، والأصناف، وتحتها تعديل وحذف
class BillPage extends StatefulWidget {
  final int bill;
  final List<Map<String, dynamic>> lines;
  const BillPage(this.bill, this.lines, {super.key});
  @override
  State<BillPage> createState() => _BillPageState();
}

class _BillPageState extends State<BillPage> {
  bool unlocked = false;

  Future<void> unlock() async {
    final typed = await showDialog<String>(
      context: context,
      builder: (d) {
        final c = TextEditingController();
        return AlertDialog(
          title: Text('اكتب الباسورد', style: cairo(17, FontWeight.w800)),
          content: TextField(
            controller: c,
            obscureText: true,
            autofocus: true,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('فتح')),
          ],
        );
      },
    );
    if (typed == null || !mounted) return;
    if (typed == billPassword) {
      setState(() => unlocked = true);
    } else {
      toast(context, 'الباسورد غلط');
    }
  }

  Future<void> remove(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('حذف الفاتورة كلها؟ الأصناف هترجع للمخزن.', style: cairo(15)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه')),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final ok = await send(context, () => supa.rpc('cancel_bill', params: {'p_bill': widget.bill}));
    if (ok && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.lines;
    final total = lines.fold<num>(0, (a, r) => a + (r['amount'] as num));
    final seller = '${lines.first['seller'] ?? '-'}'.split('@').first;
    final items = lines.where((r) => r['product_id'] != null).toList();
    return Scaffold(
      appBar: pageBar(context, 'فاتورة #${widget.bill}'),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: purple.withAlpha(18), borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            Text('#${widget.bill}', textDirection: TextDirection.ltr, style: cairo(18, FontWeight.w900)),
            const SizedBox(height: 2),
            Text(when(lines.first['created_at']), style: cairo(13, FontWeight.w600)),
            const SizedBox(height: 4),
            Text(money(total), style: cairo(30, FontWeight.w900, purple)),
            Text('${payLabel(lines)}  ·  البائع: $seller',
                textAlign: TextAlign.center, style: cairo(14, FontWeight.w700)),
          ]),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: hairline)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            child: Column(children: [
              Row(children: [
                Expanded(child: Text('نسبة الزيت', style: cairo(15, FontWeight.w800))),
                IconButton(
                  tooltip: unlocked ? 'قفل' : 'فتح',
                  icon: Icon(unlocked ? Icons.lock_open : Icons.lock_outline, color: purple),
                  onPressed: unlocked
                      ? () => setState(() => unlocked = false)
                      : unlock,
                ),
              ]),
              if (!unlocked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('مقفولة، اضغط القفل واكتب الباسورد',
                      style: cairo(12, FontWeight.w600, Colors.black45)),
                )
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('مفيش أصناف عطور في الفاتورة', style: cairo(12)),
                )
              else
                for (final r in items)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${r['name']}', style: cairo(14, FontWeight.w700)),
                    trailing: Text('${trim((r['grams'] ?? 0) as num)} جم',
                        style: cairo(14, FontWeight.w800, purple)),
                  ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        for (final r in lines)
          Card(
            elevation: 0,
            color: Colors.white,
            child: ListTile(
              title: Text('${r['name']}', style: cairo(15, FontWeight.w700)),
              subtitle: Text(r['product_id'] == null ? 'خصم' : 'الكمية: ${trim(r['qty'] as num)}',
                  style: cairo(12)),
              trailing: Text(money(r['amount'] as num), style: cairo(15, FontWeight.w800)),
            ),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: () async {
                  final saved = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    backgroundColor: Colors.white,
                    builder: (_) => EditBillSheet(widget.bill, lines),
                  );
                  if (saved == true && context.mounted) Navigator.pop(context);
                },
                icon: const Icon(Icons.edit_outlined),
                label: Text('تعديل', style: cairo(16, FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: minus, minimumSize: const Size.fromHeight(54)),
                onPressed: () => remove(context),
                icon: const Icon(Icons.delete_outline),
                label: Text('حذف', style: cairo(16, FontWeight.w800)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// تعديل الفاتورة: الكمية والسعر لكل صنف، وطريقة الدفع
class EditBillSheet extends StatefulWidget {
  final int bill;
  final List<Map<String, dynamic>> lines;
  const EditBillSheet(this.bill, this.lines, {super.key});
  @override
  State<EditBillSheet> createState() => _EditBillSheetState();
}

class _EditBillSheetState extends State<EditBillSheet> {
  late final products = widget.lines.where((r) => r['product_id'] != null).toList();
  late final qty = [
    for (final r in products) TextEditingController(text: trim(r['qty'] as num))
  ];
  late final price = [
    for (final r in products)
      TextEditingController(text: trim((r['amount'] as num) / (r['qty'] as num)))
  ];
  late final split = () {
    final s = PaySplit();
    final sums = paySums(widget.lines);
    for (final e in sums.entries) {
      s.fields[e.key]!.text = exact(e.value);
    }
    // طريقة واحدة: المبلغ بيتغير مع تعديل الفاتورة
    if (sums.length == 1) s.auto = sums.keys.first;
    return s;
  }();

  num get total => round2([
        for (var i = 0; i < products.length; i++)
          (parseNum(qty[i].text) ?? 0) * (parseNum(price[i].text) ?? 0)
      ].fold<num>(0, (a, v) => a + v));

  void changed() => setState(() => split.sync(total));
  bool busy = false;
  String error = '';

  InputDecoration field(String label) => InputDecoration(
        labelText: label,
        labelStyle: cairo(13, FontWeight.w600, Colors.black54),
        filled: true,
        fillColor: pageBg,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      );

  Future<void> save() async {
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < products.length; i++) {
      final q = int.tryParse(qty[i].text.trim());
      final p = num.tryParse(price[i].text.trim());
      if (q == null || q <= 0) return setState(() => error = 'الكمية غير صحيحة');
      if (p == null || p < 0) return setState(() => error = 'السعر غير صحيح');
      // نسبة الزيت للعبوة الواحدة زي ما اتباعت
      final num grams = (products[i]['grams'] ?? 0) as num;
      items.add({
        'id': products[i]['product_id'],
        'qty': q,
        'price': p,
        if (grams > 0) 'g': grams / (products[i]['qty'] as num),
      });
    }
    if (items.isEmpty) return setState(() => error = 'مفيش أصناف تتحفظ');
    final due = total;
    if (!split.fits(due)) {
      return setState(() => error = 'مجموع الدفع لازم يساوي ${exact(due)} ج.م');
    }
    setState(() {
      busy = true;
      error = '';
    });
    final ok = await send(
        context,
        () => supa.rpc('edit_bill', params: {
              'p_bill': widget.bill,
              'p_pay': split.main,
              'p_items': items,
              if (due > 0) 'p_pays': split.used,
            }));
    if (ok && mounted) {
      Navigator.pop(context, true);
      return;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('تعديل الفاتورة', textAlign: TextAlign.center, style: cairo(19, FontWeight.w800)),
              const SizedBox(height: 12),
              for (var i = 0; i < products.length; i++) ...[
                Text('${products[i]['name']}', style: cairo(15, FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: qty[i],
                        onChanged: (_) => changed(),
                        keyboardType: TextInputType.number,
                        decoration: field('الكمية')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                        controller: price[i],
                        onChanged: (_) => changed(),
                        keyboardType: TextInputType.number,
                        decoration: field('السعر')),
                  ),
                ]),
                const SizedBox(height: 12),
              ],
              Text('طريقة الدفع', style: cairo(14, FontWeight.w700)),
              const SizedBox(height: 8),
              PayFields(split, total, () => setState(() {})),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error,
                      textAlign: TextAlign.center, style: cairo(13, FontWeight.w700, minus)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: busy ? null : save,
                child: Text(busy ? 'استنى...' : 'حفظ التعديل', style: cairo(17, FontWeight.w800)),
              ),
            ]),
          ),
        ),
      );
}
