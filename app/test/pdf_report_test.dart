import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';
import 'package:insulation_rig/fmt.dart';
import 'package:insulation_rig/pdf_report.dart';

import 'fixtures.dart';

/// عدد سطور القرايات في الجدول (كل سطر بيبدأ بخلية الوقت)
int tableRowCount(String html) =>
    RegExp(r'<tr><td>\d{2}/\d{2} \d{2}:\d{2}</td>').allMatches(html).length;

/// عدد صفحات جدول القرايات (كل صفحة فيها h2 بمدى السطور)
int tablePages(String html) =>
    RegExp(r'<h2>القرايات \(').allMatches(html).length;

ReportData data({int count = 288, List<Sample>? samples}) {
  final list = samples ?? dummyHistory(count: count).samples;
  return ReportData(
    appName: kPdfAppName,
    exportTime: DateTime(2026, 12, 19, 5, 13, 41),
    deviceUrl: 'http://192.168.4.1',
    firmware: '1.1',
    intervalSeconds: 300,
    rangeHours: 24,
    samples: list,
    comparison: compareSamples(list, intervalSeconds: 300),
    clockLabel: 'وقت من النت',
  );
}

void main() {
  group('تقرير PDF (HTML)', () {
    test('فيه كل أقسام التقرير المطلوبة', () {
      final html = buildReportHtml(data());
      expect(html, contains('قياس عزل الطوب'));
      expect(html, contains('2026/12/19'));
      expect(html, contains('http://192.168.4.1'));
      expect(html, contains('1.1'));
      expect(html, contains('جو غرفة الطوب الفوم'));
      expect(html, contains('جو غرفة الطوب العادي'));
      expect(html, contains('الهوا بره'));
      expect(html, contains('كل 5 دقايق'));
      expect(html, contains('ملخص الفترة'));
      expect(html, contains('ظروف التجربة'));
      for (final label in [
        'مقاس الغرفة',
        'اتجاه الحوائط',
        'التهوية',
        'تاريخ صب الطوب',
        'كثافة الطوب',
      ]) {
        expect(html, contains(label));
      }
      expect(html, contains('صفحة 1 من'));
      expect(html, contains('تصدير: 2026/12/19'));
    });

    test('288 قراية (24 ساعة كل 5 دقايق) بتتطبع كلها من غير اختصار', () {
      final d = data(count: 288);
      final html = buildReportHtml(d);

      // كل سطر قراية في الجدول — 288 سطر بالظبط
      expect(tableRowCount(html), 288);
      expect(html, isNot(contains('كل تالت قراية')));
      expect(html, isNot(contains('/log.csv')));
      expect(html, isNot(contains('CSV')));

      // أول وآخر وقت في السلسلة هما أول وآخر سطر في الجدول
      expect(html, contains(sampleTimeLabel(d.samples.first)));
      expect(html, contains(sampleTimeLabel(d.samples.last)));

      // الجدول اتقسم على صفحات والفوتر شايل رقم كل صفحة
      expect(tablePages(html), 12);
      expect(html, contains('صفحة 15 من 15'));
    });

    test('القراية الناقصة بتظهر ناقصة (—) ومش بتتشال من الجدول', () {
      final d = data(count: 288);
      final html = buildReportHtml(d);
      final missing = d.samples[40];
      expect(missing.foam, isNull);
      // السطر موجود بوقته، والخانة اللي ملهاش قراية فيها شرطة
      final row = RegExp('<tr><td>${sampleTimeLabel(missing)}</td>'
              '<td>[^<]*</td><td>[^<]*</td><td>[^<]*</td></tr>')
          .stringMatch(html);
      expect(row, isNotNull);
      expect(row, startsWith('<tr><td>${sampleTimeLabel(missing)}</td><td>—</td>'));
      expect(tableRowCount(html), 288);
    });

    test('راس الأعمدة بيتكرر في أول كل صفحة جدول', () {
      final html = buildReportHtml(data(count: 288));
      final heads = '<th>الوقت</th><th>غرفة الفوم</th>'
          '<th>غرفة الطوب العادي</th><th>الهوا بره</th>';
      expect(heads.allMatches(html).length, tablePages(html));
    });

    test('تحت 200 قراية برضه بتطبع الكل', () {
      final d = data(count: 120);
      final html = buildReportHtml(d);
      expect(tableRowCount(html), 120);
    });

    test('كل صفحة ليها فوتر برقمها ووقت التصدير', () {
      final html = buildReportHtml(data());
      final pages = RegExp(r'class="page').allMatches(html).length;
      expect(pages, greaterThanOrEqualTo(4));
      for (var i = 1; i <= pages; i++) {
        expect(html, contains('صفحة $i من $pages'));
      }
    });

    test('اسم الملف', () {
      expect(reportFileName(DateTime(2026, 12, 19, 5, 13)),
          'insulation-report-20261219-0513.pdf');
    });
  });
}
