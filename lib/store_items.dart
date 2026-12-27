// أقسام المتجر: تونة وجيفت. كل صنف ليه أحجام، ولكل حجم سعر ومخزون (زي الزيوت)
import 'package:flutter/material.dart';

import 'cart.dart';
import 'inventory.dart';
import 'main.dart';

// الأقسام بمعرّفات ثابتة، والأسماء اللي بيشوفها المستخدم بتتغير من الإعدادات
const storeTables = {'tuna': 'tuna_items', 'gift': 'gift_items'};

// أحجام كل قسم
const tunaSizes = [6, 10, 12];
const giftSizes = [30, 50, 100];

List<int> sizesOf(String table) => table == 'tuna_items' ? tunaSizes : giftSizes;

List<Map<String, dynamic>> storeRows(String table) => [
      for (final r in (store.value?[table] ?? []) as List) Map<String, dynamic>.from(r as Map)
    ];

// منتج الحجم في جدول المنتجات (فيه سعره ومخزونه) = نفس طريقة الزيوت
Map? sizeProduct(String base, int size) => productOf(base, size);

num sizeStock(String base, int size) => (sizeProduct(base, size)?['stock'] ?? 0) as num;

// أقل سعر بين الأحجام المسجلة للصنف
num? minPrice(String base, String table) {
  final prices = [
    for (final s in sizesOf(table))
      if (sizeProduct(base, s) != null) sizeProduct(base, s)!['price'] as num
  ];
  if (prices.isEmpty) return null;
  return prices.reduce((a, b) => a < b ? a : b);
}

// فتح شيت الإضافة، أو التعديل لو فيه صف
Future<void> addStoreItem(BuildContext context, String table, Map<String, dynamic>? row) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => ItemSheet(table: table, row: row),
    );

