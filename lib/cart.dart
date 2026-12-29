import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'inventory.dart';
import 'main.dart';
import 'offline.dart';

// بيقبل الأرقام العربي كمان
num? parseNum(String text) {
  var t = text.trim().replaceAll('٫', '.').replaceAll(',', '.');
  for (var i = 0; i < 10; i++) {
    t = t.replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  return num.tryParse(t);
}

num round2(num v) => num.parse(v.toStringAsFixed(2));
String exact(num v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

// ---------- السلة ----------

class CartLine {
  final String base;
  final int size;
  int qty;
  final num price; // سعر العبوة الواحدة
  final num oil; // الزيت في العبوة الواحدة
  CartLine(this.base, this.size, this.qty, this.price, this.oil);

  num get total => price * qty;
  Map<String, dynamic> toJson() =>
      {'base': base, 'size': size, 'qty': qty, 'price': price, 'oil': oil};
  static CartLine fromJson(Map j) =>
      CartLine(j['base'], j['size'], j['qty'], j['price'], j['oil']);
}

final cart = ValueNotifier<List<CartLine>>([]);

Future<File> _cartFile() async =>
    File('${(await getApplicationDocumentsDirectory()).path}/cart.json');

// السلة بتفضل محفوظة حتى لو البرنامج اتقفل
Future<void> loadCart() async {
  try {
    final list = jsonDecode(await (await _cartFile()).readAsString()) as List;
    cart.value = [for (final j in list) CartLine.fromJson(j as Map)];
  } catch (_) {}
}

Future<void> setCart(List<CartLine> lines) async {
  cart.value = [...lines];
  try {
    await (await _cartFile()).writeAsString(jsonEncode(cart.value));
  } catch (_) {}
}

Future<void> addToCart(List<CartLine> lines) {
  final list = [...cart.value];
  for (final n in lines) {
    final same = list.where((l) =>
        l.base == n.base && l.size == n.size && l.price == n.price && l.oil == n.oil);
    if (same.isEmpty) {
      list.add(n);
    } else {
      same.first.qty += n.qty;
    }
  }
  return setCart(list);
}

// علامة السلة وعليها عدد العبوات
class CartButton extends StatelessWidget {
  const CartButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<CartLine>>(
        valueListenable: cart,
        builder: (context, lines, _) {
          final count = lines.fold<int>(0, (a, l) => a + l.qty);
          return IconButton(
            tooltip: 'السلة',
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const CartPage())),
            icon: Badge(
              isLabelVisible: count > 0,
              label: Text('$count'),
              child: const Icon(Icons.shopping_cart_outlined, size: 28, color: purple),
            ),
          );
        },
      );
}

// ---------- تقسيم الدفع ----------

// مبلغ لكل طريقة دفع. الدوسة على الطريقة بتحط فيها الباقي
class PaySplit {
  final fields = {for (final m in pays) m: TextEditingController()};
  String? auto; // طريقة واخدة الفاتورة كلها، وبتتغير مع الإجمالي

  num amount(String m) => round2(parseNum(fields[m]!.text) ?? 0);
  num get paid => round2(pays.fold<num>(0, (a, m) => a + amount(m)));

  bool fits(num total) =>
      pays.every((m) => amount(m) >= 0) && (paid - round2(total)).abs() < 0.005;

  // الطرق اللي فيها فلوس بس
  Map<String, num> get used => {
        for (final m in pays)
          if (amount(m) > 0) m: amount(m)
      };

  String get main => used.isEmpty
      ? pays.first
      : used.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  void sync(num total) {
    if (auto != null) fields[auto]!.text = exact(round2(total));
  }

  void pick(String m, num total) {
    final rest = round2(total - (paid - amount(m)));
    if (auto == null && rest > 0 && rest < round2(total)) {
      fields[m]!.text = exact(rest);
    } else {
      for (final c in fields.values) {
        c.clear();
      }
      auto = m;
      sync(total);
    }
  }

  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
  }
}

class PayFields extends StatelessWidget {
  final PaySplit split;
  final num total;
  final VoidCallback onChanged;
  const PayFields(this.split, this.total, this.onChanged, {super.key});

