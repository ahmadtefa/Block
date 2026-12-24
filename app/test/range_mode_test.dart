// شريط الفترة في صفحة الرسم + حفظ الاختيار
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/chart.dart';
import 'package:insulation_rig/chart_page.dart';
import 'package:insulation_rig/main.dart';
import 'package:insulation_rig/settings_page.dart';
import 'package:insulation_rig/prefs.dart';

import 'fixtures.dart';

void main() {
  group('حفظ الاختيار', () {
    test('بيرجع زي ما اتحفظ', () async {
      final dir = Directory.systemTemp.createTempSync('prefs');
      final store = UiPrefsStore(dir);
      expect((await store.load()).rangeHours, 24);
      await store.save(const UiPrefs(rangeHours: 6, experimentMode: true));
      final back = await store.load();
      expect(back.rangeHours, 6);
      expect(back.experimentMode, isTrue);
      dir.deleteSync(recursive: true);
    });

    test('ملف تالف بيرجع الافتراضي', () async {
      final dir = Directory.systemTemp.createTempSync('prefs2');
      File('${dir.path}/ui_prefs.json').writeAsStringSync('{مش JSON');
      final back = await UiPrefsStore(dir).load();
      expect(back.rangeHours, 24);
      expect(back.experimentMode, isFalse);
      dir.deleteSync(recursive: true);
    });
  });

  group('شريط الفترة', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(InsulationRigApp(
        autoPoll: false,
        initialTab: 1,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('الأربع اختيارات موجودة وفوق صفحة الرسم', (tester) async {
      await pump(tester);
      expect(find.text('6 ساعة'), findsWidgets);
      expect(find.text('12 ساعة'), findsWidgets);
      expect(find.text('24 ساعة'), findsWidgets);
      expect(find.text('التجربة'), findsWidgets);
      // الافتراضي ٢٤ ساعة (الشريط فوق في أول الصفحة)
      expect(find.textContaining('آخر 24 ساعة'), findsWidgets);
    });

    testWidgets('اختيار ٦ ساعات بيغيّر التحليل نفسه مش الرسم بس',
        (tester) async {
      await pump(tester);
      final list = find
          .descendant(
              of: find.byType(ChartPage), matching: find.byType(Scrollable))
          .first;

      await tester.dragUntilVisible(
          find.byType(TempChart), list, const Offset(0, -300));
      final before = tester.widget<TempChart>(find.byType(TempChart));
      expect(before.rangeHours, 24);
      expect(before.samples.length, 288);

      // نرجع لفوق ونختار ٦ ساعات
      await tester.dragUntilVisible(
          find.text('6 ساعة'), list, const Offset(0, 300));
      await tester.tap(find.text('6 ساعة').first);
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
          find.byType(TempChart), list, const Offset(0, -300));

      final after = tester.widget<TempChart>(find.byType(TempChart));
      expect(after.rangeHours, 6);
      // التحليل بقى على ٦ ساعات: ٧٢ قراية بدل ٢٨٨
      expect(after.samples.length, inInclusiveRange(70, 73));
    });

    testWidgets('الاختيار بيتزامن مع صفحة الإعدادات', (tester) async {
      await pump(tester);
      await tester.tap(find.text('12 ساعة').first);
      await tester.pumpAndSettle();
      // نروح للإعدادات — لازم تقول نفس الفترة
      await tester.tap(find.text('الإعدادات').last);
      await tester.pumpAndSettle();
      final list = find
          .descendant(
              of: find.byType(SettingsPage), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
          find.textContaining('بيغطي آخر 12 ساعة'), 200,
          scrollable: list);
      expect(find.textContaining('بيغطي آخر 12 ساعة'), findsOneWidget);
    });

    testWidgets('«التجربة» من غير أي تجربة محفوظة مش بيتفعّل', (tester) async {
      await pump(tester);
      final chip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('التجربة').first,
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(chip.onSelected, isNull);
    });
  });
}