class ItemSheet extends StatefulWidget {
  final String table;
  final Map<String, dynamic>? row;
  const ItemSheet({super.key, required this.table, this.row});
  @override
  State<ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<ItemSheet> {
  late final String? original = widget.row?['name'] as String?;
  late final name = TextEditingController(text: original ?? '');
  late final Map<int, TextEditingController> prices = {
    for (final s in sizesOf(widget.table))
      s: TextEditingController(text: _init(s, 'price'))
  };
  late final Map<int, TextEditingController> qtys = {
    for (final s in sizesOf(widget.table))
      s: TextEditingController(text: _init(s, 'stock'))
  };
  bool busy = false;
  String error = '';

  String _init(int s, String key) {
    if (original == null) return '';
    final p = sizeProduct(original!, s);
    return p == null ? '' : trim(p[key] as num);
  }

  InputDecoration field(String label) => InputDecoration(
        labelText: label,
        labelStyle: cairo(13, FontWeight.w600, Colors.black54),
        filled: true,
        fillColor: const Color(0xFFF6F3FA),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      );

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return setState(() => error = 'اكتب الاسم');
    final data = <int, (num, num)>{};
    for (final s in prices.keys) {
      final p = num.tryParse(prices[s]!.text.trim());
      final q = num.tryParse(qtys[s]!.text.trim()) ?? 0;
      if (p == null || p < 0) return setState(() => error = 'اكتب سعر $s مل صح');
      data[s] = (p, q);
    }
    setState(() {
      busy = true;
      error = '';
    });
    final ok = await send(context, () async {
      // لو الاسم اتغير نمسح القديم الأول
      if (original != null && original != n) {
        await supa.from(widget.table).delete().eq('name', original!);
        await supa.from('products').delete().eq('base', original!);
      }
      await supa.from(widget.table).upsert({
        'name': n,
        'price': data.values.first.$1,
        'size': data.keys.first,
        'qty': 0,
      });
      for (final e in data.entries) {
        final row = {
          'name': '$n ${e.key} مل',
          'base': n,
          'size': e.key,
          'price': e.value.$1,
          'stock': e.value.$2,
        };
        final ex = await supa
            .from('products')
            .select('id')
            .eq('base', n)
            .eq('size', e.key)
            .maybeSingle();
        if (ex == null) {
          await supa.from('products').insert(row);
        } else {
          await supa.from('products').update(row).eq('id', ex['id']);
        }
      }
    });
    if (ok && mounted) {
      Navigator.pop(context);
    } else if (mounted) {
      setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    setState(() {
      busy = true;
      error = '';
    });
    final ok = await send(context, () async {
      await supa.from(widget.table).delete().eq('name', original!);
      await supa.from('products').delete().eq('base', original!);
    });
    if (ok && mounted) {
      Navigator.pop(context);
    } else if (mounted) {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(original == null ? 'إضافة صنف' : 'تعديل الصنف',
                  textAlign: TextAlign.center, style: cairo(19, FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(controller: name, decoration: field('الاسم')),
              const SizedBox(height: 14),
              for (final s in prices.keys) ...[
                Text('حجم $s مل', style: cairo(14, FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                      child: TextField(
                          controller: prices[s],
                          keyboardType: TextInputType.number,
                          decoration: field('السعر'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: TextField(
                          controller: qtys[s],
                          keyboardType: TextInputType.number,
                          decoration: field('المخزون'))),
                ]),
                const SizedBox(height: 12),
              ],
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(error,
                      textAlign: TextAlign.center, style: cairo(13, FontWeight.w700, minus)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: busy ? null : save,
                child: Text(busy ? 'استنى...' : 'حفظ', style: cairo(17, FontWeight.w800)),
              ),
              if (original != null) ...[
                const SizedBox(height: 10),
                TextButton(
                  onPressed: busy ? null : remove,
                  child: Text('حذف الصنف', style: cairo(15, FontWeight.w800, minus)),
                ),
              ],
            ]),
          ),
        ),
      );
}

// صفحة البيع للصنف: بتفتح لما تدوس على الكارت، وفيها كل حجم بعدده (زي الزيوت)
class ItemSalePage extends StatefulWidget {
  final String table;
  final String name;
  const ItemSalePage({super.key, required this.table, required this.name});
  @override
  State<ItemSalePage> createState() => _ItemSalePageState();
}

class _ItemSalePageState extends State<ItemSalePage> {
  late final Map<int, int> picks = {for (final s in sizesOf(widget.table)) s: 0};
  // أسعار الأحجام: بتتعدل من الصفحة نفسها
  late final Map<int, TextEditingController> priceC = {
    for (final s in sizesOf(widget.table))
      s: TextEditingController(
          text: sizeProduct(widget.name, s) == null
              ? ''
              : trim(sizeProduct(widget.name, s)!['price'] as num))
  };
  bool saving = false;

  // تعديل الصنف كله (الاسم والأحجام والمخزون) من نفس شيت الإضافة
  void editItem() {
    final row = storeRows(widget.table).firstWhere(
      (r) => r['name'] == widget.name,
      orElse: () => {'name': widget.name, 'price': 0, 'size': sizesOf(widget.table).first},
    );
    addStoreItem(context, widget.table, row).then((_) {
      if (mounted) setState(() {});
    });
  }

  // حفظ أسعار الأحجام: لو الحجم مش متسجل بيتسجل بسعره
  Future<void> savePrices() async {
    final n = widget.name;
    setState(() => saving = true);
    final ok = await send(context, () async {
      for (final s in sizesOf(widget.table)) {
        final p = num.tryParse(priceC[s]!.text.trim());
        if (p == null) continue;
        final ex = sizeProduct(n, s);
        if (ex == null) {
          await supa.from('products').insert({
            'name': '$n $s مل',
            'base': n,
            'size': s,
            'price': p,
            'stock': 0,
          });
        } else {
          await supa.from('products').update({'price': p}).eq('id', ex['id']);
        }
      }
    });
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) toast(context, 'اتحفظت الأسعار');
  }

  // اللي متضاف للسلة قبل كده من نفس الحجم
  int inCart(int s) => cart.value
      .where((l) => l.base == widget.name && l.size == s)
      .fold<int>(0, (a, l) => a + l.qty);

