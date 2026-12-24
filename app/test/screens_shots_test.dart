// ============================================================
// screens_shots_test.dart — لقطات شاشة من الرسم الحقيقي للتطبيق
// ------------------------------------------------------------
// بيتشغل بس لما تحط SHOTS=1، وبيكتب صور PNG في فولدر (SHOTS_DIR
// أو «screens»). التستات العادية مش بتتأثر بيه.
//
//   SHOTS=1 flutter test test/screens_shots_test.dart
//   SHOTS=1 SHOTS_SCREEN=home-landscape flutter test test/screens_shots_test.dart
// ============================================================

import 'dart:io';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/main.dart';

import 'fixtures.dart';

const Key kShotKey = ValueKey('shot-root');

// خطوط Flutter نفسها (نفس اللي الموبايل بيستخدمها كاحتياطي)
const String _fonts = '/tmp/flutter/bin/cache/artifacts/material_fonts';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File(f);
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      any = true;
    }
    if (any) await loader.load();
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

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(kShotKey),
  );
  final image = await boundary.toImage(pixelRatio: 1);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final dir = Directory(Platform.environment['SHOTS_DIR'] ?? 'screens');
  dir.createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  final enabled = Platform.environment['SHOTS'] == '1';
  final only = Platform.environment['SHOTS_SCREEN'];

  Future<void> pumpApp(WidgetTester tester, Size size, int tab,
      {Directory? dataDir}) async {
    await _loadFonts();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: kShotKey,
      child: InsulationRigApp(
        autoPoll: false,
        initialTab: tab,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
        dataDir: dataDir,
      ),
    ));
    // تحميل أرشيف التجارب بيعمل I/O حقيقي
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pumpAndSettle();
  }

  /// أرشيف تجارب جاهز عشان اللقطة تبان بقرايات حقيقية مش «بيتم التحميل»
  Directory seedExperiments() {
    final dir = Directory.systemTemp.createTempSync('shots-exp');
    File('${dir.path}/experiments.json').writeAsStringSync('''
[
 {"id":"e1","name":"تجربة الفوم ٢ سم","start":"2026-12-18T06:00:00.000","end":"2026-12-18T14:00:00.000"},
 {"id":"e2","name":"تجربة الفوم ٣ سم","start":"2026-12-18T15:00:00.000","end":"2026-12-18T23:00:00.000"},
 {"id":"e3","name":"تجربة السطح العاكس","start":"2026-12-19T00:00:00.000","end":null}
]
''');
    return dir;
  }

  void shotTest(String name, Size size, int tab, {Directory? dataDir}) {
    testWidgets(
      'لقطة $name',
      (tester) async {
        await pumpApp(tester, size, tab, dataDir: dataDir);
        await _shot(tester, name);
      },
      skip: !enabled || (only != null && only != name),
    );
  }

  // موبايل عادي 390×844 منطقي
  shotTest('home-portrait', const Size(1170, 2532), 0);
  shotTest('chart-portrait', const Size(1170, 2532), 1);
  shotTest('settings-portrait', const Size(1170, 2532), 3);
  // نفس الموبايل بالعرض 844×390
  shotTest('home-landscape', const Size(2532, 1170), 0);
  shotTest('experiments-portrait', const Size(1170, 2532), 2,
      dataDir: seedExperiments());
}
