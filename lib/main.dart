import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cart.dart';
import 'inventory.dart';
import 'report.dart';
import 'sales.dart';
import 'people_sales.dart';
import 'backups.dart';
import 'store_items.dart';
import 'attendance.dart';
import 'cash_close.dart';
import 'day_report.dart';
import 'offline.dart';

const purple = Color(0xFF6A2FC8);
const lilac = Color(0xFFF2E9FF);
// لوحة الألوان: بنفسجي واحد بدرجاته، ومعاه محايدات هادية
const purpleDark = Color(0xFF25134D);
const purpleLight = Color(0xFF9D71E8);
const pageBg = Color(0xFFF8F6FC);
const hairline = Color(0xFFEAE4F4);
const ink = Color(0xFF1E1630);
const muted = Color(0xFF6F6882);
const pays = ['كاش', 'فيزا', 'فودافون كاش'];
const sizes = [30, 50, 100];
const payIcons = {
  'كاش': (Icons.payments, Color(0xFF9D71E8)),
  'فيزا': (Icons.credit_card, Color(0xFF1A4FA0)),
  'فودافون كاش': (Icons.phone_android, Color(0xFFD50000)),
};

Widget payIcon(String m, [Color? color]) =>
    Icon(payIcons[m]!.$1, color: color ?? payIcons[m]!.$2);
const supabaseUrl = 'https://zhgbuvvdhnfzuazwztrn.supabase.co';
const supabaseKey = 'sb_publishable_7thJ3jdsgwfVMGRf3h9dlg_12hDEQ9k';

SupabaseClient get supa => Supabase.instance.client;

// رقم النسخة بيتحط وقت البناء على GitHub
const buildNumber = int.fromEnvironment('BUILD');
const releases = 'https://github.com/abdonaser122/perfume_app/releases';

// silent: الفحص التلقائي أول ما التطبيق يفتح، من غير أي رسائل
Future<void> checkUpdate(BuildContext context, {bool silent = false}) async {
  if (kIsWeb) return; // التحديث بيكون للـ APK بس
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  void say(String t) {
    if (!silent && context.mounted) toast(context, t);
  }

  try {
    final request = await client.getUrl(Uri.parse(
        'https://api.github.com/repos/abdonaser122/perfume_app/releases/latest'));
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) return say('مفيش تحديثات متاحة دلوقتي');
    final latest = int.tryParse('${jsonDecode(body)['tag_name']}'.substring(1)) ?? 0;
    if (latest <= buildNumber) return say('عندك آخر نسخة');
    if (!context.mounted) return;
    await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => UpdateDialog(latest));
  } catch (_) {
    say('مشكلة في الاتصال');
  } finally {
    client.close();
  }
}

// التحميل منفصل عن المربع: لو قفلته أو خرجت بيكمل، ولو اتقطع بيكمل من مكانه
final downloadProgress = ValueNotifier<double?>(null);
Future<File>? _download;

Future<File> downloadUpdate(int version) =>
    _download ??= _fetch(version).whenComplete(() => _download = null);

Future<File> _fetch(int version) async {
  final dir = await getTemporaryDirectory();
  final done = File('${dir.path}/perfume-$version.apk');
  if (await done.exists()) {
    downloadProgress.value = 1;
    return done;
  }
  final part = File('${done.path}.part');
  var received = await part.exists() ? await part.length() : 0;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request =
        await client.getUrl(Uri.parse('$releases/download/b$version/app-release.apk'));
    if (received > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
    final response = await request.close();
    if (response.statusCode == 416) {
      await part.delete();
      throw const HttpException('restart');
    }
    if (response.statusCode != 200 && response.statusCode != 206) {
      throw const HttpException('download');
    }
    // 200 معناها السيرفر هيبعت الملف من أوله
    final resumed = response.statusCode == 206;
    if (!resumed) received = 0;
    final total = response.contentLength > 0 ? received + response.contentLength : -1;
    final sink = part.openWrite(mode: resumed ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) downloadProgress.value = received / total;
      }
    } finally {
      await sink.close();
    }
    if (total > 0 && received != total) throw const HttpException('incomplete');
    downloadProgress.value = 1;
    return part.rename(done.path);
  } finally {
    client.close();
  }
}

class UpdateDialog extends StatefulWidget {
  final int version;
  const UpdateDialog(this.version, {super.key});
  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  String error = '';
  bool downloading = false;

  @override
  void initState() {
    super.initState();
    // لو التحميل شغال من قبل، كمل عرضه
    if (_download != null) update();
  }

  Future<void> update() async {
    setState(() {
      downloading = true;
      error = '';
    });
    try {
      final file = await downloadUpdate(widget.version);
      if (!mounted) return;
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        error = 'اسمح للتطبيق بتثبيت التحديثات وحاول تاني';
      }
    } catch (_) {
      error = 'التحميل وقف، دوس تاني وهيكمل من مكانه';
    }
    if (mounted) setState(() => downloading = false);
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: const Color(0xFFEDE8F5),
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: ValueListenableBuilder<double?>(
            valueListenable: downloadProgress,
            builder: (_, progress, __) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('فيه تحديث جديد 🎉',
                    style: cairo(24, FontWeight.w800, const Color(0xFF1E1B2E))),
                const SizedBox(height: 14),
                Text('بياناتك وخزنة الباسوردات هتفضل زي ما هي.',
                    style: cairo(16, FontWeight.w500, const Color(0xFF3B3650))),
                if (progress != null) ...[
                  const SizedBox(height: 22),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: const Color(0xFFD1B8FF),
                      color: purple,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('${(progress * 100).round()}%',
                      style: cairo(12, FontWeight.w700, purple)),
                ],
                if (error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(error, style: cairo(13, FontWeight.w600, minus)),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(downloading ? 'كمّل في الخلفية' : 'بعدين',
                        style: cairo(15, FontWeight.w700, purple)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: purple,
                        disabledBackgroundColor: const Color(0xFFCFC6DD),
                        minimumSize: const Size.fromHeight(54),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: downloading ? null : update,
                      child: Text('حدّث دلوقتي',
                          style: cairo(16, FontWeight.w800, Colors.white)),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ),
      );
}

// كل بيانات التطبيق، والصفحات بتتحدث لما تتغير
final store = ValueNotifier<Map<String, dynamic>?>(null);

// القسم اللي مختار في المتجر: الزيوت / تونة / جيفت
final storeCat = ValueNotifier<String>('oil');

// أسماء الأقسام (قابلة للتعديل من الإعدادات، وبتتحفظ مع حساب المستخدم)
const catIds = ['oil', 'tuna', 'gift'];
const catDefaults = {'oil': 'الزيوت', 'tuna': 'تونة', 'gift': 'جيفت'};
final catNames = ValueNotifier<Map<String, String>>({...catDefaults});

String catName(String id) => catNames.value[id] ?? catDefaults[id]!;

Map<String, String> readCatNames() {
  final saved = supa.auth.currentUser?.userMetadata?['cat_names'];
  final out = Map<String, String>.from(catDefaults);
  if (saved is Map) {
    for (final id in catIds) {
      final v = saved[id];
      if (v is String && v.trim().isNotEmpty) out[id] = v.trim();
    }
  }
  return out;
}

// جداول الجرد الجديدة: لو ما اتقرتش، باقي التطبيق يفضل شغال
Future<List> rows(String table) async {
  try {
    return await supa.from(table).select().order('name', ascending: true);
  } catch (_) {
    return store.value?[table] ?? [];
  }
}

Future<void> reload() async {
  // التصنيف والمفضلة محفوظين مع اسم العطر
  final results = await Future.wait<dynamic>(
      [supa.rpc('app_data'), supa.from('names').select('name, cat, fav')]);
  final inv = await Future.wait([rows('inv_tabs'), rows('inv_items')]);
  final shop = await Future.wait([rows('tuna_items'), rows('gift_items')]);
  // الأشخاص (السند): الاسم والصورة بيتعدلوا، والمفتاح ثابت
  List<Map<String, dynamic>> people;
  try {
    people = [
      for (final r in await supa.from('people').select().order('key') as List)
        Map<String, dynamic>.from(r as Map)
    ];
  } catch (_) {
    people = [
      for (final p in (store.value?['people'] ?? []) as List)
        Map<String, dynamic>.from(p as Map)
    ];
  }
  catNames.value = readCatNames();
  store.value = {
    'inv_tabs': inv[0],
    'inv_items': inv[1],
    'tuna_items': shop[0],
    'gift_items': shop[1],
    'people': people,
    ...Map<String, dynamic>.from(results[0] as Map),
    'info': {for (final n in results[1] as List) n['name'] as String: n},
  };
}

List get products => store.value?['products'] ?? [];
num oilOf(String base) => (store.value?['oil'] ?? {})[base] ?? 0;
List<String> get perfumes {
  final all = <String>{
    for (final p in products)
      if (p['base'] != null) p['base'] as String,
    for (final n in store.value?['names'] ?? []) n as String,
    for (final k in (store.value?['oil'] ?? {}).keys) k as String,
  }.toList();
  all.sort();
  return all;
}

Map? productOf(String base, int size) {
  for (final p in products) {
    if (p['base'] == base && p['size'] == size) return p as Map;
  }
  return null;
}

String money(num v) => '${v.toStringAsFixed(0)} ج.م';

// رسالة الصفحة الفاضية: بتقول إيه اللي ناقص، ومعاها زرار للخطوة الجاية
Widget emptyNote({
  required IconData icon,
  required String text,
  String? hint,
  String? button,
  VoidCallback? onTap,
}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(children: [
        Icon(icon, size: 52, color: const Color(0xFF6A2FC8).withAlpha(120)),
        const SizedBox(height: 10),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.black54)),
        ],
        if (button != null && onTap != null) ...[
          const SizedBox(height: 14),
          FilledButton(onPressed: onTap, child: Text(button)),
        ],
      ]),
    );
String when(String s) => DateTime.parse(s).toLocal().toString().substring(0, 16);
num sum(Iterable l) => l.fold<num>(0, (s, e) => s + e['amount']);

Future<bool> confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه')),
        ],
      ),
    ) ??
    false;

void toast(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

// أي تعديل على السيرفر يعدي من هنا
Future<bool> send(BuildContext context, Future<dynamic> Function() action) async {
  var ok = false;
  try {
    await action();
    ok = true;
  } on PostgrestException catch (e) {
    if (context.mounted) toast(context, e.code == '23505' ? 'متسجل قبل كده' : e.message);
  } catch (_) {
    if (context.mounted) toast(context, 'مشكلة في الاتصال، راجع قبل ما تعيد');
  }
  try {
    await reload();
  } catch (_) {}
  return ok;
}

Future<List<String>?> ask(BuildContext context, String title, List<String> labels,
    {bool numbers = false}) {
  final c = labels.map((_) => TextEditingController()).toList();
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < labels.length; i++)
            TextField(
              controller: c[i],
              keyboardType:
                  numbers || labels[i] == 'المبلغ' ? TextInputType.number : TextInputType.text,
              decoration: InputDecoration(labelText: labels[i]),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.map((e) => e.text.trim()).toList()),
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}

