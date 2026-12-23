// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/chart.dart';
import 'package:insulation_rig/main.dart';

import 'fixtures.dart';

void main() {
  // مقاس موبايل عادي: 390×844 منطقي (iPhone 12/13/14 وأمثاله)
  const portrait = Size(1170, 2532);
  const landscape = Size(2532, 1170);

  Future<void> pumpApp(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.dark,
    Size size = portrait,
    bool disconnectedSensor = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(InsulationRigApp(
      themeMode: mode,
      autoPoll: false,
      initialReading: dummyReading(foam: disconnectedSensor ? null : 28.4),
      initialHistory: dummyHistory(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    testWidgets('الصفحة الأولى بتعرض القرايات بس — $mode', (tester) async {
      await pumpApp(tester, mode: mode);

      // العنوان
      expect(find.text('قياس عزل الطوب'), findsOneWidget);

      // التلات بطاقات بأسماء الحساسات وأرقامها
      expect(find.text('غرفة الفوم'), findsOneWidget);
      expect(find.text('غرفة الطوب العادي'), findsOneWidget);
      expect(find.text('الهوا بره'), findsOneWidget);
      expect(find.text('28.4°'), findsOneWidget);
      expect(find.text('31.2°'), findsOneWidget);
      expect(find.text('34.0°'), findsOneWidget);

      // مفيش رسم ولا إعدادات في الصفحة دي
      expect(find.byType(TempChart), findsNothing);
      expect(find.text('عنوان الجهاز'), findsNothing);
      expect(find.text('النتيجة'), findsNothing);

      // حالة الاتصال والتحديث
      expect(find.text('متصل بالجهاز'), findsOneWidget);
      expect(find.byIcon(Icons.refresh), findsWidgets);

      // التنقل من تحت بتلات أيقونات
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('القرايات'), findsOneWidget);
      expect(find.text('الرسم'), findsOneWidget);
      expect(find.text('الإعدادات'), findsOneWidget);
    });
  }

  testWidgets('صفحة الرسم فيها الرسم والنتيجة', (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'الرسم');

    // قسم المقارنة أول حاجة في الصفحة (قبل الرسم)
    expect(find.text('مين بيعزل أحسن؟'), findsOneWidget);
    expect(find.textContaining('نسبة العزل'), findsWidgets);
    expect(find.text('نسبة العزل من تغيّر الجو'), findsNWidgets(2));
    expect(find.text('معدل التغير'), findsNWidgets(2));
    expect(find.text('بطء الاستجابة'), findsNWidgets(2));

    await tester.scrollUntilVisible(
      find.byType(TempChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(TempChart), findsOneWidget);
    expect(find.text('الرسم البياني'), findsOneWidget);
    expect(find.textContaining('آخر 24 ساعة'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('النتيجة'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('النتيجة'), findsOneWidget);
    expect(find.textContaining('الفوم بيعزل أحسن'), findsOneWidget);
    expect(find.text('تأخير ذروة الفوم'), findsOneWidget);

    // زرار تصدير PDF في شريط الصفحة دي
    expect(find.byIcon(Icons.picture_as_pdf_outlined), findsWidgets);
  });

  testWidgets('صفحة الإعدادات فيها عنوان الجهاز ومدة التحديث والفترة', (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'الإعدادات');

    expect(find.text('عنوان الجهاز'), findsOneWidget);
    expect(find.text('اتصال'), findsOneWidget);
    expect(find.text('مدة التحديث'), findsOneWidget);
    expect(find.text('2 ثانية'), findsOneWidget);
    expect(find.text('الفترة الزمنية للرسم'), findsOneWidget);
    expect(find.text('6 ساعة'), findsOneWidget);
    expect(find.text('12 ساعة'), findsOneWidget);
    expect(find.text('24 ساعة'), findsOneWidget);
    expect(find.text('الوضع الحي'), findsOneWidget);

    // تغيير الفترة من الإعدادات بيغيّر الرسم
    await tester.tap(find.text('6 ساعة'));
    await tester.pumpAndSettle();
    await openTab(tester, 'الرسم');
    await tester.scrollUntilVisible(
      find.byType(TempChart),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('آخر 6 ساعة'), findsOneWidget);
    expect(find.byType(TempChart), findsOneWidget);
  });

  testWidgets('العرض الأفقي بيرتّب البطاقات جنب بعض', (tester) async {
    await pumpApp(tester, size: landscape);

    final foam = tester.getRect(find.text('غرفة الفوم'));
    final normal = tester.getRect(find.text('غرفة الطوب العادي'));
    final ambient = tester.getRect(find.text('الهوا بره'));

    // كلهم على نفس السطر (نفس الارتفاع) وبعرض مختلف
    expect((foam.center.dy - normal.center.dy).abs(), lessThan(2));
    expect((normal.center.dy - ambient.center.dy).abs(), lessThan(2));
    expect(foam.center.dx, isNot(closeTo(normal.center.dx, 10)));
    expect(normal.center.dx, isNot(closeTo(ambient.center.dx, 10)));

    // الرقم لسه ظاهر في العرض الأفقي
    expect(find.text('28.4°'), findsOneWidget);
  });

  testWidgets('العرض الطولي بيرتّب البطاقات تحت بعض', (tester) async {
    await pumpApp(tester);

    final foam = tester.getRect(find.text('غرفة الفوم'));
    final normal = tester.getRect(find.text('غرفة الطوب العادي'));

    // نفس العمود وارتفاع مختلف
    expect((foam.center.dx - normal.center.dx).abs(), lessThan(2));
    expect(normal.center.dy, greaterThan(foam.center.dy + 40));
  });

  testWidgets('حساس مفصول بيظهر عليه «مفصول»', (tester) async {
    await pumpApp(tester, disconnectedSensor: true);
    expect(find.text('مفصول'), findsOneWidget);
    expect(find.textContaining('حساس مفصول'), findsOneWidget);
  });
}