  void bump(int s, int d) {
    final next = picks[s]! + d;
    if (next < 0) return;
    final left = sizeStock(widget.name, s).toInt() - inCart(s);
    if (next > left) {
      toast(context, 'المتاح ${left < 0 ? 0 : left} بس');
      return;
    }
    setState(() => picks[s] = next);
  }

  Future<void> addAll() async {
    final lines = <CartLine>[];
    for (final e in picks.entries) {
      if (e.value == 0) continue;
      final p = sizeProduct(widget.name, e.key);
      if (p == null) continue;
      lines.add(CartLine(widget.name, e.key, e.value, p['price'] as num, 0));
    }
    if (lines.isEmpty) return;
    await addToCart(lines);
    if (!mounted) return;
    toast(context, 'اتضاف للسلة');
    Navigator.pop(context);
  }

  Widget sizeCard(int s) {
    final p = sizeProduct(widget.name, s);
    final stock = sizeStock(widget.name, s);
    final pick = picks[s]!;
    Widget step(IconData icon, VoidCallback onTap) => IconButton.filledTonal(
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(icon, size: 20, color: purple));
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: hairline),
          borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        step(Icons.add, () => bump(s, 1)),
        SizedBox(
            width: 44,
            child: Text('$pick',
                textAlign: TextAlign.center, style: cairo(18, FontWeight.w800))),
        step(Icons.remove, () => bump(s, -1)),
        const Spacer(),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$s مل', style: cairo(16, FontWeight.w800)),
          Text(p == null ? 'مش متسجل' : '${money(p['price'] as num)} · متاح ${trim(stock)}',
              style: cairo(12, FontWeight.w600, Colors.black54)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final any = picks.values.any((v) => v > 0);
    return Scaffold(
      appBar: pageBar(context, widget.name,
          actions: [
            IconButton(
                tooltip: 'تعديل الصنف',
                onPressed: editItem,
                icon: const Icon(Icons.edit_outlined)),
          ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('حجم العبوة والعدد', style: cairo(16, FontWeight.w800)),
        const SizedBox(height: 12),
        for (final s in picks.keys) sizeCard(s),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: hairline),
              borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('إضافة السعر', style: cairo(15, FontWeight.w800)),
            const SizedBox(height: 10),
            for (final s in priceC.keys) ...[
              TextField(
                controller: priceC[s],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'سعر $s مل',
                  filled: true,
                  fillColor: const Color(0xFFF6F3FA),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: saving ? null : savePrices,
              child: Text(saving ? 'استنى...' : 'حفظ الأسعار', style: cairo(15, FontWeight.w800)),
            ),
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: any ? addAll : null,
            icon: const Icon(Icons.add_shopping_cart),
            label: Text('اختار العدد', style: cairo(17, FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}

// المخزون بيتسجل في جدول المنتجات لكل حجم، والسلة بتاخده من هناك

// كارت الصنف في المتجر: الضغط بيفتح صفحة الأحجام، والقلم بيفتح التعديل
Widget storeCard(BuildContext context, String table, Map<String, dynamic> r) {
  final color = table == 'tuna_items' ? const Color(0xFF1B6E8A) : const Color(0xFFB7417A);
  final name = '${r['name']}';
  final stockAll = [for (final s in sizesOf(table)) sizeStock(name, s)];
  final total = stockAll.fold<num>(0, (a, b) => a + b);
  final price = minPrice(name, table) ?? (r['price'] as num);
  return Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18), side: const BorderSide(color: hairline)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ItemSalePage(table: table, name: name))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Stack(fit: StackFit.expand, children: [
            Container(
              color: color.withAlpha(18),
              child: Center(
                child: Icon(
                    table == 'tuna_items' ? Icons.set_meal_outlined : Icons.card_giftcard,
                    size: 64,
                    color: color),
              ),
            ),
            PositionedDirectional(
              top: 6,
              end: 6,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'تعديل',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.edit_outlined, size: 18, color: color),
                  onPressed: () => addStoreItem(context, table, r),
                ),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                '${sizesOf(table).join(' · ')} مل · ${trim(total)} متاح',
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 2),
            Text(money(price),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          ]),
        ),
      ]),
    ),
  );
}
