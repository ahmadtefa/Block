// بيانات وهمية للاختبارات — 24 ساعة كل 5 دقايق
import 'dart:math' as math;

import 'package:insulation_rig/api.dart';

Reading dummyReading({
  double? foam = 28.4,
  double? normal = 31.2,
  double? ambient = 34.0,
  String time = '2026-12-19 05:13:00',
  String firmware = '1.1',
}) =>
    Reading(
      time: time,
      clock: 'NTP',
      firmware: firmware,
      boot: 3,
      sensors: 3,
      intervalSeconds: 300,
      readMs: 760,
      foam: foam,
      normal: normal,
      ambient: ambient,
      flags: foam == null ? 'MISS:foam' : 'OK',
      missing: {if (foam == null) 'foam': true},
      live: true,
    );

History dummyHistory({int count = 288, int intervalSeconds = 300}) {
  final start = DateTime(2026, 12, 18, 5, 13);
  final samples = <Sample>[];
  for (var i = 0; i < count; i++) {
    final t = start.add(Duration(seconds: i * intervalSeconds));
    // موجة يومية: الجو بيوصل قمته الضهر، والغرف بتتأخر عنه
    final day = math.sin((i / count) * math.pi * 2 - math.pi / 2);
    final ambient = 26.0 + 8.0 * day;
    final normal = 26.5 + 6.4 * math.sin((i / count) * math.pi * 2 - math.pi / 2 - 0.5);
    final foam = 26.5 + 5.2 * math.sin((i / count) * math.pi * 2 - math.pi / 2 - 0.9);
    samples.add(Sample(
      rawTime: '${t.year}-${_two(t.month)}-${_two(t.day)} '
          '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}',
      boot: 3,
      foam: i == 40 ? null : double.parse(foam.toStringAsFixed(2)),
      normal: double.parse(normal.toStringAsFixed(2)),
      ambient: double.parse(ambient.toStringAsFixed(2)),
      flags: i == 40 ? 'MISS:foam' : 'OK',
    ));
  }
  return History(
    intervalSeconds: intervalSeconds,
    clock: 'NTP',
    firmware: '1.1',
    samples: samples,
  );
}

String _two(int n) => n < 10 ? '0$n' : '$n';
