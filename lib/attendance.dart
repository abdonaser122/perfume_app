// الحضور والانصراف: اسم الموظف ثابت (اليوزر بتاعه)، تأخير وانصراف بدري وأوفر تايم،
// وتسجيل يومي بفلتر تقويم
import 'package:flutter/material.dart';

import 'inventory.dart';
import 'main.dart';

const workHours = 9; // عدد ساعات الشغل
const shiftStartHour = 9; // ميعاد بداية الشغل 9 صباحاً

String hm(DateTime d) {
  final l = d.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

// بداية الشغل في اليوم ده (بالوقت المحلي)
DateTime shiftStart(String day) {
  final d = DateTime.parse(day);
  return DateTime(d.year, d.month, d.day, shiftStartHour);
}

// الدقايق اللي اشتغلها الموظف
int workedMin(Map<String, dynamic> r) {
  if (r['check_out'] == null) return 0;
  return DateTime.parse(r['check_out'] as String)
      .difference(DateTime.parse(r['check_in'] as String))
      .inMinutes;
}

// التأخير: الدقايق اللي حضرها بعد ميعاد البداية
int lateMin(Map<String, dynamic> r) {
  final d = DateTime.parse(r['check_in'] as String)
      .toLocal()
      .difference(shiftStart(r['day'] as String))
      .inMinutes;
  return d < 0 ? 0 : d;
}

// الانصراف البدري: الدقايق الناقصة من الـ 9 ساعات
int earlyMin(Map<String, dynamic> r) {
  if (r['check_out'] == null) return 0;
  final end = shiftStart(r['day'] as String).add(const Duration(hours: workHours));
  final d = end.difference(DateTime.parse(r['check_out'] as String).toLocal()).inMinutes;
  return d < 0 ? 0 : d;
}

// الأوفر تايم: الدقايق اللي بعد الـ 9 ساعات بس
int overMin(Map<String, dynamic> r) {
  final d = workedMin(r) - workHours * 60;
  return d < 0 ? 0 : d;
}

String durText(int m) => '${m ~/ 60} ساعة ${m % 60} دقيقة';

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});
  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

typedef AttendanceData = ({List<Map<String, dynamic>> rows, Map<String, dynamic>? mine});

class _AttendancePageState extends State<AttendancePage> {
  // اسم الموظف = اليوزر اللي دخل بيه، مش بيتكتب
  final me = userName(supa.auth.currentUser?.email ?? '');
  final today = dayKey(DateTime.now());
  DateTimeRange range = DateTimeRange(start: DateTime.now(), end: DateTime.now());
  late Future<AttendanceData> future = load();
  bool busy = false;

  Future<AttendanceData> load() async {
    final rows = [
      for (final r in await supa
          .from('attendance')
          .select()
          .gte('day', dayKey(range.start))
          .lte('day', dayKey(range.end))
          .order('day', ascending: false)
          .order('check_in', ascending: true))
        Map<String, dynamic>.from(r as Map)
    ];
    final todayRow = await supa
        .from('attendance')
        .select()
        .eq('day', today)
        .eq('employee', me)
        .maybeSingle();
    return (
      rows: rows,
      mine: todayRow == null ? null : Map<String, dynamic>.from(todayRow as Map),
    );
  }

  void refresh() => setState(() => future = load());