  @override
  Widget build(BuildContext context) {
    final rest = round2(total - split.paid);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final m in pays)
          Expanded(
            child: Column(children: [
              Row(children: [
                box(m, split.amount(m) > 0, () {
                  split.pick(m, total);
                  onChanged();
                }, pay: m),
              ]),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: TextField(
                  controller: split.fields[m],
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) {
                    split.auto = null;
                    onChanged();
                  },
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                      hintText: '0',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                ),
              ),
            ]),
          ),
      ]),
      const SizedBox(height: 8),
      Text(
          split.fits(total)
              ? 'المبلغ مظبوط'
              : rest >= 0
                  ? 'الباقي ${exact(rest)} ج.م'
                  : 'زيادة ${exact(-rest)} ج.م',
          textAlign: TextAlign.center,
          style: cairo(14, FontWeight.w800,
              split.fits(total) ? const Color(0xFF1B8A4B) : const Color(0xFFC62828))),
    ]);
  }
}

// ---------- صفحة السلة ----------

class CartPage extends StatefulWidget {
  const CartPage({super.key});
  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final split = PaySplit();
  bool busy = false;
  String? salesPerson; // البايع اللي عمل البيعة (إجباري قبل الدفع)

  num get total => round2(cart.value.fold<num>(0, (a, l) => a + l.total));

  @override
  void dispose() {
    split.dispose();
    super.dispose();
  }

  void change(List<CartLine> lines) {
    setCart(lines);
    setState(() => split.sync(total));
  }

