// العمل بدون نت: البيع والمصاريف اللي بتفشل بسبب النت بتتحفظ على الجهاز، وبتتزامن لما النت يرجع
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main.dart';

final pendingCount = ValueNotifier<int>(0);
final rejectedOps = <String>[]; // عمليات السيرفر رفضها (مثلاً الكمية خلصت)
List<Map<String, dynamic>> _queue = [];
bool _flushing = false;

Future<File> _file() async =>
    File('${(await getApplicationDocumentsDirectory()).path}/pending.json');

Future<void> loadPending() async {
  try {
    final list = jsonDecode(await (await _file()).readAsString()) as List;
    _queue = [for (final j in list) Map<String, dynamic>.from(j as Map)];
  } catch (_) {
    _queue = [];
  }
  pendingCount.value = _queue.length;
}

Future<void> _save() async {
  pendingCount.value = _queue.length;
  try {
    await (await _file()).writeAsString(jsonEncode(_queue));
  } catch (_) {}
}

// الخطأ من النت، مش من السيرفر نفسه
bool isOfflineError(Object e) => e is! PostgrestException && e is! AuthException;

Future<void> enqueue(String fn, Map<String, dynamic> params) async {
  _queue.add({'fn': fn, 'params': params});
  await _save();
}

// بتنفذ المحفوظ بالترتيب، وتقف أول ما النت يقطع تاني. بترجع عدد اللي اتزامن
Future<int> flushPending() async {
  if (_flushing || _queue.isEmpty) return 0;
  _flushing = true;
  var done = 0;
  try {
    while (_queue.isNotEmpty) {
      final op = _queue.first;
      try {
        await supa.rpc(op['fn'] as String,
            params: Map<String, dynamic>.from(op['params'] as Map));
        _queue.removeAt(0);
        done++;
        await _save();
      } on PostgrestException catch (e) {
        // السيرفر رفض العملية: بنشيلها من الطابور ونسجل الرفض
        _queue.removeAt(0);
        rejectedOps.add('${op['fn']}: ${e.message}');
        await _save();
      } catch (_) {
        break; // النت لسه مقطوع، هنجرب بعدين
      }
    }
  } finally {
    _flushing = false;
  }
  if (done > 0) {
    try {
      await reload();
    } catch (_) {}
  }
  return done;
}