// مربع اختيار
Widget box(String text, bool selected, VoidCallback onTap, {String? pay}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: selected ? purple : Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: selected ? purple : hairline)),
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 80,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (pay != null) payIcon(pay, selected ? Colors.white : null),
                Text(text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: selected ? Colors.white : Colors.black87)),
              ]),
            ),
          ),
        ),
      ),
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  await loadCart();
  runApp(const App());
}

// شكل البرنامج كله من مكان واحد
ThemeData appTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: purple).copyWith(
    primary: purple,
    onPrimary: Colors.white,
    primaryContainer: lilac,
    onPrimaryContainer: purpleDark,
    secondary: purpleLight,
    secondaryContainer: lilac,
    onSecondaryContainer: purpleDark,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: Colors.white,
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: lilac,
    outline: const Color(0xFFCFC5E3),
    outlineVariant: hairline,
  );
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  final big = RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
  return ThemeData(
    colorScheme: scheme,
    textTheme: GoogleFonts.cairoTextTheme().apply(bodyColor: ink, displayColor: ink),
    scaffoldBackgroundColor: pageBg,
    dividerTheme: const DividerThemeData(color: hairline),
    appBarTheme: const AppBarTheme(
        backgroundColor: pageBg, surfaceTintColor: Colors.transparent, centerTitle: true),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18), side: const BorderSide(color: hairline)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      prefixIconColor: purple,
      border: border(hairline),
      enabledBorder: border(hairline),
      focusedBorder: border(purple, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 46), shape: rounded)),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: rounded)),
    dialogTheme: DialogThemeData(backgroundColor: Colors.white, shape: big),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating, backgroundColor: purpleDark, shape: rounded),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: purple),
  );
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(),
        // على الويب الشاشة بتكون عريضة جدًا، فبنحصر المحتوى في عرض موبايل ونتوسطه
        builder: (_, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: kIsWeb
              ? ColoredBox(
                  color: const Color(0xFF0B0720),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: child!,
                    ),
                  ),
                )
              : child!,
        ),
        home: StreamBuilder<AuthState>(
          stream: supa.auth.onAuthStateChange,
          builder: (_, __) =>
              supa.auth.currentSession == null ? const Login() : const Shell(),
        ),
      );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final user = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool hidden = true;

  Future<void> signIn() async {
    final name = user.text.trim().toLowerCase();
    if (name.isEmpty || password.text.isEmpty) {
      return toast(context, 'اكتب اليوزر والباسورد');
    }
    setState(() => busy = true);
    try {
      // اليوزر بيتحول لإيميل داخلي، ولو اتكتب إيميل كامل بيتبعت زي ما هو
      await supa.auth.signInWithPassword(
          email: name.contains('@') ? name : '$name@perfume.app',
          password: password.text);
    } on AuthException catch (_) {
      if (mounted) toast(context, 'اليوزر أو الباسورد غلط');
    } catch (_) {
      if (mounted) toast(context, 'مفيش اتصال بالإنترنت');
    }
    if (mounted) setState(() => busy = false);
  }

  InputDecoration field(String label, IconData icon, [Widget? suffix]) => InputDecoration(
        hintText: label,
        hintStyle: const TextStyle(color: Color(0xFF7A7A8C)),
        prefixIcon: Icon(icon, color: const Color(0xFF6A2FC8)),
        suffixIcon: suffix,
        filled: true,
        fillColor: pageBg,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [Color(0xFF6A2FC8), Color(0xFF25134D), Color(0xFF0B0720)])),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: Image.asset('assets/logo.png', width: 200, height: 200),
                  ),
                  const SizedBox(height: 14),
                  const Text('محلك كله في مكان واحد',
                      style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                        color: Colors.white, borderRadius: BorderRadius.circular(32)),
                    child: Column(children: [
                      const Text('تسجيل الدخول',
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF6A2FC8))),
                      const SizedBox(height: 20),
                      TextField(
                        controller: user,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: field('اليوزر', Icons.person_outline),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: password,
                        obscureText: hidden,
                        onSubmitted: (_) => signIn(),
                        decoration: field(
                            'الباسورد',
                            Icons.lock_outline,
                            IconButton(
                              onPressed: () => setState(() => hidden = !hidden),
                              icon: Icon(hidden
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined),
                            )),
                      ),
                      const SizedBox(height: 22),
                      // Container مش Ink: الـ Ink بيترسم تحت المربع الأبيض فبيختفي
                      GestureDetector(
                        onTap: busy ? null : signIn,
                        child: Container(
                          height: 60,
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              gradient: const LinearGradient(
                                  colors: [Color(0xFF6A2FC8), Color(0xFF9D71E8)]),
                              boxShadow: const [
                                BoxShadow(
                                    color: Color(0x666A2FC8),
                                    blurRadius: 18,
                                    offset: Offset(0, 8))
                              ]),
                          child: Center(
                            child: Text(busy ? 'استنى...' : 'دخول',
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white)),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

// الشريط العلوي: صورة المستخدم على الشمال، وجنبها الترحيب والاسم، والزرار على اليمين
class PageHeader extends StatelessWidget {
  final Widget action;
  final bool offline;
  const PageHeader({super.key, required this.action, this.offline = false});

  @override
  Widget build(BuildContext context) {
    final meta = supa.auth.currentUser?.userMetadata ?? {};
    final email = supa.auth.currentUser?.email ?? '';
    // الاسم اللي اتسجل، ولو مفيش بنعرض اليوزر (من غير الإيميل)
    final name = meta['name'] ?? email.split('@').first;
    final String? avatar = meta['avatar'];
    final greet = DateTime.now().hour < 12 ? 'صباح الخير' : 'مساء الخير';
    // LTR عشان الصورة تفضل على الشمال فعلاً، والكلام جوه بيفضل عربي
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 12, 8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: hairline),
            boxShadow: const [
              BoxShadow(color: Color(0x106A2FC8), blurRadius: 16, offset: Offset(0, 6))
            ],
          ),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: lilac,
              backgroundImage: avatar == null ? null : NetworkImage(avatar),
              child: avatar == null ? Icon(Icons.person, color: purple) : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(greet, style: cairo(13, FontWeight.w500, Colors.black54)),
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: cairo(17, FontWeight.w800)),
                    if (offline)
                      Text('مفيش اتصال', style: cairo(11, FontWeight.w700, minus)),
                  ],
                ),
              ),
            ),
            action,
          ]),
        ),
      ),
    );
  }
}

// الشريط اللي فوق كل صفحة: الهيدر، وبعده عنوان الصفحة لو فيه
PreferredSizeWidget pageBar(BuildContext context, String title,
    {List<Widget> actions = const [],
    bool back = true,
    bool busy = false,
    bool offline = false,
    VoidCallback? onMenu,
    VoidCallback? onRefresh}) {
  final top = MediaQuery.of(context).padding.top;
  final hasTitle = title.isNotEmpty;
  final Widget action = onMenu != null
      ? Row(mainAxisSize: MainAxisSize.min, children: [
          if (onRefresh != null)
            IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh)),
          const CartButton(),
          IconButton(onPressed: onMenu, icon: const Icon(Icons.menu, size: 30)),
        ])
      : back
          ? IconButton(
              onPressed: () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_forward))
          : const SizedBox.shrink();
  return PreferredSize(
    preferredSize: Size.fromHeight(top + 84 + (hasTitle ? 48 : 0) + (busy ? 4 : 0)),
    child: Padding(
      padding: EdgeInsets.only(top: top),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PageHeader(action: action, offline: offline),
        if (hasTitle)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
            child: Row(children: [
              Expanded(child: Text(title, style: cairo(22, FontWeight.w900))),
              ...actions,
            ]),
          ),
        if (busy) const LinearProgressIndicator(minHeight: 4),
      ]),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  bool offline = false;
  Timer? timer;
  final scaffoldKey = GlobalKey<ScaffoldState>();

  Future<void> refresh() async {
    var failed = false;
    try {
      await reload();
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => offline = failed);
    // النت رجع: نزامن اللي اتحفظ على الجهاز
    if (!failed) {
      final n = await flushPending();
      if (n > 0 && mounted) toast(context, 'اتزامن $n عملية من اللي اتسجلت بدون نت');
    }
  }

  // أول ما البرنامج يفتح: التحديث الأول لو فيه، وبعده تنبيه "متنساش"
  Future<void> welcome() async {
    // البيانات بتتحمل على طول، من غير ما تستنى فحص التحديث
    final loading = refresh();
    await checkUpdate(context, silent: true);
    await loading;
    if (!mounted) return;
    await askForgottenCheckout(context);
    if (!mounted || store.value == null || !alertsOn) return;
    await showDialog(
        context: context,
        builder: (_) => ReminderDialog(onExpenses: () => setState(() => tab = 2)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => welcome());
    loadPending();
    supa.auth.refreshSession().then((_) => refresh(), onError: (_) {});
    // النسخة التلقائية بعد ما الشاشة تفتح، عشان ما تزحمش التحميل
    if (isAdmin) {
      Future.delayed(const Duration(seconds: 5),
          () => supa.rpc('auto_backup').then((_) {}, onError: (_) {}));
    }
    // تحديث كل دقيقة بدل كل 15 ثانية، عشان ما يحملش كل الداتا كتير
    timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  // زرار سريع شكله واسمه بيتغيروا حسب الصفحة
  Widget? quickButton(BuildContext context) {
    // صفحة المصاريف ليها زرار مصروف جوه الملخص، فمفيش زرار عايم عشان ما يغطيش الشخصيات
    if (tab == 2) return null;
    if (tab == 0) {
      return AnimatedBuilder(
        animation: Listenable.merge([storeCat, catNames]),
        builder: (_, __) {
          final cat = storeCat.value;
          return _quickFab(
            Icons.add,
            cat == 'oil' ? 'إضافة ${catName('oil')}' : 'إضافة ${catName(cat)}',
            () => cat == 'oil'
                ? addPerfume(context)
                : addStoreItem(context, storeTables[cat]!, null),
          );
        },
      );
    }
    final (icon, label, action) = switch (tab) {
      1 => (
          Icons.water_drop_outlined,
          'زيوت',
          () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const OilsPage()))
        ),
      _ => (Icons.add, 'مصروف', () => addExpense(context)),
    };
    return _quickFab(icon, label, action);
  }

  Widget _quickFab(IconData icon, String label, VoidCallback action) {
    return SizedBox(
      width: 64,
      height: 64,
      child: FloatingActionButton(
        backgroundColor: const Color(0xFF6A2FC8),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        onPressed: () {
          if (store.value != null) action();
        },
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 22),
          Text(label, style: cairo(10, FontWeight.w700, Colors.white)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      // القايمة بتطلع من اليمين، وتقدر تسحبها من نص الشاشة
      drawer: SideMenu(tab: tab, onTab: (i) => setState(() => tab = i)),
      drawerEdgeDragWidth: MediaQuery.of(context).size.width / 2,
      appBar: pageBar(context, '',
          offline: offline,
          onMenu: () => scaffoldKey.currentState?.openDrawer()),
      body: ValueListenableBuilder(
        valueListenable: store,
        builder: (_, value, __) {
          if (value == null) return const Center(child: CircularProgressIndicator());
          // من غير const، عشان الصفحة تتحدث لما البيانات تتغير
          // ignore: prefer_const_constructors
          return [NamesPage(), StockPage(), MoneyPage()][tab];
        },
      ),
      // end في العربي يعني تحت على الشمال
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: quickButton(context),
      bottomNavigationBar: CurvedBar(index: tab, onTap: (i) => setState(() => tab = i)),
    );
  }
}

