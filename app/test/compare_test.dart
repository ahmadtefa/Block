import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';

import 'fixtures.dart';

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
      expect(c.verdict, contains('الفوم بيعزل أحسن'));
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
