// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/chart.dart';
import 'package:insulation_rig/main.dart';

import 'fixtures.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    required ThemeMode mode,
    bool disconnectedSensor = false,
  }) async {
    // مقاس موبايل حقيقي بدل 800×600 الافتراضي
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(InsulationRigApp(
      themeMode: mode,
      autoPoll: false,
      initialReading: dummyReading(foam: disconnectedSensor ? null : 28.4),
      initialHistory: dummyHistory(),
    ));
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('الشاشة الرئيسية بترسم كاملة — $mode', (tester) async {
      await pumpApp(tester, mode: mode);

      // العنوان وكروت الحساسات
      expect(find.text('قياس عزل الطوب'), findsOneWidget);
      // الكارت + مفتاح الرسم — الاسم بيتكرر مرتين
      expect(find.text('غرفة الفوم'), findsWidgets);
      expect(find.text('غرفة الطوب العادي'), findsWidgets);
      expect(find.text('الهوا بره'), findsWidgets);

      // القراية والرسم والنتيجة
      expect(find.text('28.4°'), findsOneWidget);
      expect(find.byType(TempChart), findsOneWidget);

      // أزرار الوضع الحي والتصدير والتحديث
      expect(find.text('إيقاف'), findsOneWidget);
      expect(find.text('متصل بالجهاز'), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf_outlined), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsOneWidget);

      // اختيار الفترة 6 / 12 / 24
      expect(find.text('6 س'), findsOneWidget);
      expect(find.text('12 س'), findsOneWidget);
      expect(find.text('24 س'), findsOneWidget);

      // كارت النتيجة تحت الرسم — ننزل ليه
      await tester.scrollUntilVisible(
        find.text('النتيجة'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('النتيجة'), findsOneWidget);
      expect(find.textContaining('الفوم بيعزل أحسن'), findsOneWidget);
      expect(find.text('تأخير ذروة الفوم'), findsOneWidget);
    });
  }

  testWidgets('حساس مفصول بيظهر عليه «مفصول»', (tester) async {
    await pumpApp(tester, mode: ThemeMode.light, disconnectedSensor: true);
    expect(find.text('مفصول'), findsOneWidget);
    expect(find.textContaining('حساس مفصول'), findsOneWidget);
  });

  testWidgets('تغيير الفترة بيرسم من جديد', (tester) async {
    await pumpApp(tester, mode: ThemeMode.light);
    await tester.tap(find.text('6 س'));
    await tester.pumpAndSettle();
    expect(find.textContaining('آخر 6 ساعة'), findsOneWidget);
    expect(find.byType(TempChart), findsOneWidget);
  });
}