const barColor = Color(0xFF25134D);
const barItems = [
  (Icons.storefront_outlined, 'متجر'),
  (Icons.inventory_2_outlined, 'المخزون'),
  (Icons.payments_outlined, 'مصاريف'),
];

// شريط سفلي: دايرة بتتحرك للصفحة المختارة وتحتها تجويف
class CurvedBar extends StatelessWidget {
  final int index;
  final void Function(int) onTap;
  const CurvedBar({super.key, required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: SizedBox(
          height: 92,
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth / barItems.length;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: index.toDouble()),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              builder: (context, pos, _) {
                // العربي من اليمين، فأول عنصر على اليمين
                final x = box.maxWidth - (pos + .5) * w;
                return Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: NotchPainter(x))),
                  Positioned(
                    left: x - 28,
                    top: 0,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                              colors: [Color(0xFF6A2FC8), Color(0xFF9D71E8)])),
                      child: Icon(barItems[index].$1, color: Colors.white),
                    ),
                  ),
                  Row(children: [
                    for (var i = 0; i < barItems.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onTap(i),
                          child: SizedBox(
                            height: 92,
                            child:
                                Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                              if (i != index) Icon(barItems[i].$1, color: Colors.white70),
                              const SizedBox(height: 4),
                              Text(barItems[i].$2,
                                  style: TextStyle(
                                      color: i == index ? Colors.white : Colors.white70)),
                              const SizedBox(height: 8),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ]);
              },
            );
          }),
        ),
      );
}

class NotchPainter extends CustomPainter {
  final double x;
  const NotchPainter(this.x);

  @override
  void paint(Canvas canvas, Size size) {
    const top = 28.0;
    final path = Path()
      ..moveTo(0, top)
      ..lineTo(x - 56, top)
      ..cubicTo(x - 32, top, x - 36, top + 36, x, top + 36)
      ..cubicTo(x + 36, top + 36, x + 32, top, x + 56, top)
      ..lineTo(size.width, top)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = barColor);
  }

  @override
  bool shouldRepaint(NotchPainter old) => old.x != x;
}

// العطور اللي زيتها قرب يخلص (أقل من 100 جم)
List<String> get lowOil => [
      for (final e in ((store.value?['oil'] ?? {}) as Map).entries)
        if (e.value < 100) e.key as String
    ];

class SideMenu extends StatefulWidget {
  final int tab;
  final void Function(int) onTab;
  const SideMenu({super.key, required this.tab, required this.onTab});
  @override
  State<SideMenu> createState() => _SideMenuState();
}

class _SideMenuState extends State<SideMenu> {
  Map<String, dynamic> get meta => supa.auth.currentUser?.userMetadata ?? {};
  String get email => supa.auth.currentUser?.email ?? '';

  Future<void> changePhoto() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 300, imageQuality: 70);
      if (file == null) return;
      final path = 'avatar-${DateTime.now().microsecondsSinceEpoch}.jpg';
      await supa.storage.from('perfumes').uploadBinary(path, await file.readAsBytes(),
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      final url = supa.storage.from('perfumes').getPublicUrl(path);
      await supa.auth.updateUser(UserAttributes(data: {'avatar': url}));
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) toast(context, 'مقدرتش أغير الصورة');
    }
  }

  Future<void> changeName() async {
    final r = await ask(context, 'اسمك', ['الاسم']);
    if (r == null || r[0].isEmpty) return;
    try {
      await supa.auth.updateUser(UserAttributes(data: {'name': r[0]}));
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) toast(context, 'مقدرتش أغير الاسم');
    }
  }

  Widget item(IconData icon, String label, VoidCallback onTap,
          {bool selected = false, int badge = 0}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Material(
          color: selected ? Colors.white24 : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            iconColor: Colors.white,
            textColor: Colors.white,
            leading: Icon(icon),
            title: Text(label, style: const TextStyle(fontSize: 17)),
            trailing: badge > 0 ? Badge(label: Text('$badge')) : null,
            onTap: onTap,
          ),
        ),
      );

  // صفحة جوه التطبيق
  Widget tabItem(IconData icon, String label, int i) => item(icon, label, () {
        Navigator.pop(context);
        widget.onTab(i);
      }, selected: widget.tab == i);

  void open(Widget page) {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final String? avatar = meta['avatar'];
    return Drawer(
      backgroundColor: barColor,
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Image.asset('assets/logo.png', width: 120, height: 120),
            ),
          ),
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: [
              tabItem(Icons.storefront_outlined, 'متجر', 0),
              tabItem(Icons.payments_outlined, 'مصاريف', 2),
              tabItem(Icons.inventory_2_outlined, 'المخزون', 1),
              item(Icons.shopping_cart_outlined, 'المشتريات', () => open(const PurchasesPage())),
              item(Icons.receipt_long_outlined, 'المبيعات', () => open(const SalesPage())),
              item(Icons.point_of_sale_outlined, 'Sales', () => open(const SalesPeoplePage())),
              item(Icons.how_to_reg_outlined, 'الحضور', () => open(const AttendancePage())),
              item(Icons.assessment_outlined, 'التقرير الشامل', () => open(const ReportPage())),
              const Divider(color: Colors.white24),
              item(Icons.notifications_outlined, 'التنبيهات', () => open(const AlertsPage()),
                  badge: alertsOn ? lowOil.length : 0),
              if (isAdmin)
                item(Icons.groups_outlined, 'فريقي', () => open(const UsersPage())),
              item(Icons.system_update, 'تحديث التطبيق', () => checkUpdate(context)),
              item(Icons.settings_outlined, 'الإعدادات', () => open(const SettingsPage())),
            ]),
          ),
          const Divider(color: Colors.white24, height: 1),
          ListTile(
            contentPadding: const EdgeInsets.all(12),
            textColor: Colors.white,
            leading: GestureDetector(
              onTap: changePhoto,
              child: CircleAvatar(
                radius: 26,
                backgroundImage: avatar == null ? null : NetworkImage(avatar),
                child: avatar == null ? const Icon(Icons.add_a_photo_outlined) : null,
              ),
            ),
            title: Text(meta['name'] ?? email.split('@').first,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(userName(email), style: const TextStyle(color: Colors.white60)),
            onTap: changeName,
          ),
        ]),
      ),
    );
  }
}

class AlertsPage extends StatelessWidget {
  const AlertsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'التنبيهات'),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (_, __, ___) => ListView(padding: const EdgeInsets.all(16), children: [
            if (lowOil.isEmpty) const Text('مفيش تنبيهات'),
            for (final n in lowOil)
              ListTile(
                leading: const Icon(Icons.warning_amber, color: Colors.orange),
                title: Text(n),
                subtitle: Text('الزيت قرب يخلص: ${oilOf(n)} جم'),
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => MonthPage(n))),
              ),
          ]),
        ),
      );
}

bool get isAdmin => supa.auth.currentUser?.appMetadata['role'] == 'admin';
String userName(String email) => email.replaceAll('@perfume.app', '');