  Future<void> checkout() async {
    final who = salesPerson;
    if (who == null) {
      toast(context, 'اختار البايع الأول');
      return;
    }
    final lines = [...cart.value];
    final due = total;
    setState(() => busy = true);
    final ok = await send(context, () async {
      final items = <Map<String, dynamic>>[];
      for (final l in lines) {
        // صنف من المتجر (تونة/جيفت): حجمه 0، ومنتجه باسمه
        if (l.size == 0) {
          var pid = (await supa.from('products').select('id').eq('name', l.base).maybeSingle())?['id'];
          pid ??= (await supa
              .from('products')
              .insert({'name': l.base, 'price': l.price, 'stock': 0})
              .select('id')
              .single())['id'];
          items.add({'id': pid, 'qty': l.qty, 'price': l.price, 'g': 0});
          continue;
        }
        final name = '${l.base} ${l.size} مل';
        var id = productOf(l.base, l.size)?['id'];
        // أول مرة يتباع الحجم ده: نسجله. السعر المتسجل قبل كده ما بيتغيرش
        id ??= (await supa.from('products').select('id').eq('name', name).maybeSingle())?['id'];
        id ??= (await supa
            .from('products')
            .insert({'name': name, 'base': l.base, 'size': l.size, 'price': l.price})
            .select('id')
            .single())['id'];
        items.add({'id': id, 'qty': l.qty, 'price': l.price, 'g': l.oil});
      }
      final params = {
        'p_items': items,
        'p_pay': split.main,
        if (due > 0) 'p_pays': split.used,
        'p_sales_person': who,
      };
      try {
        await supa.rpc('sell', params: params);
      } catch (e) {
        if (!isOfflineError(e)) rethrow;
        // النت قاطع: البيع بيتحفظ على الجهاز، وهيتزامن لما النت يرجع
        await enqueue('sell', params);
        if (mounted) toast(context, 'اتحفظ على الجهاز، هيتزامن لما النت يرجع');
      }
    });
    if (ok) await setCart([]);
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) {
      if (!kIsWeb) {
        HapticFeedback.mediumImpact();
        SystemSound.play(SystemSoundType.click);
      }
      toast(context, 'تم البيع');
      Navigator.pop(context);
    }
  }

  Widget step(IconData icon, VoidCallback? onTap) => IconButton.filledTonal(
      visualDensity: VisualDensity.compact,
      onPressed: busy ? null : onTap,
      icon: Icon(icon, size: 20, color: purple));

  Widget item(int i, CartLine l) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: hairline),
            borderRadius: BorderRadius.circular(18)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 72,
              height: 90,
              child: l.size == 0
                  ? Icon(Icons.inventory_2_outlined, size: 40, color: purple)
                  : perfumePhoto(l.base)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.base, style: cairo(16, FontWeight.w800)),
              if (l.size != 0)
                Text('المقاس ${l.size} مل · الزيت ${exact(l.oil)} ML',
                    style: cairo(12, FontWeight.w600, muted)),
              Text('${l.size == 0 ? 'سعر الوحدة' : 'سعر العبوة'} ${exact(l.price)} ج.م',
                  style: cairo(12, FontWeight.w600, muted)),
              Row(children: [
                step(
                    Icons.remove,
                    l.qty <= 1
                        ? null
                        : () {
                            l.qty--;
                            change(cart.value);
                          }),
                SizedBox(
                    width: 34,
                    child: Text('${l.qty}',
                        textAlign: TextAlign.center,
                        style: cairo(18, FontWeight.w900, purple))),
                step(Icons.add, () {
                  l.qty++;
                  change(cart.value);
                }),
                IconButton(
                    tooltip: 'شيل من السلة',
                    onPressed: busy ? null : () => change([...cart.value]..removeAt(i)),
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828))),
              ]),
              Text('${exact(l.total)} ج.م', style: cairo(17, FontWeight.w900, purple)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        // عشان الصور تظهر أول ما البيانات تحمل
        valueListenable: store,
        builder: (context, _, __) {
          final lines = cart.value;
          return Scaffold(
            appBar: pageBar(context, 'السلة'),
            body: lines.isEmpty
                ? Center(child: Text('السلة فاضية', style: cairo(17, FontWeight.w700, muted)))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (var i = 0; i < lines.length; i++) item(i, lines[i]),
                    Row(children: [
                      Expanded(child: Text('إجمالي الفاتورة', style: cairo(17, FontWeight.w800))),
                      Text('${exact(total)} ج.م', style: cairo(22, FontWeight.w900, purple)),
                    ]),
                    const SizedBox(height: 14),
                    Text('البايع', style: cairo(16, FontWeight.w800)),
                    const SizedBox(height: 8),
                    Row(children: [
                      for (final p in peopleList()) ...[
                        Expanded(
                          child: ChoiceChip(
                            label: SizedBox(
                                width: double.infinity,
                                child: Text('${p['label']}', textAlign: TextAlign.center, style: cairo(14, FontWeight.w700))),
                            selected: salesPerson == p['key'],
                            onSelected: (_) => setState(() => salesPerson = p['key'] as String),
                          ),
                        ),
                        if (p['key'] != peopleList().last['key']) const SizedBox(width: 8),
                      ],
                    ]),
                    const SizedBox(height: 14),
                    Text('طريقة الدفع', style: cairo(16, FontWeight.w800)),
                    PayFields(split, total, () => setState(() {})),
                  ]),
            bottomNavigationBar: lines.isEmpty
                ? null
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                        onPressed: busy || salesPerson == null || !split.fits(total) ? null : checkout,
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(
                            busy ? 'استنى...' : 'إتمام العملية · ${exact(total)} ج.م',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
          );
        },
      );
}

// ---------- عرض طريقة الدفع في الفواتير ----------

// "كاش"، أو "كاش 500 + فيزا 500" لو الفاتورة متقسمة
String payLabel(List<Map<String, dynamic>> lines) {
  final sums = paySums(lines);
  if (sums.length <= 1) return '${lines.first['pay']}';
  return [for (final e in sums.entries) '${e.key} ${exact(e.value)}'].join(' + ');
}

Map<String, num> paySums(List<Map<String, dynamic>> lines) {
  final sums = <String, num>{};
  for (final r in lines) {
    final split = r['split'] as Map? ?? {r['pay']: r['amount']};
    for (final e in split.entries) {
      sums['${e.key}'] = round2((sums['${e.key}'] ?? 0) + (e.value as num));
    }
  }
  return sums;
}
