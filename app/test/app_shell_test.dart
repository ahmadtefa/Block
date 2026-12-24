// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/chart.dart';
import 'package:insulation_rig/api.dart';
import 'package:insulation_rig/compare.dart';
import 'package:insulation_rig/experiment.dart';
import 'package:insulation_rig/experiments_page.dart';
import 'package:insulation_rig/theme.dart';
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
    expect(find.text('مين أبعد عن الجو وأبطأ تغيّرًا؟'), findsOneWidget);
    expect(find.textContaining('الفوم أبعد عن الجو وأبطأ تغيّرًا'),
        findsOneWidget);
    expect(find.textContaining('تخفيض تذبذب'), findsWidgets);
    expect(find.text('تخفيض تذبذب الجو'), findsNWidgets(2));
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

  testWidgets('درجات-ساعة ظاهرة في صفحة الرسم', (tester) async {
    await pumpApp(tester);
    await openTab(tester, 'الرسم');
    expect(find.text('درجات-ساعة فوق ٢٦°'), findsOneWidget);
    expect(find.text('درجة-ساعة'), findsNWidgets(3));
  });

  testWidgets('حساس واقف: تحذير واضح في صفحة القرايات', (tester) async {
    final start = DateTime(2026, 12, 24, 0, 0);
    final samples = [
      for (var i = 0; i < 48; i++)
        Sample(
          rawTime: fmtDeviceTime(start.add(Duration(minutes: 5 * i))),
          boot: 1,
          foam: 28.0,
          normal: 30 + i * 0.1,
          ambient: 33 + i * 0.15,
        ),
    ];
    tester.view.physicalSize = portrait;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(InsulationRigApp(
      themeMode: ThemeMode.dark,
      autoPoll: false,
      initialReading: dummyReading(),
      initialHistory: History(
        intervalSeconds: 300,
        clock: 'NTP',
        firmware: '1.1',
        samples: samples,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('حساس واقف'), findsOneWidget);
    expect(find.textContaining('القراية مش بتتغير خالص'), findsOneWidget);
  });

  testWidgets('صفحة التجارب: قائمة، اختيار، ومقارنة اتنين', (tester) async {
    final a = Experiment(
      id: '1',
      name: 'تجربة الفوم',
      startedAt: DateTime(2026, 12, 23, 8),
      endedAt: DateTime(2026, 12, 23, 20),
    );
    final b = Experiment(
      id: '2',
      name: 'تجربة العادي',
      startedAt: DateTime(2026, 12, 22, 8),
      endedAt: DateTime(2026, 12, 22, 20),
    );
    var selected = null as Experiment?;
    var comparing = false;
    Experiment? cmpA;
    Experiment? cmpB;
    var started = false;

    final history = dummyHistory().samples;
    RigComparison analysis(Experiment e) =>
        compareSamples(history, intervalSeconds: 300);

    tester.view.physicalSize = portrait;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: darkTheme(),
      locale: const Locale('ar'),
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: ExperimentsPage(
            experiments: [a, b],
            selected: selected,
            storeReady: true,
            storeError: null,
            onStart: () => setState(() => started = true),
            onStop: () {},
            onSelect: (e) => setState(() => selected = e),
            onRename: (e, n) {},
            onDelete: (e) {},
            analysisOf: analysis,
            comparing: comparing,
            compareA: cmpA,
            compareB: cmpB,
            onToggleCompare: () => setState(() => comparing = !comparing),
            onPickCompare: (e) => setState(() {
              if (cmpA?.id == e.id) {
                cmpA = null;
              } else if (cmpB?.id == e.id) {
                cmpB = null;
              } else if (cmpA == null) {
                cmpA = e;
              } else {
                cmpB = e;
              }
            }),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('التجربة الحالية'), findsOneWidget);
    expect(find.text('تجربة الفوم'), findsOneWidget);
    expect(find.text('تجربة العادي'), findsOneWidget);

    // زر «ابدأ تجربة» بيشتغل
    await tester.tap(find.text('ابدأ تجربة'));
    await tester.pumpAndSettle();
    expect(started, isTrue);

    // اختيار تجربة للتحليل
    await tester.tap(find.text('تجربة الفوم'));
    await tester.pumpAndSettle();
    expect(selected?.id, '1');

    // مقارنة اتنين
    await tester.tap(find.text('قارن اتنين'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة الفوم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة العادي'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مقارنة: تجربة الفوم مقابل تجربة العادي'),
        findsOneWidget);
    expect(find.text('الفرق'), findsOneWidget);
  });

  testWidgets('حساس مفصول بيظهر عليه «مفصول»', (tester) async {
    await pumpApp(tester, disconnectedSensor: true);
    expect(find.text('مفصول'), findsOneWidget);
    expect(find.textContaining('حساس مفصول'), findsOneWidget);
  });
}