bool get alertsOn => supa.auth.currentUser?.userMetadata?['alerts'] != false;

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool busy = false;

  Map<String, dynamic> get meta => supa.auth.currentUser?.userMetadata ?? {};
  String get email => supa.auth.currentUser?.email ?? '';
  String get name => meta['name'] ?? email.split('@').first;

  Future<void> attempt(Future<void> Function() action, [String? done]) async {
    setState(() => busy = true);
    try {
      await action();
      if (done != null && mounted) toast(context, done);
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'العملية ما تمتش، حاول تاني');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> setMeta(Map<String, dynamic> data) =>
      attempt(() => supa.auth.updateUser(UserAttributes(data: data)));

  Future<void> changePhoto() => attempt(() async {
        final file = await ImagePicker()
            .pickImage(source: ImageSource.gallery, maxWidth: 300, imageQuality: 70);
        if (file == null) return;
        final path = 'avatar-${DateTime.now().microsecondsSinceEpoch}.jpg';
        await supa.storage.from('perfumes').uploadBinary(path, await file.readAsBytes(),
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
        final url = supa.storage.from('perfumes').getPublicUrl(path);
        await supa.auth.updateUser(UserAttributes(data: {'avatar': url}));
      });

  Future<void> changeName() async {
    final r = await ask(context, 'اسمك', ['الاسم']);
    if (r != null && r[0].isNotEmpty) await setMeta({'name': r[0]});
  }

  // تعديل أسماء الأقسام: الزيوت / تونة / جيفت
  Future<void> changeCatNames() async {
    final r = await ask(context, 'أسماء الأقسام',
        [for (final id in catIds) catName(id)]);
    if (r == null || !mounted) return;
    final names = {
      for (var i = 0; i < catIds.length; i++)
        catIds[i]: r[i].trim().isEmpty ? catDefaults[catIds[i]]! : r[i].trim()
    };
    await attempt(() async {
      await supa.auth.updateUser(UserAttributes(data: {'cat_names': names}));
      catNames.value = readCatNames();
    }, 'اتحفظت أسماء الأقسام');
  }

  Future<void> changePassword() async {
    final r = await ask(context, 'تغيير الباسورد', ['الباسورد الجديد', 'اكتبه تاني']);
    if (r == null || !mounted) return;
    if (r[0].length < 8) return toast(context, 'الباسورد 8 حروف على الأقل');
    if (r[0] != r[1]) return toast(context, 'الباسوردين مش زي بعض');
    await attempt(() => supa.auth.updateUser(UserAttributes(password: r[0])),
        'تم تغيير الباسورد');
  }

  Future<bool> sure(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(content: Text(text), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('أيوه')),
        ]),
      ) ??
      false;

  static const warning =
      'كل البيانات الحالية هتتستبدل ببيانات النسخة. متأكد؟';

  Future<void> download() => attempt(() async {
        final data = await supa.rpc('backup_data');
        final day = DateTime.now().toString().substring(0, 10);
        final path = await FilePicker.platform.saveFile(
            fileName: 'perfume-backup-$day.json',
            bytes: utf8.encode(jsonEncode(data)));
        if (path != null && mounted) toast(context, 'تم حفظ النسخة');
      });

  Future<void> restoreFile() => attempt(() async {
        final picked = await FilePicker.platform.pickFiles(withData: true);
        final bytes = picked?.files.single.bytes;
        if (bytes == null) return;
        final Map<String, dynamic> data;
        try {
          data = Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
        } catch (_) {
          if (mounted) toast(context, 'ده مش ملف نسخة احتياطية');
          return;
        }
        if (!await sure(warning)) return;
        await supa.rpc('restore_data', params: {'p': data});
        await reload();
        if (mounted) toast(context, 'تم الاسترجاع');
      });

  Future<void> restoreAuto() => attempt(() async {
        final list = await supa.rpc('auto_backups') as List;
        if (!mounted) return;
        if (list.isEmpty) return toast(context, 'لسه مفيش نسخ تلقائية');
        final id = await showDialog<int>(
          context: context,
          builder: (c) => SimpleDialog(title: const Text('اختار النسخة'), children: [
            for (final b in list)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(c, b['id'] as int),
                  child: Text(when(b['at']))),
          ]),
        );
        if (id == null || !await sure(warning)) return;
        await supa.rpc('restore_auto', params: {'p_id': id});
        await reload();
        if (mounted) toast(context, 'تم الاسترجاع');
      });

  Widget row(IconData icon, String title,
          {String? sub, VoidCallback? onTap, bool red = false}) =>
      ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
              color: red ? const Color(0xFFFFEBEE) : const Color(0xFFF2E9FF),
              borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: red ? Colors.red : const Color(0xFF6A2FC8)),
        ),
        title: Text(title,
            style: TextStyle(fontWeight: FontWeight.bold, color: red ? Colors.red : null)),
        subtitle: sub == null ? null : Text(sub),
        trailing: onTap == null || red ? null : const Icon(Icons.chevron_right),
        onTap: busy ? null : onTap,
      );

  @override
  Widget build(BuildContext context) {
    final String? avatar = meta['avatar'];
    return Scaffold(
      appBar: pageBar(context, 'الإعدادات', busy: busy),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          margin: EdgeInsets.zero,
          color: Colors.white,
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: CircleAvatar(
              radius: 28,
              backgroundImage: avatar == null ? null : NetworkImage(avatar),
              child: avatar == null ? const Icon(Icons.person) : null,
            ),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(userName(email)),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          margin: EdgeInsets.zero,
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
          row(Icons.camera_alt_outlined, 'صورتك الشخصية',
              sub: 'دوس عشان تغيرها', onTap: changePhoto),
          if (avatar != null)
            row(Icons.delete_outline, 'شيل الصورة',
                red: true, onTap: () => setMeta({'avatar': null})),
          row(Icons.person_outline, 'اسمك', sub: name, onTap: changeName),
          row(Icons.category_outlined, 'أسماء الأقسام',
              sub: catIds.map(catName).join(' · '), onTap: changeCatNames),
          row(Icons.mail_outline, email.endsWith('@perfume.app') ? 'اليوزر' : 'الإيميل',
              sub: userName(email)),
          if (isAdmin)
            row(Icons.group_outlined, 'المستخدمين',
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const UsersPage()))),
        if (isAdmin) ...[
            row(Icons.upload, 'استرجاع من نسخة', onTap: restoreFile),
            row(Icons.history, 'استرجاع النسخة التلقائية', onTap: restoreAuto),
            row(Icons.backup_table_outlined, 'النسخ الاحتياطية', sub: 'استرجاع من غير حذف',
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const BackupsPage()))),
        ],
          row(Icons.lock_reset, 'تغيير الباسورد', onTap: changePassword),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_outlined, color: Color(0xFF6A2FC8)),
            title: const Text('التنبيهات', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('عداد الزيت اللي قرب يخلص'),
            value: alertsOn,
            onChanged: busy ? null : (v) => setMeta({'alerts': v}),
          ),
          row(Icons.system_update, 'تحديث التطبيق',
              sub: 'النسخة $buildNumber', onTap: () => checkUpdate(context)),
          if (isAdmin)
            row(Icons.backup_outlined, 'نسخة احتياطي', sub: 'تنزيل نسخة كاملة', onTap: download),
          row(Icons.logout, 'تسجيل خروج', red: true, onTap: () {
            Navigator.pop(context);
            store.value = null;
            supa.auth.signOut();
          }),
          ]),
        ),
      ]),
    );
  }
}

class UsersPage extends StatefulWidget {
  const UsersPage({super.key});
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final name = TextEditingController();
  final password = TextEditingController();
  List users = [];
  bool busy = true;

  @override
  void initState() {
    super.initState();
    call({'action': 'list'});
  }

  // كل عمليات المستخدمين بتتنفذ على السيرفر وبيتأكد إن اللي طالبها مدير
  Future<bool> call(Map<String, dynamic> body) async {
    setState(() => busy = true);
    var ok = false;
    try {
      await supa.functions.invoke('users', body: body);
      ok = true;
      final r = await supa.functions.invoke('users', body: {'action': 'list'});
      users = r.data['users'] as List;
    } on FunctionException catch (e) {
      final d = e.details;
      if (mounted) toast(context, d is Map ? '${d['error'] ?? d}' : 'حصل خطأ');
    } catch (_) {
      if (mounted) toast(context, 'مشكلة في الاتصال');
    }
    if (mounted) setState(() => busy = false);
    return ok;
  }

  Future<void> add() async {
    final ok = await call(
        {'action': 'create', 'username': name.text.trim(), 'password': password.text});
    if (!ok || !mounted) return;
    name.clear();
    password.clear();
    toast(context, 'تم إضافة المستخدم');
  }

  Future<void> remove(Map u) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(content: Text('حذف ${u['name']}؟'), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لا')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
      ]),
    );
    if (yes == true) await call({'action': 'delete', 'id': u['id']});
  }

  Future<void> setActive(Map u, bool active) =>
      call({'action': 'setActive', 'id': u['id'], 'active': active});

  Future<void> changePassword(Map u) async {
    final r = await ask(context, 'باسورد ${u['name']}', ['الباسورد الجديد', 'اكتبه تاني']);
    if (r == null || !mounted) return;
    if (r[0].length < 8) return toast(context, 'الباسورد 8 حروف على الأقل');
    if (r[0] != r[1]) return toast(context, 'الباسوردين مش زي بعض');
    final ok = await call({'action': 'setPassword', 'id': u['id'], 'password': r[0]});
    if (ok && mounted) toast(context, 'تم تغيير الباسورد');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, 'المستخدمين'),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (busy) const LinearProgressIndicator(),
          TextField(
            controller: name,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'يوزر المستخدم الجديد (إنجليزي)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'الباسورد (8 حروف على الأقل)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: busy ? null : add,
            child: const Text('إضافة مستخدم'),
          ),
          const SizedBox(height: 24),
          Text('كل الحسابات (${users.length})',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final u in users)
            ListTile(
              title: Text(u['name']),
              subtitle: Text(
                  '${u['role'] == 'admin' ? 'مدير' : 'موظف'} · '
                  '${u['active'] == false ? 'موقوف' : 'فعال'} · '
                  '${when(u['created']).substring(0, 10)}'),
              trailing: u['role'] == 'admin'
                  ? const Text('محمي')
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(
                        value: u['active'] != false,
                        onChanged: busy ? null : (v) => setActive(u, v),
                      ),
                      IconButton(
                        tooltip: 'تغيير الباسورد',
                        onPressed: busy ? null : () => changePassword(u),
                        icon: const Icon(Icons.lock_reset),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        onPressed: busy ? null : () => remove(u),
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                      ),
                    ]),
            ),
        ]),
      );
}

// صفحة 1: أسماء العطور
// إضافة زيت جديد: اسم، وبعدين شاشة الصورة والأسعار
Future<void> addPerfume(BuildContext context) async {
  final r = await ask(context, 'إضافة زيت', ['اسم الزيت']);
  if (r == null || r[0].isEmpty || !context.mounted) return;
  final ok = await send(context, () => supa.from('names').upsert({'name': r[0]}));
  if (ok && context.mounted) {
    await showDialog(context: context, builder: (_) => EditDialog(r[0]));
  }
}

class NamesPage extends StatefulWidget {
  const NamesPage({super.key});
  @override
  State<NamesPage> createState() => _NamesPageState();
}

const wine = Color(0xFF25134D);
const cream = Color(0xFFF6F3FC);
const categories = ['حريمي', 'رجالي', 'للجنسين'];

String catOf(String n) => (store.value?['info'] ?? {})[n]?['cat'] ?? 'للجنسين';
bool favOf(String n) => (store.value?['info'] ?? {})[n]?['fav'] == true;
String? imageOf(String n) => (store.value?['images'] ?? {})[n];

// صورة العطر كاملة من غير قص، ولو ما حملتش بتظهر أيقونة
Widget perfumePhoto(String n) {
  const missing = Center(child: Icon(Icons.image_not_supported_outlined, color: Colors.black26));
  final url = imageOf(n);
  if (url == null) return missing;
  return Image.network(url,
      fit: BoxFit.contain, cacheWidth: 600, errorBuilder: (_, __, ___) => missing);
}

class _NamesPageState extends State<NamesPage> {
  String query = '';
  String filter = 'الكل';

  Future<void> add() => addPerfume(context);

