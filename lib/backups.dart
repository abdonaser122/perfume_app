// النسخ الاحتياطية: كل يوم ١٢ بالليل بتتعمل لوحدها، والاسترجاع بيضيف اللي ناقص بس ومابيمسحش حاجة
import 'package:flutter/material.dart';

import 'inventory.dart';
import 'main.dart';

class BackupsPage extends StatefulWidget {
  const BackupsPage({super.key});
  @override
  State<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<BackupsPage> {
  late Future<List<Map<String, dynamic>>> future = load();
  bool busy = false;

  Future<List<Map<String, dynamic>>> load() async {
    final r = await supa.rpc('list_backups');
    return [for (final x in r as List) Map<String, dynamic>.from(x as Map)];
  }

  void refresh() => setState(() => future = load());

  String when(Object? iso) {
    final t = DateTime.parse('$iso').toLocal();
    return '${dayKey(t)}  ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> makeNow() async {
    setState(() => busy = true);
    await send(context, () => supa.rpc('make_backup'));
    if (mounted) setState(() => busy = false);
    refresh();
  }

  Future<void> restore(int id) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('نسترجع النسخة دي؟', style: cairo(18, FontWeight.w800)),
        content: Text('الحاجات اللي ناقصة هتتضاف، ومفيش حاجة هتتمسح أو تتغير.', style: cairo(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('استرجع')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => busy = true);
    try {
      final res = await supa.rpc('restore_backup_safe', params: {'p_id': id}) as Map;
      final total = res.values.fold<num>(0, (a, v) => a + (v as num));
      if (mounted) toast(context, total == 0 ? 'مفيش حاجة ناقصة' : 'اتضاف $total حاجة');
    } catch (e) {
      if (mounted) toast(context, 'مقدرش أسترجع، جرب تاني');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'النسخ الاحتياطية', busy: busy, onRefresh: refresh),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(child: Text('مقدرش أجيب النسخ، جرب تاني'));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final rows = snap.data!;
            return ListView(padding: const EdgeInsets.all(16), children: [
              FilledButton.icon(
                onPressed: busy ? null : makeNow,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('نسخة دلوقتي'),
              ),
              const SizedBox(height: 8),
              Text('بتتعمل نسخة كل يوم ١٢ بالليل، وبنحتفظ بآخر ٧ نسخ.',
                  style: cairo(13, FontWeight.w600, Colors.black54)),
              const SizedBox(height: 14),
              if (rows.isEmpty) Text('مفيش نسخ لسه', style: cairo(14)),
              for (final r in rows)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(when(r['created_at']), style: cairo(15, FontWeight.w800)),
                    trailing: TextButton(
                      onPressed: busy ? null : () => restore((r['id'] as num).toInt()),
                      child: const Text('استرجاع'),
                    ),
                  ),
                ),
            ]);
          },
        ),
      );
}
