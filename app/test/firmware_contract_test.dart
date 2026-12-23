// تست عقد الفيرموير: نفس شكل الردود اللي البورد بيبعتها فعلاً
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';

/// سطر CSV زي ما البورد بيكتبه
String csvLine(String t, String clock, int boot, double f, double n, double a) =>
    '$t,$clock,$boot,${f.toStringAsFixed(2)},${n.toStringAsFixed(2)},'
    '${a.toStringAsFixed(2)},OK';

/// JSON زي ما /api/history بيبنيه بالحرف
String historyJson(List<String> lines, {String clock = 'UP', int limit = 288}) {
  final total = lines.length;
  final send = total > limit ? limit : total;
  final skip = total - send;
  final b = StringBuffer('{"ok":true,"fw":"1.1","interval_s":300,')
    ..write('"clock":"$clock","count":$send,"samples":[');
  var written = 0;
  for (var i = 0; i < lines.length; i++) {
    if (i < skip) continue;
    final f = lines[i].split(',');
    if (written > 0) b.write(',');
    b.write('{"t":"${f[0]}","b":${int.parse(f[2])},"f":${f[3]},'
        '"n":${f[4]},"a":${f[5]},"x":"${f[6]}"}');
    written++;
  }
  b.write(']}');
  return b.toString();
}

String liveJson(int boot) => '{"ok":true,"live":true,"fw":"1.1",'
    '"time":"UP+0d05:13:00","clock":"UP","boot":$boot,"sensors":3,'
    '"interval_s":300,"read_ms":760,"miss":{"foam":false,"normal":false,'
    '"ambient":false},"latest":{"f":28.40,"n":31.20,"a":34.00,"x":"OK"}}';

void main() {
  late HttpServer server;
  late String base;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    server.listen((req) async {
      final path = req.uri.path;
      String body;
      if (path == '/api/history') {
        // سجل حقيقي: تشغيل قديم (boot 6) + التشغيل الحالي (boot 7)
        final lines = <String>[];
        for (var i = 0; i < 100; i++) {
          lines.add(csvLine('UP+0d0${i ~/ 12}:${(i * 5) % 60 ~/ 10}${(i * 5) % 10}:00',
              'UP', 6, 27 + i * 0.02, 30 + i * 0.03, 33 + i * 0.01));
        }
        for (var i = 0; i < 62; i++) {
          lines.add(csvLine('UP+0d05:${(i * 5) % 60 ~/ 10}${(i * 5) % 10}:00',
              'UP', 7, 28 + i * 0.02, 31 + i * 0.03, 34 + i * 0.02));
        }
        body = historyJson(lines, clock: 'UP', limit: 288);
      } else {
        body = liveJson(7);
      }
      req.response.headers.contentType = ContentType.json;
      req.response.write(body);
      await req.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  test('رد البورد الحقيقي: القرايات بتوصل والمقارنة بتتحسب', () async {
    final api = RigApi(base);
    final h = await api.history(limit: 288);
    expect(h.samples.length, 162);
    expect(h.samples.last.boot, 7);

    final window = windowSamples(h.samples, 24, h.intervalSeconds);
    final c = compareSamples(window, intervalSeconds: h.intervalSeconds);
    expect(c.hasData, isTrue);
    expect(c.run.length, 62);
    expect(c.exposureSummary, isNot(contains('قليلة')));
    expect(c.exposureSummary, isNot(contains('مفيش')));
  });
}