  Widget card(String n) {
    final prices = [
      for (final size in sizes)
        if (productOf(n, size) != null) productOf(n, size)!['price'] as num
    ];
    final fav = favOf(n);

    Widget round(IconData icon, VoidCallback onTap) => Material(
          color: Colors.white,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(7), child: Icon(icon, size: 18, color: purple)),
          ),
        );

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: hairline)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => SalePage(n))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              Padding(padding: const EdgeInsets.all(8), child: perfumePhoto(n)),
              PositionedDirectional(
                top: 8,
                end: 8,
                child: round(
                    fav ? Icons.favorite : Icons.favorite_border,
                    () => send(context,
                        () => supa.from('names').upsert({'name': n, 'fav': !fav}))),
              ),
              PositionedDirectional(
                top: 8,
                start: 8,
                child: round(Icons.edit_outlined,
                    () => showDialog(context: context, builder: (_) => EditDialog(n))),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(prices.isEmpty ? 'حدد السعر' : money(prices.first),
                  style: TextStyle(
                      fontSize: prices.isEmpty ? 13 : 16,
                      fontWeight: FontWeight.bold,
                      color: prices.isEmpty ? Colors.black45 : purple)),
            ]),
          ),
        ]),
      ),
    );
  }

  // شريط الأقسام: الزيوت / تونة / جيفت
  Widget catChips() => ValueListenableBuilder<Map<String, String>>(
        valueListenable: catNames,
        builder: (_, __, ___) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in catIds)
          ChoiceChip(
            label: Text(catName(c), style: const TextStyle(fontWeight: FontWeight.w700)),
            selected: storeCat.value == c,
            selectedColor: purple,
            labelStyle: TextStyle(color: storeCat.value == c ? Colors.white : Colors.black87),
            onSelected: (_) => setState(() => storeCat.value = c),
          ),
      ]),
      );

  static const purple = Color(0xFF6A2FC8);
  static const lilac = Color(0xFFF2E9FF);
  static const night = Color(0xFF0B0720);

  Widget circle(String label, IconData icon) => InkWell(
        onTap: () => setState(() => filter = label),
        child: Column(children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: filter == label ? purple : lilac,
            child: Icon(icon, color: filter == label ? Colors.white : night),
          ),
          const SizedBox(height: 6),
          Text(label),
        ]),
      );

  Widget heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
        child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  // الأكثر مبيعاً حسب مبيعات الفترة الحالية
  List<String> bestSellers(List<String> names) {
    final count = <String, num>{};
    for (final x in store.value?['sales'] ?? []) {
      final base = '${x['name']}'.replaceFirst(RegExp(r' \d+ مل$'), '');
      count[base] = (count[base] ?? 0) + (x['qty'] ?? 1);
    }
    final list = [...names.where(count.containsKey)]..sort((a, b) => (count[b] ?? 0).compareTo(count[a] ?? 0));
    return list.take(8).toList();
  }

  Widget banner(String n) => Container(
        height: 180,
        padding: const EdgeInsetsDirectional.fromSTEB(18, 16, 8, 16),
        decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [lilac, Color(0xFFD1B8FF)]),
            borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('الأكثر طلباً', style: TextStyle(color: purple)),
                const Text('عطور أنيقة\nلكل مزاج',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: night),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => SalePage(n))),
                  child: const Text('تسوق الآن'),
                ),
              ]),
            ),
          ),
          Container(
              width: 130,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: perfumePhoto(n)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    // يظهر أي عطر ليه صورة، أو متسجل في قايمة العطور (زي المضاف من المشتريات)
    final added = {for (final n in store.value?['names'] ?? []) n as String};
    final shown = perfumes
        .where((n) =>
            (imageOf(n) != null || added.contains(n)) &&
            n.toLowerCase().contains(query.toLowerCase()) &&
            (filter == 'الكل' || (filter == 'المفضلة' ? favOf(n) : catOf(n) == filter)))
        .toList();
    final best = bestSellers(shown);
    final cat = storeCat.value;
    final isOil = cat == 'oil';
    final items = isOil ? <Map<String, dynamic>>[] : storeRows(storeTables[cat]!);
    return ColoredBox(
      color: pageBg,
      child: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverList.list(children: [
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: InputDecoration(
                hintText: 'ابحث عن عطر أو ماركة',
                prefixIcon: const Icon(Icons.search),
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: 12),
            heading('الأقسام'),
            catChips(),
          ]),
        ),
        if (isOil && shown.isEmpty)
          SliverToBoxAdapter(
              child: emptyNote(
                icon: Icons.inventory_2_outlined,
                text: 'مفيش عطور لسه',
                hint: 'ضيف أول زيت من زرار الإضافة تحت، وبعدين يظهر هنا.',
                button: 'روح للمشتريات',
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const PurchasesPage())),
              )),
        if (!isOil && items.isEmpty)
          SliverToBoxAdapter(
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                      child: Text('مفيش ${catName(cat)} لسه، ضيف أول واحد من زرار الإضافة تحت',
                          style: const TextStyle(color: Colors.black54))))),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: .68),
            itemCount: isOil ? shown.length : items.length,
            itemBuilder: (_, i) =>
                isOil ? card(shown[i]) : storeCard(context, storeTables[cat]!, items[i]),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 100)),
      ]),
    );
  }
}

// تعديل الاسم والأسعار والصورة
class EditDialog extends StatefulWidget {
  final String base;
  const EditDialog(this.base, {super.key});
  @override
  State<EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<EditDialog> {
  late final name = TextEditingController(text: widget.base);
  late final prices = {
    for (final size in sizes)
      size: TextEditingController(text: '${productOf(widget.base, size)?['price'] ?? ''}')
  };
  Uint8List? picked;
  bool busy = false;
  late String cat = catOf(widget.base);

  Future<void> pick() async {
    final file = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 70);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (mounted) setState(() => picked = bytes);
  }

  Future<void> save() async {
    final newName = name.text.trim();
    if (newName.isEmpty) return toast(context, 'اكتب الاسم');
    final values = <int, num>{};
    for (final size in sizes) {
      final text = prices[size]!.text.trim();
      if (text.isEmpty) continue;
      final v = num.tryParse(text);
      if (v == null || v <= 0) return toast(context, 'السعر غير صحيح');
      values[size] = v;
    }
    setState(() => busy = true);
    final ok = await send(context, () async {
      final old = <int, Map?>{for (final size in sizes) size: productOf(widget.base, size)};
      if (newName != widget.base) {
        await supa.rpc('rename_perfume', params: {'p_old': widget.base, 'p_new': newName});
      }
      await supa.from('names').upsert({'name': newName, 'cat': cat});
      for (final e in values.entries) {
        final p = old[e.key];
        if (p == null) {
          await supa.from('products').insert({
            'name': '$newName ${e.key} مل',
            'base': newName,
            'size': e.key,
            'price': e.value,
          });
        } else if (p['price'] != e.value) {
          await supa.from('products').update({'price': e.value}).eq('id', p['id']);
        }
      }
      if (picked != null) {
        final path = '${DateTime.now().microsecondsSinceEpoch}.jpg';
        await supa.storage.from('perfumes').uploadBinary(path, picked!,
            fileOptions: const FileOptions(contentType: 'image/jpeg'));
        final url = supa.storage.from('perfumes').getPublicUrl(path);
        await supa.from('names').upsert({'name': newName, 'image': url});
      }
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('تعديل العطر'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
            for (final size in sizes)
              TextField(
                controller: prices[size],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'سعر $size ml'),
              ),
            const SizedBox(height: 12),
            Wrap(spacing: 6, children: [
              for (final c in categories)
                ChoiceChip(
                    label: Text(c),
                    selected: cat == c,
                    onSelected: (_) => setState(() => cat = c)),
            ]),
            OutlinedButton.icon(
              onPressed: pick,
              icon: const Icon(Icons.image),
              label: Text(picked == null ? 'اختار صورة' : 'تم اختيار الصورة'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(onPressed: busy ? null : save, child: const Text('حفظ')),
        ],
      );
}

// زرار البيع السريع: اختار العطر وتدخل على صفحة البيع
Future<void> quickSale(BuildContext context) async {
  final name = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => const PerfumePicker(),
  );
  if (name == null || !context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => SalePage(name)));
}

class PerfumePicker extends StatefulWidget {
  const PerfumePicker({super.key});
  @override
  State<PerfumePicker> createState() => _PerfumePickerState();
}

class _PerfumePickerState extends State<PerfumePicker> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final list =
        perfumes.where((n) => n.toLowerCase().contains(query.toLowerCase())).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .6,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => query = v),
              decoration: const InputDecoration(
                  hintText: 'ابحث عن العطر اللي هتبيعه', prefixIcon: Icon(Icons.search)),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (_, i) => ListTile(
                leading: SizedBox(width: 44, height: 44, child: perfumePhoto(list[i])),
                title: Text(list[i]),
                onTap: () => Navigator.pop(context, list[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// صفحة 2: البيع
class SalePage extends StatefulWidget {
  final String base;
  const SalePage(this.base, {super.key});
  @override
  State<SalePage> createState() => _SalePageState();
}

class _SalePageState extends State<SalePage> {
  // كل حجم ليه عدده (بيبدأ من صفر) وسعره ونسبة زيته، للفاتورة دي بس
  final count = <int, int>{for (final s in sizes) s: 0};
  late final price = {
    for (final s in sizes)
      s: TextEditingController(
          text: productOf(widget.base, s) == null
              ? ''
              : trim(productOf(widget.base, s)!['price'] as num))
  };
  late final oil = {
    for (final s in sizes)
      // نفس معادلة الخصم اللي في دالة sell على السيرفر
      s: TextEditingController(
          text: trim((productOf(widget.base, s)?['g'] ?? s * 2 / 5) as num))
  };

  @override
  void dispose() {
    for (final c in [...price.values, ...oil.values]) {
      c.dispose();
    }
    super.dispose();
  }

  int get bottles => count.values.fold(0, (a, v) => a + v);

  num get total =>
      sizes.fold<num>(0, (a, s) => a + count[s]! * (parseNum(price[s]!.text) ?? 0));

  // بتتضاف للسلة، والبيع بيتم من هناك
  Future<void> add() async {
    final lines = <CartLine>[];
    for (final s in sizes) {
      if (count[s]! == 0) continue;
      final v = parseNum(price[s]!.text), g = parseNum(oil[s]!.text);
      if (v == null || v <= 0) return toast(context, 'اكتب سعر $s مل');
      if (g == null || g <= 0) return toast(context, 'اكتب نسبة الزيت لحجم $s مل');
      lines.add(CartLine(widget.base, s, count[s]!, round2(v), g));
    }
    await addToCart(lines);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    toast(context, 'اتضافت للسلة');
    Navigator.pop(context);
  }

  Widget step(IconData icon, VoidCallback? onTap) => IconButton.filledTonal(
      onPressed: onTap, icon: Icon(icon, color: purple));

  Widget numberField(String label, String suffix, TextEditingController c) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
              labelText: label,
              suffixText: suffix,
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
        ),
      );

  // الحجم على اليمين، وجنبه العدد، وتحته السعر ونسبة الزيت
  Widget sizeRow(int s) {
    final q = count[s]!;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: q > 0 ? lilac : Colors.white,
          border: Border.all(color: q > 0 ? purple : hairline, width: q > 0 ? 1.5 : 1),
          borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        Row(children: [
          Text('$s ML',
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const Spacer(),
          step(Icons.remove, q == 0 ? null : () => setState(() => count[s] = q - 1)),
          SizedBox(
            width: 44,
            child: Text('$q',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: q > 0 ? purple : Colors.black45)),
          ),
          step(Icons.add, () => setState(() => count[s] = q + 1)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          numberField('سعر العبوة', 'ج.م', price[s]!),
          const SizedBox(width: 10),
          numberField('نسبة الزيت', 'ML', oil[s]!),
        ]),
      ]),
    );
  }

  Widget title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, _, __) {
          final n = widget.base;
          final fav = favOf(n);
          return Scaffold(
            appBar: pageBar(context, 'البيع', actions: [
              const CartButton(),
              IconButton(
                  onPressed: () => send(
                      context, () => supa.from('names').upsert({'name': n, 'fav': !fav})),
                  icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: purple)),
            ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Center(
                child: Container(
                  width: 150,
                  height: 170,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: lilac, width: 2)),
                  child: perfumePhoto(n),
                ),
              ),
              const SizedBox(height: 12),
              Text(n,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              title('حجم العبوة والعدد'),
              for (final s in sizes) sizeRow(s),
            ]),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                  onPressed: bottles == 0 ? null : add,
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(
                      bottles == 0 ? 'اختار العدد' : 'إضافة للسلة · ${money(total)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          );
        },
      );
}

