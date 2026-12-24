import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';

import 'fixtures.dart';

String two(int n) => n < 10 ? '0$n' : '$n';

void main() {
  group('حسابات المقارنة', () {
    test('بيانات فاضية = مفيش نتيجة', () {
      final c = compareSamples(const [], intervalSeconds: 300);
      expect(c.hasData, isFalse);
      expect(c.sampleCount, 0);
      expect(c.verdict, contains('مفيش قرايات'));
    });

    test('أقل/أعلى/متوسط لكل حساس', () {
      final c = compareSamples(dummyHistory().samples, intervalSeconds: 300);
      expect(c.hasData, isTrue);
      for (final k in SensorKind.values) {
        final s = c.statOf(k);
        expect(s.count, greaterThan(200));
        expect(s.min! <= s.avg!, isTrue);
        expect(s.avg! <= s.max!, isTrue);
      }
    });

    test('الذروة والتأخير والفجوة', () {
      final c = compareSamples(dummyHistory().samples, intervalSeconds: 300);
      expect(c.peakAmbient, isNotNull);
      expect(c.peakFoam, lessThan(c.peakNormal!));
      expect(c.foamLagHours, isNotNull);
      expect(c.normalLagHours, isNotNull);
      expect(c.foamLagHours! >= 0, isTrue);
      expect(c.maxGap, greaterThan(0));
      expect(c.maxGapAt, isNotNull);
      expect(c.verdict, contains('الفوم أبعد عن الجو وأبطأ تغيّر'));
    });

    test('الحساس المفصول بيقطع الحساب مش بيوقع التطبيق', () {
      final samples = dummyHistory(count: 50).samples
          .map((s) => Sample(
                rawTime: s.rawTime,
                boot: s.boot,
                foam: null,
                normal: s.normal,
                ambient: s.ambient,
              ))
          .toList();
      final c = compareSamples(samples, intervalSeconds: 300);
      expect(c.hasData, isFalse);
      expect(c.statOf(SensorKind.foam).count, 0);
      expect(c.verdict, contains('قرايات ناقصة'));
    });

    test('الفترة 6 / 12 / 24 ساعة', () {
      final all = dummyHistory().samples; // 288 قراية = 24 ساعة
      expect(windowSamples(all, 24, 300).length, 288);
      expect(windowSamples(all, 12, 300).length, lessThanOrEqualTo(145));
      expect(windowSamples(all, 6, 300).length, lessThanOrEqualTo(73));
      expect(windowSamples(all, 6, 300).length, greaterThan(60));
    });

    test('نسبة التأثر: مدى الغرفة ÷ مدى الجو', () {
      final c = compareSamples(dummyHistory().samples, intervalSeconds: 300);
      // الجو 26±8 = مدى 16، الفوم مداه 10.4، العادي 12.8
      expect(c.ambientRange, closeTo(16, 0.2));
      expect(c.exposureOf(SensorKind.foam), closeTo(65, 1.5));
      expect(c.exposureOf(SensorKind.normal), closeTo(80, 1.5));
      // الفوم بيعزل أحسن = نسبته أقل
      expect(c.exposureOf(SensorKind.foam)!,
          lessThan(c.exposureOf(SensorKind.normal)!));
      // المعدل = المدى ÷ ساعات الفترة (16° و10.4° و12.8° على 23.92 ساعة)
      expect(c.ambientRate, closeTo(16 / 23.92, 0.01));
      expect(c.rateOf(SensorKind.foam), closeTo(10.4 / 23.92, 0.01));
      // نسبة العزل = ١ − معدل الغرفة ÷ معدل الجو
      expect(c.insulationOf(SensorKind.foam), closeTo(35, 1.5));
      expect(c.insulationOf(SensorKind.normal), closeTo(20, 1.5));
      expect(c.exposureSummary, contains('الفوم أبعد عن الجو وأبطأ تغيّرًا'));
      expect(c.exposureSummary, contains('مش حكم على عزل المادة'));
      // الفرق اللحظي عن الجو من آخر قراية في الفترة
      final last = c.run.last;
      expect(c.instantGapToAmbient(SensorKind.foam),
          closeTo(last.ambient! - last.foam!, 0.001));
    });

    test('حالة اللقطة: فوم أبرد من الجو بفرق كبير — مفيش حكم «بيعزل أحسن»', () {
      // ١٦ قراية كل ٥ دقايق = ٧٥ دقيقة (زي مدة تشغيل البورد في اللقطة)
      const n = 16;
      final samples = [
        for (var i = 0; i < n; i++)
          Sample(
            rawTime: '2026-12-24 16:0${i % 10}:00',
            boot: 1,
            foam: 21.4 +
                1.1625 * math.sin((i / (n - 1)) * math.pi * 2 - math.pi / 2),
            normal: 27.6 +
                0.35 * math.sin((i / (n - 1)) * math.pi * 2 - math.pi / 2),
            ambient: 26.4 +
                1.25 * math.sin((i / (n - 1)) * math.pi * 2 - math.pi / 2),
          ),
      ];
      final c = compareSamples(samples, intervalSeconds: 300);

      // الأرقام نفسها زي اللقطة: ٧٪ و٧٢٪
      expect(c.insulationOf(SensorKind.foam)!.round(), 7);
      expect(c.insulationOf(SensorKind.normal)!.round(), 72);

      // الفوم أبرد من الجو بـ٥° تقريبًا → يبان فيها تبريد
      expect(c.meanOffsetOf(SensorKind.foam)!, closeTo(-5.0, 0.2));
      expect(c.likelyControlled(SensorKind.foam), isTrue);
      expect(c.likelyControlled(SensorKind.normal), isFalse);

      // مؤشرين متعارضين: مفيش فايز، مفيش ادعاء تكييف، والجملة تقول مش قادر أحدد
      expect(c.exposureSummary, isNot(contains('بيعزل أحسن من')));
      expect(c.verdict, contains('غرفة الفوم أبرد من الجو'));
      expect(c.verdict, contains('المؤشرين متعارضين'));
      expect(c.verdict, contains('مش قادر أحدد'));
      expect(c.verdict, isNot(contains('عزله أحسن')));
      expect(c.verdict, isNot(contains('تكييف')));
      expect(c.verdict, isNot(contains('مش من الحيطة')));
      expect(c.verdict, contains('سعة التذبذب'));
      expect(c.verdict, contains('ميل الاتجاه'));
      expect(c.exposureSummary, c.verdict);
    });

    test('الميل بيفرّق بين غرفة بتقرب من الجو (تسريب) وغرفة ثابتة', () {
      final samples = [
        for (var i = 0; i < 24; i++)
          Sample(
            rawTime: '2026-12-24 12:00:00',
            boot: 1,
            foam: 26.0 - i * 0.1,
            normal: 26.2,
            ambient: 26.0,
          ),
      ];
      final c = compareSamples(samples, intervalSeconds: 300);
      expect(c.slopeOf(SensorKind.foam)!, lessThan(0));
      expect(c.meanOffsetOf(SensorKind.foam)!, lessThan(0));
      final line = c.trendLine(SensorKind.foam);
      expect(line, anyOf(isNull, contains('بتبعد')));
      expect(line ?? '', isNot(contains('تسريب')));
    });

    test('الجو ثابت: مفيش قسمة على صفر ونقول «الجو ثابت»', () {
      final samples = [
        for (var i = 0; i < 12; i++)
          Sample(
            rawTime: '2026-12-19 05:${two(i * 5)}:00',
            boot: 1,
            foam: 28.0 + i * 0.1,
            normal: 30.0 + i * 0.2,
            ambient: 33.0,
          ),
      ];
      final c = compareSamples(samples, intervalSeconds: 300);
      expect(c.ambientSteady, isTrue);
      expect(c.ambientRateSteady, isTrue);
      expect(c.ambientRange, 0);
      expect(c.insulationOf(SensorKind.foam), isNull);
      expect(c.insulationOf(SensorKind.normal), isNull);
      expect(c.exposureSummary, contains('الجو ثابت'));
      expect(c.instantGapToAmbient(SensorKind.foam), closeTo(33.0 - 29.1, 0.001));
    });

    test('فترة ناقصة: نسبة التأثر مش مكتملة من غير ما توقع', () {
      final samples = [
        for (var i = 0; i < 3; i++)
          Sample(
            rawTime: '2026-12-19 05:${two(i * 5)}:00',
            boot: 1,
            foam: 28.0,
            normal: 30.0,
            ambient: null,
          ),
      ];
      final c = compareSamples(samples, intervalSeconds: 300);
      expect(c.hasData, isTrue);
      expect(c.insulationOf(SensorKind.foam), isNull);
      expect(c.instantGapToAmbient(SensorKind.foam), isNull);
      expect(c.exposureSummary, contains('ناقصة'));

      // فترة قصيرة: قرايتين أو أقل = مفيش معدل
      final short = compareSamples(samples.take(2).toList(), intervalSeconds: 300);
      expect(short.rateOf(SensorKind.foam), isNull);
      expect(short.insulationOf(SensorKind.foam), isNull);
      expect(short.exposureSummary, contains('القرايات قليلة'));
    });

    test('النافذة بتتحسب من آخر قراية على البورد مش من ساعة الموبايل', () {
      // بورد ساعته غلط خالص: القرايات بتاريخ 2020 — لازم النافذة تشتغل
      final start = DateTime(2020, 1, 1, 0, 0);
      final samples = [
        for (var i = 0; i < 288; i++)
          Sample(
            rawTime: fmtDeviceTime(start.add(Duration(minutes: 5 * i))),
            boot: 1,
            foam: 28.0 + i * 0.01,
            normal: 30.0 + i * 0.01,
            ambient: 33.0 + i * 0.02,
          ),
      ];
      expect(windowSamples(samples, 24, 300).length, 288);
      expect(windowSamples(samples, 12, 300).length, lessThanOrEqualTo(145));
      expect(windowSamples(samples, 6, 300).length, greaterThan(60));
      expect(windowSamples(samples, 6, 300).last.rawTime, samples.last.rawTime);
      final c = compareSamples(windowSamples(samples, 6, 300),
          intervalSeconds: 300, currentBoot: 1);
      expect(c.hasData, isTrue);
      expect(c.exposureSummary, isNot(contains('قليلة')));
    });

    test('قراية واحدة: مفيش معدل، والرسالة واضحة', () {
      final one = [
        Sample(
          rawTime: fmtDeviceTime(DateTime(2020, 1, 1, 0, 0)),
          boot: 1,
          foam: 28,
          normal: 30,
          ambient: 33,
        ),
      ];
      expect(windowSamples(one, 6, 300).length, 1);
      final c = compareSamples(one, intervalSeconds: 300, currentBoot: 1);
      expect(c.rateOf(SensorKind.foam), isNull);
      expect(c.exposureSummary, contains('القرايات قليلة'));
    });

    test('وقت مشتق من عدّاد التشغيل: القرايات بتاخد وقت حقيقي', () {
      final epoch = DateTime(2026, 12, 23, 19, 10);
      final raw = [
        for (var i = 0; i < 60; i++)
          Sample(
            rawTime: 'UP+0d00:${two(i * 5 ~/ 60)}:${two(i * 5 % 60)}',
            boot: 4,
            foam: 28.0 + i * 0.02,
            normal: 30.0 + i * 0.02,
            ambient: 33.0 + i * 0.02,
          ),
      ];
      final derived = [
        for (final s in raw)
          s.withDerivedTime(epoch.add(Duration(seconds: s.upSeconds!))),
      ];
      expect(derived.first.time, isNotNull);
      expect(derived.last.time!.isAfter(derived.first.time!), isTrue);
      expect(derived.last.rawTime, '2026-12-23 19:14:55');
      expect(windowSamples(derived, 6, 300).length, derived.length);
    });

    test('القرايات بتتقسم حسب رقم التشغيل', () {
      final samples = [
        const Sample(rawTime: 'UP+0d00:00:00', boot: 1, foam: 20, normal: 21, ambient: 22),
        const Sample(rawTime: 'UP+0d00:05:00', boot: 2, foam: 30, normal: 31, ambient: 32),
        const Sample(rawTime: 'UP+0d00:10:00', boot: 2, foam: 31, normal: 32, ambient: 33),
      ];
      final c = compareSamples(samples, intervalSeconds: 300);
      expect(c.sampleCount, 2);
      expect(c.statOf(SensorKind.foam).max, 31);
    });
  });
}
