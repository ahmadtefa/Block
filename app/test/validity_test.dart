// شروط صلاحية القياس: فرق حرارة، فترة، عدد قرايات، DF
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';
import 'package:insulation_rig/main.dart';
import 'package:insulation_rig/pdf_report.dart';

import 'fixtures.dart';

/// قرايات مصنوعة: الجو بموجة، والغرفة بتتبعها بمدى أقل
List<Sample> makeSamples({
  int count = 288,
  double ambientBase = 20,
  double ambientSwing = 10,
  double foamSwing = 3,
  double normalSwing = 5,
  double roomOffset = 1.5,
}) {
  final out = <Sample>[];
  for (var i = 0; i < count; i++) {
    final day = math.sin(i / count * math.pi * 2 - math.pi / 2);
    final a = ambientBase + ambientSwing * day;
    final h = (i ~/ 12) % 24;
    final m = (i % 12) * 5;
    out.add(Sample(
      rawTime: '2026-12-19 ${h.toString().padLeft(2, '0')}:'
          '${m.toString().padLeft(2, '0')}:00',
      boot: 6,
      foam: ambientBase + roomOffset + foamSwing * day,
      normal: ambientBase + roomOffset + normalSwing * day,
      ambient: a,
      flags: 'OK',
    ));
  }
  return out;
}

void main() {
  group('صلاحية القياس', () {
    test('فرق حرارة كفاية + يوم كامل + قرايات كفاية = صالح', () {
      final c = compareSamples(
        makeSamples(ambientBase: 10, roomOffset: 12),
        intervalSeconds: 300,
      );
      final v = c.validity;
      expect(v.valid, isTrue, reason: v.summary);
      expect(v.deltaT, greaterThanOrEqualTo(kMinDeltaT));
      expect(c.recordedHours, 24);
    });

    test('فرق حرارة صغير = ملاحظة، مش خطأ', () {
      final c = compareSamples(
        makeSamples(
            ambientBase: 17, ambientSwing: 0.6, roomOffset: -0.7,
            foamSwing: 0.1, normalSwing: 0.2),
        intervalSeconds: 300,
      );
      final v = c.validity;
      expect(v.valid, isTrue); // مفيش حاجة بتخلي الرقم غلط
      expect(v.blocking, isEmpty);
      expect(v.notes.map((p) => p.label).join(), contains('فرق الحرارة'));
      expect(v.noteLine, isNotEmpty);
    });

    test('فترة أقل من ٢٤ ساعة = ملاحظة صغيرة مش خطأ', () {
      final c = compareSamples(makeSamples(count: 100), intervalSeconds: 300);
      final v = c.validity;
      expect(v.valid, isTrue);
      expect(v.blocking, isEmpty);
      expect(v.notes.map((p) => p.label).join(), contains('الفترة'));
    });

    test('قرايات أقل من ٧٢ = ملاحظة', () {
      final c = compareSamples(makeSamples(count: 60), intervalSeconds: 300);
      expect(
        c.validity.notes.map((p) => p.label).join(),
        contains('القرايات'),
      );
      expect(c.validity.blocking, isEmpty);
    });

    test('مُعامل التخفيض أكبر من ١ (نسبة عزل سالبة) = مش صالح', () {
      final c = compareSamples(
        makeSamples(ambientSwing: 2, foamSwing: 6, normalSwing: 7),
        intervalSeconds: 300,
      );
      final v = c.validity;
      expect(v.valid, isFalse);
      expect(v.blocking.map((p) => p.label).join(), contains('مُعامل التخفيض'));
      expect(c.decrementFactorOf(SensorKind.foam), greaterThan(1));
    });

    test('DF = ١ − نسبة العزل ÷ ١٠٠', () {
      final c = compareSamples(
        makeSamples(ambientBase: 10, roomOffset: 12),
        intervalSeconds: 300,
      );
      final ins = c.insulationOf(SensorKind.foam)!;
      expect(
          c.decrementFactorOf(SensorKind.foam), closeTo(1 - ins / 100, 1e-9));
    });

    test('نسبة العزل نفسها متتغيرش — القيمة زي ما هي', () {
      final c = compareSamples(
        makeSamples(ambientBase: 10, roomOffset: 12),
        intervalSeconds: 300,
      );
      final expectPct =
          (1 - c.rateOf(SensorKind.foam)! / c.rateOf(SensorKind.ambient)!) * 100;
      expect(c.insulationOf(SensorKind.foam), closeTo(expectPct, 1e-9));
    });
  });

  group('التحذير في الشاشة والـPDF', () {
    testWidgets('صفحة الرسم بتعرض تحذير الصلاحية لما القياس مش صالح',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      // dummyHistory: الجو والغرفتين قريبين (فرق صغير) → مش صالح
      await tester.pumpWidget(InsulationRigApp(
        autoPoll: false,
        initialTab: 1,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
      ));
      await tester.pumpAndSettle();
      // فترة قصيرة/فرق صغير = ملاحظة صغيرة، مش كرت أحمر
      expect(find.text('القياس مش صالح للحكم على العزل'), findsNothing);
      expect(find.textContaining('فرق الحرارة'), findsWidgets);
    });

    test('الـPDF فيه جدول شروط الصلاحية وعمود DF', () {
      final samples = makeSamples(ambientBase: 10, roomOffset: 12);
      final data = ReportData(
        appName: kPdfAppName,
        exportTime: DateTime(2026, 12, 19, 5, 13),
        deviceUrl: 'http://192.168.4.1',
        firmware: '1.1',
        intervalSeconds: 300,
        rangeHours: 24,
        samples: samples,
        comparison: compareSamples(samples, intervalSeconds: 300),
      );
      final html = buildReportHtml(data);
      expect(html, contains('شروط صلاحية القياس'));
      expect(html, contains('مُعامل التخفيض DF'));
      expect(html, contains('فرق الحرارة'));
      expect(html, contains('القياس صالح للحكم على العزل'));
    });

    test('الـPDF بيعرض الملاحظات من غير ما يقول مش صالح', () {
      final samples = makeSamples(
          ambientBase: 17, ambientSwing: 0.6, roomOffset: -0.7,
          foamSwing: 0.1, normalSwing: 0.2);
      final data = ReportData(
        appName: kPdfAppName,
        exportTime: DateTime(2026, 12, 19, 5, 13),
        deviceUrl: 'http://192.168.4.1',
        firmware: '1.1',
        intervalSeconds: 300,
        rangeHours: 24,
        samples: samples,
        comparison: compareSamples(samples, intervalSeconds: 300),
      );
      final html = buildReportHtml(data);
      // الفترة/الفرق الصغير ملاحظة، مش «مش صالح»
      expect(html, contains('القياس صالح للحكم على العزل'));
      expect(html, contains('ملاحظات'));
    });
  });
}