// صفحة 3: المصاريف
const payImages = {
  'كاش': 'assets/cash.png',
  'فيزا': 'assets/visa.png',
  'فودافون كاش': 'assets/vodafone.png',
};
const months = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];
const plus = Color(0xFF1B8A4B);
const minus = Color(0xFFC62828);

String dayKey(DateTime d) => d.toString().substring(0, 10);

// كل حركات الخزنة من يوم لحد يوم (الأحدث الأول)
List<Map> moves(String from, String to) {
  final list = <Map>[
    for (final e in (store.value?['ledger'] ?? []) as List)
      if ('${e['date']}'.substring(0, 10).compareTo(from) >= 0 &&
          '${e['date']}'.substring(0, 10).compareTo(to) <= 0)
        e as Map
  ];
  return list.reversed.toList();
}

// الأشخاص اللي بيتسجلوا كسند للمصاريف: من جدول people (المفتاح ثابت، والاسم والصورة بيتعدلوا)
const defaultPeople = ['هشام', 'يوسف', 'اسلام'];

List<Map> peopleList() {
  final list = [for (final p in (store.value?['people'] ?? []) as List) p as Map];
  if (list.isEmpty) {
    return [for (final k in defaultPeople) {'key': k, 'label': k, 'photo': null}];
  }
  return list;
}

String labelOf(String key) {
  for (final p in peopleList()) {
    if (p['key'] == key) return '${p['label']}';
  }
  return key;
}

// دايرة الشخص: صورته لو اتحطت، وإلا أول حرف من اسمه
Widget avatarOf(Map p, {double radius = 30}) {
  final photo = p['photo'];
  final label = '${p['label']}';
  return CircleAvatar(
    radius: radius,
    backgroundColor: lilac,
    backgroundImage: photo == null ? null : NetworkImage('$photo'),
    child: photo == null
        ? Text(label.isEmpty ? '?' : label.substring(0, 1),
            style: cairo(radius * 0.73, FontWeight.w900, const Color(0xFF6A2FC8)))
        : null,
  );
}

// شخصية في صفحة المصاريف: الدايرة والاسم تحتها. الضغط بيفتح كل حركاته
Widget personTile(BuildContext context, Map p) => InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => PersonPage('${p['key']}'))),
      child: Column(children: [
        avatarOf(p),
        const SizedBox(height: 6),
        Text('${p['label']}', style: cairo(14, FontWeight.w800)),
      ]),
    );

// تعديل الاسم والصورة للشخص (المفتاح بيفضل زي ما هو عشان الحركات القديمة تفضل مربوطة)
Future<void> editPerson(BuildContext context, String key) async {
  final current = peopleList().firstWhere((p) => p['key'] == key,
      orElse: () => {'key': key, 'label': key, 'photo': null});
  final nameC = TextEditingController(text: '${current['label']}');
  String? photo = current['photo'] as String?;
  final saved = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) => AlertDialog(
        title: Text('تعديل الشخص', style: cairo(18, FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            onTap: () async {
              final file = await ImagePicker()
                  .pickImage(source: ImageSource.gallery, maxWidth: 300, imageQuality: 70);
              if (file == null) return;
              // اسم الملف لازم يبقى إنجليزي: الاسم العربي في المسار بيرفضه التخزين
              final path = 'people/${DateTime.now().microsecondsSinceEpoch}.jpg';
              try {
                await supa.storage.from('perfumes').uploadBinary(path, await file.readAsBytes(),
                    fileOptions: const FileOptions(contentType: 'image/jpeg'));
                setD(() => photo = supa.storage.from('perfumes').getPublicUrl(path));
              } catch (e) {
                toast(context, 'مقدرش أرفع الصورة، جرب تاني');
              }
            },
            child: avatarOf({'label': nameC.text, 'photo': photo}, radius: 40),
          ),
          const SizedBox(height: 4),
          Text('دوس على الصورة عشان تغيرها',
              style: cairo(12, FontWeight.w600, Colors.black54)),
          const SizedBox(height: 12),
          TextField(
            controller: nameC,
            decoration: const InputDecoration(labelText: 'الاسم', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  final label = nameC.text.trim();
  if (label.isEmpty) return toast(context, 'اكتب الاسم');
  final ok = await send(context,
      () => supa.from('people').upsert({'key': key, 'label': label, 'photo': photo}));
  if (ok && context.mounted) toast(context, 'اتحفظ التعديل');
}

// كل الحركات اللي نزلت على الشخص (من غير فلتر تاريخ)
class PersonPage extends StatefulWidget {
  final String personKey;
  const PersonPage(this.personKey, {super.key});

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  // null = كل الحركات، ولو اتحدد مدى بيتعرض المدى ده بس
  DateTimeRange? range;

  String get personKey => widget.personKey;

  Future<void> pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1),
      initialDateRange: range ?? DateTimeRange(start: now, end: now),
      helpText: 'اختار الفترة',
    );
    if (picked == null || !mounted) return;
    setState(() => range = picked);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: store,
        builder: (context, _, __) {
          final name = labelOf(personKey);
          final r = range;
          final rows = [
            for (final e in r == null
                ? moves('0000-01-01', '9999-12-31')
                : moves(dayKey(r.start), dayKey(r.end)))
              if (e['by'] == personKey) e
          ];
          final num total = sum(rows.where((e) => (e['amount'] as num) < 0));
          return Scaffold(
            appBar: pageBar(context, name, actions: [
              IconButton(
                  tooltip: 'فترة',
                  onPressed: pickRange,
                  icon: const Icon(Icons.calendar_month_outlined)),
              IconButton(
                  tooltip: 'تعديل',
                  onPressed: () => editPerson(context, personKey),
                  icon: const Icon(Icons.edit_outlined)),
            ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration:
                    BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(20)),
                child: Column(children: [
                  avatarOf({'label': name, 'photo': peopleList().firstWhere((p) => p['key'] == personKey, orElse: () => {'photo': null})['photo']}, radius: 34),
                  const SizedBox(height: 10),
                  Text('إجمالي المصاريف على $name', style: cairo(14, FontWeight.w700)),
                  if (r != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('من ${dayKey(r.start)} لـ ${dayKey(r.end)}',
                          style: cairo(12, FontWeight.w600, Colors.black54)),
                    ),
                  const SizedBox(height: 4),
                  Text(money(-total), style: cairo(22, FontWeight.w900, minus)),
                  Text('${rows.length} حركة',
                      style: cairo(13, FontWeight.w600, Colors.black54)),
                ]),
              ),
              const SizedBox(height: 14),
              if (r != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() => range = null),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('إلغاء الفترة'),
                  ),
                ),
              if (rows.isEmpty) Text('مفيش حركات على $name ${r == null ? 'لسه' : 'في الفترة دي'}', style: cairo(14)),
              for (final e in rows) moveTile(e),
            ]),
          );
        },
      );
}

// مصروف متسجل باسم موظف، أو إلغاء لمصروف
bool isExpense(Map e) =>
    e['by'] != '' || ('${e['name']}'.startsWith('إلغاء ') && e['amount'] > 0);

String signed(num v) => '${v > 0 ? '+' : v < 0 ? '−' : ''}${money(v.abs())}';

Widget moveTile(Map e) {
  final num v = e['amount'];
  final color = v < 0 ? minus : plus;
  final time = '${e['date']}'.substring(11);
  final editable = v < 0 && e['by'] != '' && e['id'] != null;
  return Card(
    child: Builder(
      builder: (ctx) => ListTile(
        leading: Icon(v < 0 ? Icons.remove_circle : Icons.add_circle, color: color),
        title: Text('${e['name']}'),
        subtitle: Text(
            e['by'] == '' ? '$time · ${e['pay']}' : '$time · ${e['pay']} · ${e['by']}'),
        trailing: Text(signed(v),
            style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.bold)),
        // ضغطة مطولة بتفتح خيار التعديل، عشان الضغطة العادية ماتفتحش التعديل بالغلط
        onLongPress: editable
            ? () => showModalBottomSheet(
                  context: ctx,
                  showDragHandle: true,
                  backgroundColor: Colors.white,
                  builder: (sheet) => SafeArea(
                    child: ListTile(
                      leading: const Icon(Icons.edit_outlined, color: purple),
                      title: Text('تعديل', style: cairo(16, FontWeight.w700)),
                      subtitle: Text('${e['name']}', style: cairo(13, FontWeight.w500, Colors.black54)),
                      onTap: () {
                        Navigator.pop(sheet);
                        editExpense(ctx, e);
                      },
                    ),
                  ),
                )
            : null,
      ),
    ),
  );
}

// تعديل مصروف متسجل (لو كتبته غلط): بيفتح نفس شاشة المصروف متعبية بياناته
Future<void> editExpense(BuildContext context, Map e) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => ExpenseSheet(editOf: e),
  );
  if (saved == true && context.mounted) toast(context, 'تم تعديل المصروف');
}

Future<void> addExpense(BuildContext context) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => const ExpenseSheet(),
  );
  if (saved == true && context.mounted) toast(context, 'تم تسجيل المصروف');
}

