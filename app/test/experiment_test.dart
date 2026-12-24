import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';
import 'package:insulation_rig/experiment.dart';

List<Sample> series({
  required int count,
  required double Function(int i) foam,
  required double Function(int i) normal,
  required double Function(int i) ambient,
  DateTime? start,
}) {
  final s0 = start ?? DateTime(2026, 12, 24, 0, 0);
  return [
    for (var i = 0; i < count; i++)
      Sample(
        rawTime: fmtDeviceTime(s0.add(Duration(minutes: 5 * i))),
        boot: 1,
        foam: foam(i),
        normal: normal(i),
        ambient: ambient(i),
      ),
  ];
}

void main() {
  group('درجات-ساعة فوق ٢٦', () {
    test('بيجمع الفرق فوق ٢٦ × الساعات', () {
      final s = series(
        count: 13,
        foam: (_) => 28.0,
        normal: (_) => 25.0,
        ambient: (_) => 30.0,
      );
      final c = compareSamples(s, intervalSeconds: 300, currentBoot: 1);
      // ١٣ قراية × ٥ دقايق × (٢٨−٢٦)
      expect(c.degreeHoursOf(SensorKind.foam), closeTo(2.167, 0.01));
      expect(c.degreeHoursOf(SensorKind.normal), 0);
      expect(c.degreeHoursOf(SensorKind.ambient), closeTo(4.333, 0.02));
    });

    test('نص الفترة فوق ونص تحت', () {
      final s = series(
        count: 13,
        foam: (i) => i < 6 ? 24.0 : 28.0,
        normal: (_) => 26.0,
        ambient: (_) => 27.0,
      );
      final c = compareSamples(s, intervalSeconds: 300, currentBoot: 1);
      // ٧ قرايات فوق ٢٦ (من ٦ لـ١٢) × ٥ دقايق × ٢°
      expect(c.degreeHoursOf(SensorKind.foam), closeTo(1.167, 0.02));
      expect(c.degreeHoursOf(SensorKind.normal), 0);
    });

    test('مفيش قرايات = مفيش رقم', () {
      final c = compareSamples(const [], intervalSeconds: 300);
      expect(c.degreeHoursOf(SensorKind.foam), isNull);
    });
  });

  group('تنبيه الحساس الواقف', () {
    test('حساس ما اتغيّرش ٣ ساعات والتانيين بيتغيروا', () {
      final s = series(
        count: 48,
        foam: (_) => 28.0,
        normal: (i) => 30 + i * 0.1,
        ambient: (i) => 33 + i * 0.15,
      );
      final c = compareSamples(s, intervalSeconds: 300, currentBoot: 1);
      expect(c.issues[SensorKind.foam], SensorIssue.stuck);
      expect(c.stuckSensors, [SensorKind.foam]);
    });

    test('التلاتة ثابتين = مفيش تحذير', () {
      final s = series(
        count: 48,
        foam: (_) => 28.0,
        normal: (_) => 30.0,
        ambient: (_) => 33.0,
      );
      final c = compareSamples(s, intervalSeconds: 300, currentBoot: 1);
      expect(c.stuckSensors, isEmpty);
    });

    test('حساس مفصول خالص = missing', () {
      final s = series(
        count: 20,
        foam: (_) => 28.0,
        normal: (i) => 30 + i * 0.1,
        ambient: (i) => 33 + i * 0.1,
      ).map((x) => Sample(
            rawTime: x.rawTime,
            boot: 1,
            normal: x.normal,
            ambient: x.ambient,
          ));
      final c = compareSamples(s.toList(), intervalSeconds: 300, currentBoot: 1);
      expect(c.issues[SensorKind.foam], SensorIssue.missing);
    });

    test('أقل من ٣ ساعات = مش بنحكم', () {
      final s = series(
        count: 24,
        foam: (_) => 28.0,
        normal: (i) => 30 + i * 0.1,
        ambient: (i) => 33 + i * 0.1,
      );
      final c = compareSamples(s, intervalSeconds: 300, currentBoot: 1);
      expect(c.stuckSensors, isEmpty);
    });
  });

  group('التجارب', () {
    test('ابدأ واقفل واحفظ واقرا', () async {
      final dir = await Directory.systemTemp.createTemp('block_exp');
      addTearDown(() => dir.delete(recursive: true));
      final store = ExperimentStore(dir);
      await store.load();
      expect(store.items, isEmpty);

      final at = DateTime(2026, 12, 24, 2, 49);
      final e = await store.start(at);
      expect(e.isOpen, isTrue);
      expect(e.name, contains('تجربة'));
      expect(store.openOne?.id, e.id);

      await store.close(e.id, at.add(const Duration(hours: 4)));
      expect(store.openOne, isNull);
      expect(store.items.single.duration, const Duration(hours: 4));
      expect(store.items.single.durationLabel, '4 ساعة و0 دقيقة');

      final again = ExperimentStore(dir);
      await again.load();
      expect(again.items.length, 1);
      expect(again.items.single.name, e.name);
      expect(again.items.single.endedAt, isNotNull);
    });

    test('تجربة مفتوحة بتتحسب لحد آخر قراية فيها', () {
      final start = DateTime(2026, 12, 24, 0, 0);
      final all = series(
        count: 60,
        foam: (i) => 28.0 + i * 0.02,
        normal: (i) => 30.0 + i * 0.03,
        ambient: (i) => 33.0 + i * 0.04,
        start: start,
      );
      final e = Experiment(
        id: 'x',
        name: 'تجربة',
        startedAt: start.add(const Duration(hours: 1)),
      );
      final inside = experimentSamples(all, e);
      expect(inside.length, 48);
      final c = compareSamples(inside, intervalSeconds: 300, currentBoot: 1);
      expect(c.hasData, isTrue);
      expect(c.exposureSummary, isNot(contains('قليلة')));
      expect(c.degreeHoursOf(SensorKind.ambient), greaterThan(0));
    });

    test('تجربة فاضية (مفيش قرايات جواها)', () {
      final all = series(
        count: 10,
        foam: (_) => 28,
        normal: (_) => 30,
        ambient: (_) => 33,
        start: DateTime(2026, 12, 24, 0, 0),
      );
      final e = Experiment(
        id: 'y',
        name: 'بعيدة',
        startedAt: DateTime(2026, 12, 25, 0, 0),
      );
      expect(experimentSamples(all, e), isEmpty);
      final c = compareSamples(const [], intervalSeconds: 300);
      expect(c.hasData, isFalse);
    });
  });
}
