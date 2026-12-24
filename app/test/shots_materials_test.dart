import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/main.dart';

import 'fixtures.dart';

const Key kShotKey = ValueKey('shot-root');
const String _fonts = '/tmp/flutter/bin/cache/artifacts/material_fonts';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File(f);
      if (!file.existsSync()) continue;
      loader.addFont(Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)));
      any = true;
    }
    if (any) await loader.load();
  }

  await load('NotoNaskhArabic', const [
    'assets/fonts/NotoNaskhArabic-Regular.ttf',
    'assets/fonts/NotoNaskhArabic-Bold.ttf',
  ]);
  await load('Roboto', const ['$_fonts/Roboto-Regular.ttf', '$_fonts/Roboto-Bold.ttf']);
  await load('MaterialIcons', const ['$_fonts/MaterialIcons-Regular.otf']);
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(kShotKey));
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

  Directory seed(String foam) {
    final dir = Directory.systemTemp.createTempSync('shots-mat');
    File('${dir.path}/ui_prefs.json').writeAsStringSync('''
{"range_hours":24,"experiment_mode":false,"walls":{"foam_material":"$foam","foam_thickness":0.2,"normal_material":"solid_brick","normal_thickness":0.25,"plaster_thickness":0.02}}
''');
    return dir;
  }

  Future<void> pump(WidgetTester tester, int tab, Directory dir) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: kShotKey,
      child: InsulationRigApp(
        autoPoll: false,
        initialTab: tab,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
        dataDir: dir,
      ),
    ));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('لقطة materials-list', timeout: const Timeout(Duration(seconds: 40)), (tester) async {
    await pump(tester, 3, seed('samalout_published'));
    final dd = find.byType(DropdownButtonFormField<String>);
    for (var i = 0; i < 12 && dd.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    }
    expect(dd, findsWidgets);
    await tester.ensureVisible(dd.first);
    await tester.pumpAndSettle();
    await tester.tap(dd.first);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await _shot(tester, 'materials-list');
  }, skip: !enabled || (only != null && only != 'materials-list'));

  testWidgets('لقطة samalout-calc', timeout: const Timeout(Duration(seconds: 40)), (tester) async {
    await pump(tester, 1, seed('samalout_published'));
    final target = find.textContaining('المتوقع نظريًا');
    for (var i = 0; i < 12 && target.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(target, findsWidgets);
    await tester.ensureVisible(target.first);
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, 'samalout-calc');
  }, skip: !enabled || (only != null && only != 'samalout-calc'));
}