  Future<void> pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2100),
      initialDateRange: range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      range = picked;
      future = load();
    });
  }

  Future<void> punch(Map<String, dynamic>? open) async {
    setState(() => busy = true);
    final now = DateTime.now().toUtc().toIso8601String();
    await send(context, () async {
      if (open == null) {
        await supa
            .from('attendance')
            .insert({'employee': me, 'day': today, 'check_in': now});
      } else {
        await supa.from('attendance').update({'check_out': now}).eq('id', open['id']);
      }
    });
    if (mounted) setState(() => busy = false);
    refresh();
  }

  // مربع إحصائية: أيقونة ملونة ورقم واضح
  Widget stat(String label, String value, IconData icon, {Color? color}) {
    final c = color ?? purple;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFECE6F3)),
      ),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: c),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: cairo(12, FontWeight.w700, Colors.black54)),
            const SizedBox(height: 2),
            Text(value, style: cairo(15, FontWeight.w900, c)),
          ]),
        ),
      ]),
    );
  }

  // الحالة: مش مسجل / شغال / خلص
  Widget statusChip(Map<String, dynamic>? mine) {
    final (text, color) = mine == null
        ? ('مش مسجل', Colors.black54)
        : mine['check_out'] == null
            ? ('شغال دلوقتي', const Color(0xFF1B8A4B))
            : ('خلص الشغل', purple);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: cairo(12, FontWeight.w800, Colors.white)),
    );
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

  String timeOf(Map<String, dynamic>? r, String key) =>
      r == null || r[key] == null ? '—' : hm(DateTime.parse(r[key] as String));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'الحضور', onRefresh: refresh),
        body: FutureBuilder<AttendanceData>(
          future: future,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('مش قادر أجيب الحضور', style: cairo(15)));
            }
            final data = snap.data;
            if (data == null) return const Center(child: CircularProgressIndicator());
            final mine = data.mine;
            final openRow = mine != null && mine['check_out'] == null ? mine : null;
            final rangeText = dayKey(range.start) == dayKey(range.end)
                ? dayKey(range.start)
                : '${dayKey(range.start)}  إلى  ${dayKey(range.end)}';

            return ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                      colors: [Color(0xFF6A2FC8), Color(0xFF25134D)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft),
                ),
                child: Row(children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: Colors.white,
                    child: Text(me.isEmpty ? '?' : me[0].toUpperCase(),
                        style: cairo(22, FontWeight.w900, purple)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(me, style: cairo(18, FontWeight.w900, Colors.white)),
                      const SizedBox(height: 2),
                      Text('النهارده $today',
                          style: cairo(13, FontWeight.w700, Colors.white70)),
                    ]),
                  ),
                  statusChip(mine),
                ]),
              ),
              box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (mine == null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: busy ? null : () => punch(null),
                    icon: const Icon(Icons.login),
                    label: Text('تسجيل حضور', style: cairo(17, FontWeight.w800)),
                  )
                else if (openRow != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: minus, minimumSize: const Size.fromHeight(56)),
                    onPressed: busy ? null : () => punch(openRow),
                    icon: const Icon(Icons.logout),
                    label: Text('تسجيل انصراف', style: cairo(17, FontWeight.w800)),
                  ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: stat('حضور', timeOf(mine, 'check_in'), Icons.login_rounded,
                          color: const Color(0xFF1B8A4B))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: stat('انصراف', timeOf(mine, 'check_out'), Icons.logout_rounded,
                          color: minus)),
                ]),
                const SizedBox(height: 10),
                stat('انصراف بدري', mine == null ? '—' : durText(earlyMin(mine)),
                    Icons.directions_walk_rounded,
                    color: const Color(0xFFE08A00)),
                const SizedBox(height: 10),
                stat('عدد ساعات الشغل', mine == null ? '—' : durText(workedMin(mine)),
                    Icons.work_outline_rounded),
                const SizedBox(height: 10),
                stat('أوفر تايم', mine == null ? '—' : durText(overMin(mine)),
                    Icons.timer_outlined,
                    color: const Color(0xFF1B8A4B)),
              ])),
              Row(children: [
                Expanded(
                    child: Text('التسجيل اليومي', style: cairo(18, FontWeight.w800))),
                TextButton.icon(
                  onPressed: busy ? null : pickRange,
                  icon: const Icon(Icons.calendar_month),
                  label: Text('التقويم', style: cairo(14, FontWeight.w800)),
                ),
              ]),
              Text(rangeText, style: cairo(13, FontWeight.w700, Colors.black54)),
              const SizedBox(height: 8),
              if (data.rows.isEmpty) Text('مفيش تسجيلات في الفترة دي', style: cairo(14)),
              for (final r in data.rows)
                Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFECE6F3))),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFF2E9FF),
                      child: Text('${r['employee']}'.isEmpty ? '?' : '${r['employee']}'[0].toUpperCase(),
                          style: cairo(15, FontWeight.w900, purple)),
                    ),
                    title: Text('${r['employee']} · ${r['day']}',
                        style: cairo(15, FontWeight.w700)),
                    subtitle: Text(
                        'حضور ${timeOf(r, 'check_in')} · انصراف ${timeOf(r, 'check_out')}'
                        '\nانصراف بدري ${durText(earlyMin(r))}'
                        ' · أوفر تايم ${durText(overMin(r))}',
                        style: cairo(12)),
                    isThreeLine: true,
                    trailing: Text(
                        r['check_out'] == null ? 'شغال' : '${trim(workedMin(r) / 60)} س',
                        style: cairo(14, FontWeight.w800,
                            r['check_out'] == null ? const Color(0xFF1B8A4B) : purple)),
                  ),
                ),
            ]);
          },
        ),
      );
}

// لو الموظف نسي ينصرف يوم قبل: البرنامج يسأله أول ما يفتح.
// لو خلص، الانصراف بيتسجل على ميعاد نهاية الشيفت بدل الوقت اللي فتح فيه البرنامج
Future<void> askForgottenCheckout(BuildContext context) async {
  try {
    final me = userName(supa.auth.currentUser?.email ?? '');
    final today = dayKey(DateTime.now());
    final open = await supa
        .from('attendance')
        .select()
        .eq('employee', me)
        .isFilter('check_out', null)
        .lt('day', today)
        .order('day', ascending: false)
        .limit(1)
        .maybeSingle();
    if (open == null || !context.mounted) return;

    final checkIn = DateTime.parse('${open['check_in']}').toLocal();
    final day = DateTime.parse('${open['day']}');
    final scheduledEnd = DateTime(day.year, day.month, day.day, shiftStartHour + workHours);
    final suggested = scheduledEnd.isAfter(checkIn)
        ? scheduledEnd
        : checkIn.add(const Duration(hours: workHours));
    final time =
        '${suggested.hour.toString().padLeft(2, '0')}:${suggested.minute.toString().padLeft(2, '0')}';

    final done = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('إنت لسه شغال؟', style: cairo(18, FontWeight.w800)),
        content: Text(
            'فاضل مسجل انصراف يوم ${open['day']}. لو خلصت، هنسجل الانصراف على الساعة $time.',
            style: cairo(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('أيوه، لسه')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('لأ، خلصت')),
        ],
      ),
    );
    if (done != true) return;
    await supa
        .from('attendance')
        .update({'check_out': suggested.toUtc().toIso8601String()}).eq('id', open['id']);
  } catch (_) {
    // لو النت مش موجود، مفيش داعي نزعج الموظف
  }
}
