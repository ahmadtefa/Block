import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';
import 'package:insulation_rig/fmt.dart';
import 'package:insulation_rig/pdf_report.dart';
import 'package:insulation_rig/iso13786.dart';
import 'package:insulation_rig/prefs.dart';

import 'fixtures.dart';

String two(int n) => n < 10 ? '0$n' : '$n';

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
    test('مصدر أرقام المواد مذكور لكل مادة (محسوبة/تقديرية/جدول)', () {
      const walls = WallConfig(foamMaterial: 'samalout_white');
      final list = dummyHistory(count: 60).samples;
      final html = buildReportHtml(ReportData(
        appName: kPdfAppName,
        exportTime: DateTime(2026, 12, 24, 10, 0),
        deviceUrl: 'http://192.168.4.1',
        firmware: '1.1',
        intervalSeconds: 300,
        rangeHours: 24,
        samples: list,
        comparison: compareSamples(list, intervalSeconds: 300),
        clockLabel: 'وقت من النت',
        theory: compareWalls(foam: walls.foam, normal: walls.normal),
        foamMaterial: walls.foamType,
        normalMaterial: walls.normalType,
      ));
      expect(html, contains('مصدر أرقام المواد'));
      expect(html, contains('محسوبة من القياس (<span dir="ltr">600 كجم/م³</span>)'));
      expect(html, contains('تقديرية (<span dir="ltr">0.18 W/m·K</span>)'));
      expect(html, contains('قيمة جدول مرجعي (<span dir="ltr">1700 كجم/م³</span>)'));
      expect(html, contains('غرفة الفوم — بلوك رغوي'));
    });

    test('المادة اللي قيمها غير معروفة بتتكتب «غير معروفة» في التقرير', () {
      const walls = WallConfig(foamMaterial: 'samalout_published');
      final list = dummyHistory(count: 60).samples;
      final html = buildReportHtml(ReportData(
        appName: kPdfAppName,
        exportTime: DateTime(2026, 12, 24, 10, 0),
        deviceUrl: 'http://192.168.4.1',
        firmware: '1.1',
        intervalSeconds: 300,
        rangeHours: 24,
        samples: list,
        comparison: compareSamples(list, intervalSeconds: 300),
        clockLabel: 'وقت من النت',
        wallUnknown: true,
        foamMaterial: walls.foamType,
        normalMaterial: walls.normalType,
      ));
      expect(html, contains('المتوقع نظريًا (ISO 13786)'));
      expect(html, contains('غير معروف'));
      expect(html, contains('بلوك سمالوط'));
    });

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
      expect(tablePages(html), 9); // ٢٨٨ ÷ ٣٢ سطر في الصفحة
      // الفوتر شايل رقم كل صفحة، وآخر صفحة رقمها = عدد الصفحات
      final footers = RegExp(r'صفحة (\d+) من (\d+)').allMatches(html).toList();
      expect(footers, isNotEmpty);
      final total = footers.first.group(2);
      expect(footers.last.group(1), total);
      // ٣ صفحات مقدمة + ٨ صفحات جدول
      expect(int.parse(total!), greaterThanOrEqualTo(11));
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

    test('قسم المقارنة بالجو موجود وكامل، والرسم والنتيجة في أول صفحة', () {
      final html = buildReportHtml(data());

      // العنوان والأرقام الأساسية
      expect(html, contains('المقارنة بالجو — مين أبعد عن الجو وأبطأ تغيّرًا؟'));
      expect(html, contains('معدل التغير (°/ساعة)'));
      expect(html, contains('تخفيض التذبذب'));
      expect(html, contains('بطء الاستجابة'));
      expect(html, contains('نسبة عزل غرفة الفوم'));
      expect(html, contains('نسبة عزل الطوب العادي'));
      expect(html, contains('معدل تغيّر الجو في الساعة'));
      expect(html, contains('الفوم أبعد عن الجو وأبطأ تغيّرًا'));
      // الأرقام نفسها: ٣٥٪ للفوم و٢٠٪ للعادي
      expect(html, contains('35٪'));
      expect(html, contains('20٪'));
      // منهج الحساب مكتوب في التقرير
      expect(html, contains('(أعلى حرارة − أقل حرارة) ÷ عدد ساعات الفترة'));
      expect(html, contains('(١ − معدل تغير الغرفة ÷ معدل تغير الجو) × ١٠٠'));

      // الترتيب: الرسم ← النتيجة ← المقارنة ← جداول القرايات
      final chartAt = html.indexOf('الرسم البياني');
      final resultAt = html.indexOf('<h2>النتيجة</h2>');
      final comparisonAt = html.indexOf('المقارنة بالجو');
      final tableAt = html.indexOf('<h2>القرايات (');
      expect(chartAt, greaterThan(0));
      expect(resultAt, greaterThan(chartAt));
      expect(comparisonAt, greaterThan(resultAt));
      expect(tableAt, greaterThan(comparisonAt));
    });

    test('قسم المقارنة بيقول «الجو ثابت» لما الجو مايتغيرش', () {
      final samples = [
        for (var i = 0; i < 30; i++)
          Sample(
            rawTime: '2026-12-19 05:${two(i % 60)}:00',
            boot: 1,
            foam: 28.0 + i * 0.05,
            normal: 30.0 + i * 0.08,
            ambient: 33.0,
          ),
      ];
      final html = buildReportHtml(data(samples: samples));
      expect(html, contains('الجو ثابت'));
      expect(html, contains('نسبة العزل مش محسوبة'));
    });

    test('درجات-ساعة والتجربة وتحذير الحساس الواقف في التقرير', () {
      final list = dummyHistory(count: 60).samples;
      final html = buildReportHtml(ReportData(
        appName: kPdfAppName,
        exportTime: DateTime(2026, 12, 24, 2, 49),
        deviceUrl: 'http://192.168.4.1',
        firmware: '1.1',
        intervalSeconds: 300,
        rangeHours: 24,
        samples: list,
        comparison: compareSamples(list, intervalSeconds: 300),
        clockLabel: 'وقت من النت',
        experimentName: 'تجربة 24/12 02:49',
        experimentRange: 'من 24/12 02:49 لـ 24/12 07:49',
        stuckSensors: const ['غرفة الطوب العادي'],
      ));
      expect(html, contains('درجات-ساعة فوق ٢٦°'));
      expect(html, contains('درجة-ساعة = مجموع'));
      expect(html, contains('تجربة: تجربة 24/12 02:49'));
      expect(html, contains('من 24/12 02:49 لـ 24/12 07:49'));
      expect(html, contains('حساس واقف — غرفة الطوب العادي'));
    });

    test('جدول القرايات بيتقسم على صفحات وراس الجدول بيتكرر', () {
      final d = data(count: 288);
      final html = buildReportHtml(d);
      expect(tablePages(html), 9);
      expect('<th>الوقت</th>'.allMatches(html).length, greaterThanOrEqualTo(9));
      final footers = RegExp(r'صفحة (\d+) من (\d+)').allMatches(html).toList();
      expect(footers.length, greaterThanOrEqualTo(11));
    });

    test('اسم الملف', () {
      expect(reportFileName(DateTime(2026, 12, 19, 5, 13)),
          'insulation-report-20261219-0513.pdf');
    });
  });
}