class ExpenseSheet extends StatefulWidget {
  final String? presetName; // مثلاً "سلفة"
  final String? presetWho; // البايع اللي متحدد مسبقاً
  final Map? editOf; // المصروف اللي بيتعدل (من حركة الخزنة)
  const ExpenseSheet({super.key, this.presetName, this.presetWho, this.editOf});
  @override
  State<ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<ExpenseSheet> {
  final amount = TextEditingController();
  final item = TextEditingController();
  String? who; // السند: هشام أو يوسف أو اسلام

  @override
  void initState() {
    super.initState();
    if (widget.presetName != null) item.text = widget.presetName!;
    who = widget.presetWho;
    final ed = widget.editOf;
    if (ed != null) {
      item.text = '${ed['name']}';
      amount.text = trim((ed['amount'] as num).abs());
      who = '${ed['by']}';
      pay = '${ed['pay']}';
    }
  }
  String pay = pays.first;
  bool busy = false;
  String error = '';

  Future<void> save() async {
    final v = num.tryParse(amount.text.trim());
    final name = item.text.trim();
    if (v == null || v <= 0) return setState(() => error = 'اكتب القيمة صح');
    if (name.isEmpty) return setState(() => error = 'اكتب البند');
    if (who == null) return setState(() => error = 'اختار السند: هشام أو يوسف أو اسلام');
    setState(() {
      busy = true;
      error = '';
    });
    final ed = widget.editOf;
    if (ed != null) {
      // التعديل بيلغي الحركة القديمة ويسجل الجديدة، فلازم النت يكون شغال
      final ok = await send(context, () => supa.rpc('edit_expense', params: {
            'p_ledger_id': ed['id'],
            'p_name': name,
            'p_amount': v,
            'p_by': who,
            'p_pay': pay,
          }));
      if (ok && mounted) Navigator.pop(context, true);
      if (mounted) setState(() => busy = false);
      return;
    }
    final params = {'p_name': name, 'p_amount': v, 'p_by': who, 'p_pay': pay};
    try {
      await supa.rpc('add_expense', params: params);
      try {
        await reload();
      } catch (_) {}
      if (mounted) Navigator.pop(context, true);
      return;
    } on PostgrestException catch (e) {
      error = e.message;
    } catch (_) {
      // النت قاطع: بنحفظ المصروف على الجهاز، وهيتزامن لما النت يرجع
      await enqueue('add_expense', params);
      if (mounted) {
        toast(context, 'اتحفظ على الجهاز، هيتزامن لما النت يرجع');
        Navigator.pop(context, true);
      }
      return;
    }
    if (mounted) setState(() => busy = false);
  }

  InputDecoration field(String label, IconData icon, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: cairo(14, FontWeight.w600, Colors.black54),
        prefixIcon: Icon(icon, color: purple),
        filled: true,
        fillColor: pageBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  // زرار طريقة الدفع: أيقونة في دايرة، والمختار بيتملى بلون البنك
  Widget payTile(String m) {
    final selected = pay == m;
    final tint = payIcons[m]!.$2;
    return GestureDetector(
      onTap: () => setState(() => pay = m),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
            color: selected ? purple : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? purple : hairline, width: 1.5)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: selected ? Colors.white : lilac,
            child: payIcon(m, tint),
          ),
          const SizedBox(height: 6),
          FittedBox(
            child: Text(m,
                style: cairo(13, FontWeight.w700, selected ? Colors.white : Colors.black87)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                      color: minus.withAlpha(28), shape: BoxShape.circle),
                  child: const Icon(Icons.remove_circle_outline, color: minus),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(widget.editOf == null ? 'مصروف جديد' : 'تعديل المصروف',
                        style: cairo(20, FontWeight.w900)),
                    Text('هيتخصم من الخزنة', style: cairo(13, FontWeight.w500, Colors.black54)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              // القيمة في كارت كبير عشان تبان أول حاجة
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                    color: minus.withAlpha(16), borderRadius: BorderRadius.circular(24)),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: amount,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.center,
                      style: cairo(38, FontWeight.w900, minus),
                      decoration: InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: '0',
                        hintStyle: cairo(38, FontWeight.w900, minus.withAlpha(90)),
                      ),
                    ),
                  ),
                  Text('ج.م', style: cairo(18, FontWeight.w800, minus)),
                ]),
              ),
              const SizedBox(height: 18),
              Text('الدفع من', style: cairo(14, FontWeight.w700, Colors.black54)),
              const SizedBox(height: 8),
              Row(children: [
                for (final m in pays)
                  Expanded(child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: payTile(m),
                  )),
              ]),
              const SizedBox(height: 18),
              TextField(
                controller: item,
                decoration: field('البند', Icons.receipt_long_outlined),
              ),
              const SizedBox(height: 12),
              Text('السند', style: cairo(14, FontWeight.w700)),
              const SizedBox(height: 8),
              // السند إجباري: لازم تختار واحد من الثلاثة
              Row(children: [
                for (final p in [...peopleList(), {'key': 'اخري', 'label': 'اخري'}]) ...[
                  Expanded(
                    child: ChoiceChip(
                      label: SizedBox(
                          width: double.infinity,
                          child: Text('${p['label']}', textAlign: TextAlign.center, style: cairo(14, FontWeight.w700))),
                      selected: who == p['key'],
                      onSelected: (_) => setState(() {
                        who = '${p['key']}';
                        error = '';
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ]),
              if (error.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: minus.withAlpha(20), borderRadius: BorderRadius.circular(12)),
                  child: Text(error,
                      textAlign: TextAlign.center,
                      style: cairo(13, FontWeight.w700, minus)),
                ),
              const SizedBox(height: 20),
              SizedBox(
                height: 56,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: purple, shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18))),
                  onPressed: busy ? null : save,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(busy ? 'استنى...' : 'حفظ المصروف',
                      style: cairo(17, FontWeight.w800)),
                ),
              ),
            ]),
          ),
        ),
      );
}

class MoneyPage extends StatefulWidget {
  const MoneyPage({super.key});
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  // اليوم اللي بيتعرض حركته لوحده (من غير فلتر)
  DateTime day = DateTime.now();

  // تغيير الشهر: لو الشهر الحالي يرجع لليوم النهارده، غير كده لأول يوم فيه
  void moveMonth(int delta) => setState(() {
        month = DateTime(month.year, month.month + delta);
        final now = DateTime.now();
        day = month.year == now.year && month.month == now.month
            ? DateTime(now.year, now.month, now.day)
            : month;
      });

  // السهمين بيتنقلوا يوم بيوم، والشهر بيتحدد من اليوم اللي اختاره
  void moveDay(int delta) => setState(() {
        final now = DateTime.now();
        final next = DateTime(day.year, day.month, day.day + delta);
        if (next.isAfter(DateTime(now.year, now.month, now.day))) return;
        day = next;
        month = DateTime(day.year, day.month);
      });

  Future<void> pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      helpText: 'اختار يوم',
    );
    if (d == null || !mounted) return;
    setState(() {
      range = null;
      day = DateTime(d.year, d.month, d.day);
      month = DateTime(d.year, d.month);
    });
  }
  DateTimeRange? range; // فلتر من يوم لحد يوم

  Future<void> pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: range,
      helpText: 'من يوم لحد يوم',
    );
    if (r != null && mounted) setState(() => range = r);
  }

  Widget figure(String label, num value, [Color color = Colors.white]) => Expanded(
        child: Column(children: [
          Text(label, style: const TextStyle(color: Colors.white70)),
          FittedBox(
              child: Text(money(value),
                  style: TextStyle(
                      color: color, fontSize: 18, fontWeight: FontWeight.bold))),
        ]),
      );

  Widget summary(num sales, num spent) {
    final r = range;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(colors: [Color(0xFF9D71E8), Color(0xFF6A2FC8)])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton(
              onPressed: r != null
                  ? null
                  : () => moveDay(-1),
              icon: const Icon(Icons.arrow_back_ios, size: 18),
              color: Colors.white),
          Expanded(
            child: InkWell(
              onTap: r == null ? pickDay : null,
              child: Column(children: [
                Text(
                    r == null
                        ? '${day.day} ${months[day.month - 1]} ${day.year}'
                        : '${dayKey(r.start)}  ←  ${dayKey(r.end)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 17)),
                if (r == null)
                  Text('اضغط لاختيار يوم · ${dayKey(day)}',
                      style: const TextStyle(color: Colors.white60, fontSize: 11)),
              ]),
            ),
          ),
          IconButton(
              onPressed: r != null || !day.isBefore(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day))
                  ? null
                  : () => moveDay(1),
              icon: const Icon(Icons.arrow_forward_ios, size: 18),
              color: Colors.white),
        ]),
        const Text('إجمالي المصاريف', style: TextStyle(color: Colors.white70)),
        Text(money(spent),
            style: const TextStyle(
                color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: Colors.white.withAlpha(28), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            figure('المبيعات', sales),
            const Text('−', style: TextStyle(color: Colors.white, fontSize: 20)),
            figure('المصاريف', spent),
            const Text('=', style: TextStyle(color: Colors.white, fontSize: 20)),
            figure('الصافي', sales - spent, const Color(0xFF8CF0B4)),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white, foregroundColor: const Color(0xFF6A2FC8)),
                onPressed: () => addExpense(context),
                icon: const Icon(Icons.add),
                label: const FittedBox(child: Text('مصروف'))),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white.withAlpha(45)),
                onPressed: range == null ? pickRange : () => setState(() => range = null),
                icon: Icon(range == null ? Icons.filter_alt_outlined : Icons.close),
                label: FittedBox(child: Text(range == null ? 'فلتر' : 'إلغاء الفلتر'))),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white.withAlpha(45)),
                onPressed: () => shareDayReport(context, day),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const FittedBox(child: Text('تقرير PDF'))),
          ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white.withAlpha(45)),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const CashClosePage())),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('اقفل اليوم')),
        ),
      ]),
    );
  }

  Widget method(String m, num total) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(
                  builder: (_) => PayPage(m, range: range ?? DateTimeRange(start: day, end: day)))),
          child: Column(children: [
            Container(
              width: 72,
              height: 72,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: lilac, width: 2)),
              child: Image.asset(payImages[m]!),
            ),
            const SizedBox(height: 6),
            Text(m, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(signed(total),
                style: TextStyle(color: total < 0 ? minus : plus)),
          ]),
        ),
      );

  Widget miniStat(String label, String value, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
              color: lilac, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Icon(icon, size: 20, color: const Color(0xFF6A2FC8)),
            const SizedBox(height: 4),
            FittedBox(
                child: Text(value,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ]),
        ),
      );

  Widget title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    final r = range;
    final today = dayKey(DateTime.now());
    final isToday = dayKey(day) == today;
    // الفترة اللي الكارت بيحسبها: اليوم المختار، أو الفترة المفلترة
    final period = r == null
        ? moves(dayKey(day), dayKey(day))
        : moves(dayKey(r.start), dayKey(r.end));
    final out = period.where(isExpense).toList();
    final num spent = -sum(out);
    final num sales = sum(period.where((e) => !isExpense(e)));
    final shown = period;
    final shownOut = out;
    // القايمة بتتبع نفس الفلتر اللي فوق (اليوم المختار أو الفترة)
    final days = <String, List<Map>>{};
    for (final e in out) {
      days.putIfAbsent('${e['date']}'.substring(0, 10), () => []).add(e);
    }
    final num safe = sum((store.value?['ledger'] ?? []) as List);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 110), children: [
      summary(sales, spent),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        title(r == null ? (isToday ? 'حركة النهارده' : 'حركة ${dayKey(day)}') : 'حركة الفترة'),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('الخزنة: ${money(safe)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ]),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final m in pays) method(m, sum(shown.where((e) => e['pay'] == m))),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        for (final p in peopleList()) Expanded(child: personTile(context, p)),
      ]),
      title('المصاريف يوم بيوم'),
      if (days.isEmpty)
        emptyNote(
          icon: Icons.payments_outlined,
          text: 'مفيش مصاريف في الفترة دي',
          hint: 'لو طلعت فلوس من الخزنة، سجّلها هنا.',
          button: 'سحب / مصروف',
          onTap: () => addExpense(context),
        ),
      for (final d in days.entries)
        ExpansionTile(
          key: PageStorageKey(d.key),
          initiallyExpanded: d.key == today,
          title: Text(d.key == today ? 'النهارده' : d.key),
          trailing: Text(money(-sum(d.value)),
              style: const TextStyle(
                  color: minus, fontSize: 16, fontWeight: FontWeight.bold)),
          children: [for (final e in d.value) moveTile(e)],
        ),
    ]);
  }
}

