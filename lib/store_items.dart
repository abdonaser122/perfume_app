// أقسام المتجر الجديدة: تونة وجيفت (كل قسم في جدوله)
import 'package:flutter/material.dart';

import 'cart.dart';
import 'inventory.dart';
import 'main.dart';

// الأقسام بمعرّفات ثابتة، والأسماء اللي بيشوفها المستخدم بتتغير من الإعدادات
const storeTables = {'tuna': 'tuna_items', 'gift': 'gift_items'};

// أحجام التونة (مختلفة عن الزيوت)
const tunaSizes = [6, 10, 12];

List<Map<String, dynamic>> storeRows(String table) => [
      for (final r in (store.value?[table] ?? []) as List) Map<String, dynamic>.from(r as Map)
    ];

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
  late final price = TextEditingController(
      text: widget.row == null ? '' : trim(widget.row!['price'] as num));
  late final qty = TextEditingController(
      text: widget.row == null ? '' : trim(widget.row!['qty'] as num));
  late int? size = widget.row?['size'] as int?;
  bool busy = false;
  String error = '';

  List<int> get sizeOptions => widget.table == 'tuna_items' ? tunaSizes : sizes;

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
    final p = num.tryParse(price.text.trim());
    final q = num.tryParse(qty.text.trim()) ?? 0;
    if (n.isEmpty) return setState(() => error = 'اكتب الاسم');
    if (p == null || p < 0) return setState(() => error = 'السعر غير صحيح');
    if (size == null) return setState(() => error = 'اختار حجم العبوة');
    setState(() {
      busy = true;
      error = '';
    });
    final ok = await send(context, () async {
      // لو الاسم اتغير نمسح القديم الأول
      if (original != null && original != n) {
        await supa.from(widget.table).delete().eq('name', original!);
        await supa.from('products').delete().eq('name', original!);
      }
      await supa.from(widget.table).upsert({'name': n, 'price': p, 'size': size, 'qty': q});
      await syncItemProduct(n, p, q);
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
    final ok = await send(
        context, () => supa.from(widget.table).delete().eq('name', original!));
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
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: price,
                        keyboardType: TextInputType.number,
                        decoration: field('السعر'))),
                const SizedBox(width: 10),
                Expanded(
                    child: TextField(
                        controller: qty,
                        keyboardType: TextInputType.number,
                        decoration: field('الكمية'))),
              ]),
              const SizedBox(height: 14),
              Text('حجم العبوة', style: cairo(14, FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final s in sizeOptions)
                  ChoiceChip(
                    label: Text('$s مل', style: cairo(13, FontWeight.w700)),
                    selected: size == s,
                    onSelected: (_) => setState(() => size = s),
                  ),
              ]),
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

// المخزون بيتحفظ في جدول المنتجات (زي باقي المنتجات) عشان البيع يخصم منه
Future<void> syncItemProduct(String name, num price, num qty) async {
  final ex = await supa.from('products').select('id').eq('name', name).maybeSingle();
  if (ex == null) {
    await supa.from('products').insert({'name': name, 'price': price, 'stock': qty});
  } else {
    await supa.from('products').update({'price': price, 'stock': qty}).eq('id', ex['id']);
  }
}

// المخزون الحالي للصنف (من جدول المنتجات)
num itemStock(String name) {
  for (final p in products) {
    if (p['name'] == name && p['size'] == null) return (p['stock'] ?? 0) as num;
  }
  return 0;
}

// إضافة الصنف للسلة: بيسأل عن العدد ويتأكد إن المخزون يكفي
Future<void> addItemToCart(BuildContext context, Map<String, dynamic> r) async {
  final name = '${r['name']}';
  final stock = itemStock(name);
  if (stock <= 0) return toast(context, 'الصنف ده خلص من المخزن');
  final inCart = cart.value
      .where((l) => l.size == 0 && l.base == name)
      .fold<int>(0, (a, l) => a + l.qty);
  final ans = await ask(context, name, ['العدد'], numbers: true);
  if (ans == null || !context.mounted) return;
  final q = int.tryParse(ans[0].trim());
  if (q == null || q <= 0) return toast(context, 'اكتب العدد صح');
  if (q + inCart > stock) return toast(context, 'المتاح ${trim(stock - inCart)} بس');
  await addToCart([CartLine(name, 0, q, r['price'] as num, 0)]);
  if (context.mounted) toast(context, 'اتضاف للسلة');
}

// كارت الصنف في المتجر: الضغط بيضيف للسلة، والقلم بيفتح التعديل
Widget storeCard(BuildContext context, String table, Map<String, dynamic> r) {
  final color = table == 'tuna_items' ? const Color(0xFF1B6E8A) : const Color(0xFFB7417A);
  final name = '${r['name']}';
  return Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18), side: const BorderSide(color: hairline)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => addItemToCart(context, r),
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
            Text('${r['name']}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('${trim((r['size'] ?? 0) as num)} مل · ${trim(itemStock(name))} متاح',
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 2),
            Text(money(r['price'] as num),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          ]),
        ),
      ]),
    ),
  );
}
