// تقرير آخر اليوم: المبيعات والمصاريف في ملف PDF، والمشاركة بتفتح قايمة التطبيقات
// (واتساب وغيره) عشان تختار الشات بنفسك
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'main.dart';

Future<void> shareDayReport(BuildContext context, DateTime day) async {
  final key = dayKey(day);
  final list = moves(key, key);
  final sales = list.where((e) => !isExpense(e) && !isHandover(e)).toList();
  final out = list.where(isExpense).toList();
  final num salesTotal = sum(sales);
  final num spent = -sum(out);
  final num net = salesTotal - spent;

  final font = await PdfGoogleFonts.cairoRegular();
  final bold = await PdfGoogleFonts.cairoBold();
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: bold));

  String fmt(num v) => v.toStringAsFixed(0);

  pw.Widget line(String label, String value, {bool strong = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text(value,
              style: pw.TextStyle(
                  fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text(label,
              style: pw.TextStyle(
                  fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal)),
        ]),
      );

  pw.Widget heading(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
        child: pw.Text(t, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
      );

  doc.addPage(pw.MultiPage(
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(32),
    build: (ctx) => [
      pw.Text('تقرير يوم $key',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      heading('المبيعات'),
      for (final m in pays) line(m, fmt(sum(sales.where((e) => e['pay'] == m)))),
      line('إجمالي المبيعات', fmt(salesTotal), strong: true),
      heading('المصاريف'),
      if (out.isEmpty)
        pw.Text('مفيش مصاريف في اليوم ده')
      else
        pw.TableHelper.fromTextArray(
          headers: const ['القيمة', 'الطريقة', 'السند', 'البند'],
          data: [
            for (final e in out)
              [fmt(e['amount'] as num), '${e['pay']}', '${e['by']}', '${e['name']}'],
          ],
          cellAlignment: pw.Alignment.centerRight,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
      heading('المصاريف على كل سند'),
      for (final p in peopleList())
        line('${p['label']}', fmt(-sum(out.where((e) => e['by'] == p['key'])))),
      line('إجمالي المصاريف', fmt(spent), strong: true),
      heading('الصافي'),
      line('مبيعات - مصاريف', fmt(net), strong: true),
    ],
  ));

  final bytes = await doc.save();
  await Printing.sharePdf(bytes: bytes, filename: 'day-report-$key.pdf');
}
