// الحضور والانصراف: اسم الموظف، وتسجيل حضور يتحول لانصراف، وحساب الساعات
import 'package:flutter/material.dart';

import 'inventory.dart';
import 'main.dart';

const workHours = 9; // هنعدلها لاحقاً مع الأوفر تايم

String hm(DateTime d) {
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});
  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  final name = TextEditingController();
  final today = dayKey(DateTime.now());
  late Future<List<Map<String, dynamic>>> future = todayRows();
  bool busy = false;
  String error = '';

  Future<List<Map<String, dynamic>>> todayRows() async => [
        for (final r in await supa
            .from('attendance')
            .select()
            .eq('day', today)
            .order('check_in', ascending: true))
          Map<String, dynamic>.from(r as Map)
      ];

  void refresh() => setState(() => future = todayRows());

  Future<void> punch(Map<String, dynamic>? open) async {
    final n = name.text.trim();
    if (n.isEmpty) return setState(() => error = 'اكتب اسم الموظف الأول');
    setState(() {
      busy = true;
      error = '';
    });
    final now = DateTime.now().toUtc().toIso8601String();
    await send(context, () async {
      if (open == null) {
        await supa
            .from('attendance')
            .insert({'employee': n, 'day': today, 'check_in': now});
      } else {
        await supa.from('attendance').update({'check_out': now}).eq('id', open['id']);
      }
    });
    if (mounted) setState(() => busy = false);
    refresh();
  }

  Map<String, dynamic>? mine(List<Map<String, dynamic>> rows) {
    final n = name.text.trim();
    for (final r in rows) {
      if (r['employee'] == n) return r;
    }
    return null;
  }

  double hoursOf(Map<String, dynamic> r) {
    final inAt = DateTime.parse(r['check_in'] as String);
    final outAt = DateTime.parse(r['check_out'] as String);
    return outAt.difference(inAt).inMinutes / 60;
  }

  Widget box(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFECE6F3)),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'الحضور', onRefresh: refresh),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: future,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('مش قادر أجيب الحضور', style: cairo(15)));
            }
            final rows = snap.data;
            if (rows == null) return const Center(child: CircularProgressIndicator());
            final me = mine(rows);
            final openRow = me != null && me['check_out'] == null ? me : null;

            return ListView(padding: const EdgeInsets.all(16), children: [
              box(TextField(
                controller: name,
                onChanged: (_) => setState(() => error = ''),
                decoration: InputDecoration(
                  labelText: 'اسم الموظف',
                  filled: true,
                  fillColor: const Color(0xFFF6F3FA),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              )),
              box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('النهارده ${dayKey(DateTime.now())}',
                    textAlign: TextAlign.center, style: cairo(14, FontWeight.w700)),
                const SizedBox(height: 12),
                if (me == null) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: busy ? null : () => punch(null),
                    icon: const Icon(Icons.login),
                    label: Text('تسجيل حضور', style: cairo(17, FontWeight.w800)),
                  ),
                ] else if (openRow != null) ...[
                  Text('حضرت الساعة ${hm(DateTime.parse(openRow['check_in'] as String))}',
                      textAlign: TextAlign.center, style: cairo(15, FontWeight.w700)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: minus, minimumSize: const Size.fromHeight(56)),
                    onPressed: busy ? null : () => punch(openRow),
                    icon: const Icon(Icons.logout),
                    label: Text('تسجيل انصراف', style: cairo(17, FontWeight.w800)),
                  ),
                ] else ...[
                  Text(
                    'تسجيل حضور الساعة ${hm(DateTime.parse(me['check_in'] as String))}\n'
                    'تسجيل انصراف الساعة ${hm(DateTime.parse(me['check_out'] as String))}\n'
                    'عدد ساعات الشغل ${trim(hoursOf(me))} من $workHours',
                    textAlign: TextAlign.center,
                    style: cairo(15, FontWeight.w700),
                  ),
                ],
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(error,
                        textAlign: TextAlign.center, style: cairo(13, FontWeight.w700, minus)),
                  ),
              ])),
              Text('حضور اليوم', style: cairo(18, FontWeight.w800)),
              const SizedBox(height: 8),
              if (rows.isEmpty) Text('مفيش تسجيلات النهارده', style: cairo(14)),
              for (final r in rows)
                Card(
                  elevation: 0,
                  child: ListTile(
                    title: Text('${r['employee']}', style: cairo(15, FontWeight.w700)),
                    subtitle: Text(
                        'حضور ${hm(DateTime.parse(r['check_in'] as String))}'
                        '${r['check_out'] == null ? '' : ' · انصراف ${hm(DateTime.parse(r['check_out'] as String))}'}',
                        style: cairo(12)),
                    trailing: Text(
                        r['check_out'] == null ? 'شغال' : '${trim(hoursOf(r))} ساعة',
                        style: cairo(14, FontWeight.w800,
                            r['check_out'] == null ? const Color(0xFF1B8A4B) : purple)),
                  ),
                ),
            ]);
          },
        ),
      );
}
