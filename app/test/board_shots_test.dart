// لقطة من التطبيق وهو متوصّل ببورد حقيقي (سيرفر محلي بنفس ردود الفيرموير):
// بورد من غير نت (وقت UP+) وله سجل قرايات — عشان نتأكد إن صفحة الرسم
// بترسم من القرايات الفعلية والنافذة بتتحسب من آخر قراية.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/main.dart';

const Key kShotKey = ValueKey('shot-root');
const String _fonts = '/tmp/flutter/bin/cache/artifacts/material_fonts';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = File(f);
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await load('NotoNaskhArabic', const [
    'assets/fonts/NotoNaskhArabic-Regular.ttf',
    'assets/fonts/NotoNaskhArabic-Bold.ttf',
  ]);
  await load('Roboto', const [
    '$_fonts/Roboto-Regular.ttf',
    '$_fonts/Roboto-Bold.ttf',
  ]);
  await load('MaterialIcons', const ['$_fonts/MaterialIcons-Regular.otf']);
}

void main() {
  final enabled = Platform.environment['SHOTS'] == '1';

  testWidgets('لقطة بورد حقيقي', (tester) async {
    // الاختبارات بتعترض الشبكة وترد 400 — بنفكّها عشان نتكلم مع البورد الوهمي
    HttpOverrides.global = null;
    await _loadFonts();

    // بورد وهمي بنفس ردود الفيرموير 1.1: وقت UP+ ومعه سجل 60 قراية
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      try {
      final path = req.uri.path;
      var body = '';
      if (path == '/api/history') {
        final b = StringBuffer('{"ok":true,"fw":"1.1","interval_s":300,'
            '"clock":"UP","count":60,"samples":[');
        for (var i = 0; i < 60; i++) {
          final mins = i * 5;
          final t = 'UP+0d${(mins ~/ 60).toString().padLeft(2, '0')}:'
              '${(mins % 60).toString().padLeft(2, '0')}:00';
          final foam = 19.2 + 0.9 * (i / 60) + 0.35 * ((i % 12) / 12);
          final normal = 18.4 + 1.5 * (i / 60) + 0.25 * ((i % 12) / 12);
          final ambient = 18.6 + 2.6 * (i / 60) + 0.4 * ((i % 12) / 12);
          if (i > 0) b.write(',');
          b.write('{"t":"$t","b":7,"f":${foam.toStringAsFixed(2)},'
              '"n":${normal.toStringAsFixed(2)},"a":${ambient.toStringAsFixed(2)},'
              '"x":"OK"}');
        }
        b.write(']}');
        body = b.toString();
      } else {
        body = '{"ok":true,"live":true,"fw":"1.1","time":"UP+0d00:46:19",'
            '"clock":"UP","boot":7,"sensors":3,"interval_s":300,"read_ms":760,'
            '"miss":{"foam":false,"normal":false,"ambient":false},'
            '"latest":{"f":19.00,"n":18.10,"a":18.20,"x":"OK"}}';
      }
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(body);
      await req.response.close();
      } catch (e) {
        stderr.writeln('fake board error: \$e');
        try { await req.response.close(); } catch (_) {}
      }
    });

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(RepaintBoundary(
      key: kShotKey,
      child: InsulationRigApp(
        client: RigApi('http://127.0.0.1:${server.port}'),
        initialTab: 1,
      ),
    ));
    // الشبكة الحقيقية بتحتاج وقت حقيقي — بنسيب الـevent loop يشتغل
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    });
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    final boundary =
        tester.renderObject<RenderRepaintBoundary>(find.byKey(kShotKey));
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = Directory(Platform.environment['SHOTS_DIR'] ?? 'screens');
    dir.createSync(recursive: true);
    File('${dir.path}/board-chart.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }, skip: !enabled);
}