// فواتير طريقة دفع واحدة: النهارده، أو الفترة اللي متفلترة
class PayPage extends StatefulWidget {
  final String pay;
  final DateTimeRange? range;
  const PayPage(this.pay, {super.key, this.range});
  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> {
  late DateTimeRange? range = widget.range;
  String get pay => widget.pay;

  DateTime get today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  // بداية كل فترة جاهزة (الأسبوع بيبدأ السبت)
  Map<String, DateTime> get presets => {
        'اليوم': today,
        'الأسبوع': DateTime(today.year, today.month, today.day - (today.weekday + 1) % 7),
        'الشهر': DateTime(today.year, today.month),
      };

  Future<void> pickRange() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: today,
      initialDateRange: range,
      helpText: 'من يوم لحد يوم',
    );
    if (r != null && mounted) setState(() => range = r);
  }

  Widget filters() {
    final from = dayKey(range?.start ?? today), to = dayKey(range?.end ?? today);
    return Row(children: [
      Expanded(
        child: Wrap(spacing: 8, children: [
          for (final e in presets.entries)
            ChoiceChip(
              label: Text(e.key),
              showCheckmark: false,
              selected: from == dayKey(e.value) && to == dayKey(today),
              onSelected: (_) =>
                  setState(() => range = DateTimeRange(start: e.value, end: today)),
            ),
        ]),
      ),
      IconButton.filledTonal(
          tooltip: 'اختار من التقويم',
          onPressed: pickRange,
          icon: const Icon(Icons.calendar_month)),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, pay),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (_, __, ___) {
            final now = DateTime.now();
            final list = moves(dayKey(range?.start ?? now), dayKey(range?.end ?? now))
                .where((e) => e['pay'] == pay)
                .toList();
            final num inn = sum(list.where((e) => e['amount'] > 0));
            final num out = sum(list.where((e) => e['amount'] < 0));
            Widget total(String label, num v, Color c) => Expanded(
                  child: Column(children: [
                    Text(label),
                    FittedBox(
                        child: Text(signed(v),
                            style: TextStyle(
                                color: c, fontSize: 18, fontWeight: FontWeight.bold))),
                  ]),
                );
            return ListView(padding: const EdgeInsets.all(16), children: [
              filters(),
              const SizedBox(height: 10),
              Text(
                  range == null
                      ? 'فواتير النهارده'
                      : dayKey(range!.start) == dayKey(range!.end)
                          ? dayKey(range!.start)
                          : '${dayKey(range!.start)}  ←  ${dayKey(range!.end)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 10),
              Row(children: [
                total('دخل', inn, plus),
                total('خصم', out, minus),
                total('الصافي', inn + out, inn + out < 0 ? minus : plus),
              ]),
              const Divider(height: 28),
              if (list.isEmpty)
                emptyNote(
                  icon: Icons.swap_vert,
                  text: 'مفيش حركات في الفترة دي',
                  hint: 'اختار يوم تاني من التقويم، أو سجّل بيع أو مصروف.',
                  button: 'رجوع للمصاريف',
                  onTap: () => Navigator.pop(context),
                ),
              for (final e in list) moveTile(e),
            ]);
          },
        ),
      );
}

// مبيعات الصنف من أول الشهر
// صفحة الزيت: الفلتر، والباقي، والمبيعات حسب المقاس، والفواتير
class MonthPage extends StatefulWidget {
  final String base;
  const MonthPage(this.base, {super.key});
  @override
  State<MonthPage> createState() => _MonthPageState();
}

class _MonthPageState extends State<MonthPage> {
  int period = 2; // الافتراضي من أول الشهر
  DateTimeRange? custom;
  late Future<List<Map<String, dynamic>>> sales = load();

  Future<List<Map<String, dynamic>>> load() async {
    final ids = {
      for (final p in products)
        if (p['base'] == widget.base) p['id']
    };
    final rows = await salesRows(spanFor(period, 7, custom));
    return [
      for (final r in rows)
        if (ids.contains(r['product_id'])) r
    ];
  }

  void select(int p, [DateTimeRange? r]) => setState(() {
        period = p;
        custom = r;
        sales = load();
      });

  Future<void> pickCustom() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: custom,
      helpText: 'من يوم لحد يوم',
    );
    if (r != null && mounted) select(period, r);
  }

  // الفاتورة كاملة (بكل أصنافها) عشان التعديل والحذف
  Future<void> openBill(int bill) async {
    try {
      final lines = await supa
          .from('sales')
          .select('id, bill, product_id, name, qty, amount, grams, pay, split, seller, created_at')
          .eq('bill', bill)
          .order('id', ascending: false);
      if (lines.isEmpty || !mounted) return;
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => BillPage(bill, lines)));
      if (mounted) setState(() => sales = load());
    } catch (_) {
      if (mounted) toast(context, 'مشكلة في الاتصال');
    }
  }

  String get label => custom != null
      ? '${dayKey(custom!.start)}  ←  ${dayKey(custom!.end)}'
      : const ['النهارده', 'من أول الأسبوع', 'من أول الشهر'][period];

  Widget chip(String text, bool selected, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
                color: selected ? purple : Colors.transparent,
                borderRadius: BorderRadius.circular(14)),
            child: Text(text,
                textAlign: TextAlign.center,
                style: cairo(14, FontWeight.w700, selected ? Colors.white : muted)),
          ),
        ),
      );

  Widget filterBar() => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: lilac, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          for (final (i, text) in const [(0, 'اليوم'), (1, 'الأسبوع'), (2, 'الشهر')])
            chip(text, custom == null && period == i, () => select(i)),
          chip('من - إلى', custom != null, pickCustom),
        ]),
      );

  Widget sizeRow(int size, num count) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text('$size ML',
                  textDirection: TextDirection.ltr, style: cairo(16, FontWeight.w800)),
            ),
          ),
          Text(trim(count), style: cairo(20, FontWeight.w900, purple)),
        ]),
      );

  Widget billCard(int bill, List<Map<String, dynamic>> lines) {
    final items = [
      for (final r in lines)
        '${RegExp(r'(\d+) مل$').firstMatch('${r['name']}')?[1] ?? '-'} مل'
            '${r['qty'] == 1 ? '' : ' ×${r['qty']}'}'
            '${r['amount'] == 0 ? ' (هدية)' : ''}'
    ].join(' + ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => openBill(bill),
        title: Row(children: [
          Text('#$bill',
              textDirection: TextDirection.ltr, style: cairo(16, FontWeight.w900, purple)),
          const SizedBox(width: 10),
          Expanded(child: Text(items, style: cairo(14, FontWeight.w700))),
        ]),
        subtitle: Text('${when(lines.first['created_at'])} · ${payLabel(lines)}',
            style: cairo(12, FontWeight.w500, muted)),
        trailing: Text(money(sum(lines)), style: cairo(14, FontWeight.w800)),
      ),
    );
  }

  List<Widget> body(List<Map<String, dynamic>> rows) {
    final counts = <int, num>{for (final s in sizes) s: 0};
    final bills = <int, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final m = RegExp(r'(\d+) مل$').firstMatch('${r['name']}');
      if (m != null) {
        final size = int.parse(m[1]!);
        counts[size] = (counts[size] ?? 0) + (r['qty'] as num);
      }
      final bill = (r['bill'] ?? r['id']) as int;
      bills.putIfAbsent(bill, () => []).add(r);
    }
    final grams = rows.fold<num>(0, (a, r) => a + ((r['grams'] ?? 0) as num));
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('المبيعات $label', style: cairo(14, FontWeight.w700, muted)),
            for (final s in sizes) sizeRow(s, counts[s] ?? 0),
            const Divider(),
            Row(children: [
              Expanded(child: Text('مجموع الوزن المباع', style: cairo(15, FontWeight.w800))),
              Text('${trim(grams)} جم', style: cairo(20, FontWeight.w900, purple)),
            ]),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text('الفواتير (${bills.length})', style: cairo(17, FontWeight.w800)),
      ),
      if (bills.isEmpty) const Center(child: Text('مفيش فواتير في المدة دي')),
      for (final e in bills.entries) billCard(e.key, e.value),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: pageBar(context, ''),
        body: ValueListenableBuilder(
          valueListenable: store,
          builder: (_, __, ___) =>
              ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            filterBar(),
            const SizedBox(height: 16),
            Text(widget.base,
                textAlign: TextAlign.center, style: cairo(22, FontWeight.w900)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [purpleLight, purple]),
                  borderRadius: BorderRadius.circular(22)),
              child: Column(children: [
                Text('الوزن المتبقي', style: cairo(14, FontWeight.w600, Colors.white70)),
                Text('${trim(oilOf(widget.base))} جم',
                    style: cairo(32, FontWeight.w900, Colors.white)),
              ]),
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: sales,
              builder: (_, snap) {
                if (snap.hasError) {
                  return Center(
                      child: TextButton(
                          onPressed: () => select(period, custom),
                          child: const Text('مش قادر أجيب المبيعات، حاول تاني')));
                }
                if (snap.connectionState != ConnectionState.done || snap.data == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: body(snap.data!));
              },
            ),
          ]),
        ),
      );
}
