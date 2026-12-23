// لقطة من التطبيق وهو متوصّل ببورد: بورد من غير نت (وقت UP+) وله سجل قرايات.
// بنستخدم عميل وهمي بيرجّع نفس شكل ردود الفيرموير 1.1 بالحرف.
import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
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

/// بورد من غير نت: وقت القرايات «UP+…» ورقم تشغيل ثابت
class FakeBoard implements RigClient {
  @override
  String get baseUrl => 'http://192.168.4.1';

  @override
  Future<Reading> live() async => const Reading(
        time: 'UP+0d00:46:19',
        clock: 'UP',
        firmware: '1.1',
        boot: 7,
        sensors: 3,
        intervalSeconds: 300,
        readMs: 760,
        foam: 19.0,
        normal: 18.1,
        ambient: 18.2,
        flags: 'OK',
        live: true,
      );

  @override
  Future<Reading> latest() => live();

  @override
  Future<History> history({int limit = 288}) async {
    final samples = <Sample>[];
    for (var i = 0; i < 60; i++) {
      final mins = i * 5;
      final t = 'UP+0d${(mins ~/ 60).toString().padLeft(2, '0')}:'
          '${(mins % 60).toString().padLeft(2, '0')}:00';
      final wave = (i % 24) / 24;
      samples.add(Sample(
        rawTime: t,
        boot: 7,
        foam: 19.0 - 0.6 * wave,
        normal: 18.1 - 1.2 * wave,
        ambient: 18.2 - 2.4 * wave,
        flags: 'OK',
      ));
    }
    return History(
      intervalSeconds: 300,
      clock: 'UP',
      firmware: '1.1',
      samples: samples,
    );
  }
}

void main() {
  final enabled = Platform.environment['SHOTS'] == '1';

  testWidgets('لقطة بورد حقيقي', (tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(RepaintBoundary(
      key: kShotKey,
      child: InsulationRigApp(client: FakeBoard(), initialTab: 1),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 250));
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
