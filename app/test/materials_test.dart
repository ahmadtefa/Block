// أنواع الطوب: القايمة، القيم المرجعية، والتحويل لطبقات
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/iso13786.dart';
import 'package:insulation_rig/main.dart';
import 'package:insulation_rig/materials.dart';
import 'package:insulation_rig/prefs.dart';
import 'package:insulation_rig/settings_page.dart';

import 'fixtures.dart';

void main() {
  group('قايمة أنواع الطوب', () {
    test('الأنواع المطلوبة موجودة وبالترتيب', () {
      final labels = kWallMaterials.map((m) => m.label).toList();
      expect(labels.first, contains('طوب رغوي'));
      expect(labels, contains('بلوك رغوي'));
      expect(labels, contains('بلوك سمالوط'));
      expect(labels, contains('بلوك أبيض خفيف (AAC 400)'));
      expect(labels, contains('بلوك أسمنتي'));
      expect(labels, contains('طوب طيني'));
      expect(labels.length, greaterThanOrEqualTo(5));
    });

    test('بلوك سمالوط: قيمه غير معروفة ومفيش أرقام مخترعة', () {
      final m = materialById('samalout_published')!;
      expect(m.label, 'بلوك سمالوط');
      expect(m.unknown, isTrue);
      expect(m.note, contains('غير معروفة'));
      expect(m.note ?? '', isNot(contains('shamlangroup')));
    });

    test('بلوك رغوي (المقاس): 600 كجم/م³ وλ 0.18 من قياس الطوبة', () {
      final m = materialById('samalout_white')!;
      expect(m.label, 'بلوك رغوي');
      expect(m.density, 600);
      expect(m.lambda, 0.18);
      expect(m.specificHeat, 1000);
      expect(m.defaultThickness, 0.20);
      expect(m.note, isNotNull);
      expect(m.note, contains('١٤.٤'));
      expect(m.note, contains('٦٠٠'));
    });

    test('كل نوع ليه قيم معقولة', () {
      for (final m in kWallMaterials) {
        if (m.unknown) continue; // النوع غير المعروف مالوش أرقام
        expect(m.lambda, greaterThan(0.02));
        expect(m.lambda, lessThan(2.0));
        expect(m.density, greaterThan(300));
        expect(m.density, lessThan(2400));
        expect(m.specificHeat, greaterThan(500));
        expect(m.defaultThickness, greaterThanOrEqualTo(0.05));
      }
    });
  });

  group('خصائص الطوب في الإعدادات', () {
    test('الافتراضي: فوم = بلوك أبيض خفيف، عادي = طوب طفلي', () {
      const c = WallConfig();
      expect(c.foamMaterial, kDefaultFoamMaterial);
      expect(c.foamType.label, contains('خفيف'));
      expect(c.normalType.label, contains('طفلي'));
      expect(c.foam.thickness, 0.20);
      expect(c.normal.thickness, 0.25);
    });

    test('اختيار نوع + سمك بيغيّر الحساب النظري', () {
      const aac = WallConfig(foamMaterial: 'aac400', foamThickness: 0.20);
      const cement = WallConfig(foamMaterial: 'cement_block', foamThickness: 0.20);
      final a = compareWalls(foam: aac.foam, normal: aac.normal);
      final b = compareWalls(foam: cement.foam, normal: cement.normal);
      // البلوك الأسمنتي أعلى توصيلًا → U أعلى (عزل ثابت أقل)
      expect(b.foamOwn.u, greaterThan(a.foamOwn.u));
      // والسمك بيغيّر النتيجة كمان
      const thin = WallConfig(foamMaterial: 'aac400', foamThickness: 0.10);
      final c = compareWalls(foam: thin.foam, normal: thin.normal);
      expect(c.foamOwn.u, greaterThan(a.foamOwn.u));
    });

    test('التعديل المتقدم بيغلب قيم النوع', () {
      const c = WallConfig(foamLambda: 0.30, foamDensity: 800, foamCp: 900);
      expect(c.foam.lambda, 0.30);
      expect(c.foam.density, 800);
      expect(c.foam.specificHeat, 900);
      // من غير تعديل: قيم النوع
      expect(const WallConfig().foam.lambda,
          materialById(kDefaultFoamMaterial)!.lambda);
    });

    test('بيتحفظ ويترجع زي ما هو', () {
      const c = WallConfig(
        foamMaterial: 'samalout_white',
        foamThickness: 0.22,
        normalMaterial: 'clay_brick',
        normalThickness: 0.30,
        plasterThickness: 0.025,
        normalLambda: 0.55,
      );
      final back = WallConfig.fromJson(c.toJson());
      expect(back.foamMaterial, 'samalout_white');
      expect(back.foamThickness, 0.22);
      expect(back.normalMaterial, 'clay_brick');
      expect(back.normalThickness, 0.30);
      expect(back.plasterThickness, 0.025);
      expect(back.normalLambda, 0.55);
    });

    testWidgets('الإعدادات بتعرض النوع والسمك بس — التفاصيل جوه «متقدم»',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(InsulationRigApp(
        autoPoll: false,
        initialTab: 3,
        initialReading: dummyReading(),
        initialHistory: dummyHistory(),
      ));
      await tester.pumpAndSettle();

      final list = find
          .descendant(
              of: find.byType(SettingsPage), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
          find.text('خصائص الطوب (الحساب النظري)'), 250,
          scrollable: list);

      // النوع والسمك ظاهرين
      expect(find.text('خصائص الطوب (الحساب النظري)'), findsOneWidget);
      expect(find.text('غرفة الفوم'), findsWidgets);
      expect(find.text('السمك (سم)'), findsNWidgets(2));
      // والقيم التفصيلية مخفية تحت «متقدم»
      expect(find.text('متقدم'), findsOneWidget);
      expect(find.text('توصيل الفوم λ (W/m·K)'), findsNothing);
    });
  });
}
