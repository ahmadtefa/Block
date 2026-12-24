// ISO 13786: تحقق من التنفيذ بأرقام مرجعية
//
// الأرقام المرجعية دي اتولدت من تنفيذ Python مستقل لنفس معادلات ISO 13786
// (14، 17، 18، 24، 25، 26) بنفس ترتيب المصفوفات اللي بيستخدمه
// pyiso13786 (AGeissler/pyiso13786، construction.py)، والكود هنا طلع نفس
// الأرقام بالحرف على التلات حالات.
// وحالة U بتاعت حيطة becalib المنشورة (R = 2.114 → U = 0.473) اتأكدت برضه.
import 'package:flutter_test/flutter_test.dart';
import 'package:insulation_rig/iso13786.dart';

const _plaster = Layer(
  name: 'محارة',
  thickness: 0.02,
  lambda: 0.72,
  density: 1800,
  specificHeat: 840,
);

void main() {
  group('ISO 13786 — القيمة النظرية', () {
    test('U لحيطة 0.44م بمقاومة 2.114 = 0.473 (زي مثال becalib)', () {
      // نفس المقاومة الكلية: Rsi + طبقات + Rse = 2.114
      const layers = [
        Layer(
            name: 'طبقة',
            thickness: 0.44,
            lambda: 0.2263,
            density: 1000,
            specificHeat: 1000),
      ];
      final r = const Iso13786(layers).compute();
      expect(r.totalResistance, closeTo(2.114, 0.002));
      expect(r.u, closeTo(0.473, 0.002));
    });

    test('حيطة خرسانة/فراغ/خرسانة 0.44م: f وΔt', () {
      const layers = [
        Layer(name: 'خرسانة ١', thickness: 0.1275, lambda: 1.8, density: 2400, specificHeat: 1000),
        Layer(name: 'فراغ', thickness: 0.185, lambda: 0.6, density: 1200, specificHeat: 1000),
        Layer(name: 'خرسانة ٢', thickness: 0.1275, lambda: 1.8, density: 2400, specificHeat: 1000),
      ];
      final r = const Iso13786(layers).compute();
      expect(r.u, closeTo(1.6129, 0.001));
      expect(r.periodicTransmittance, closeTo(0.2174, 0.001));
      expect(r.decrementFactor, closeTo(0.1348, 0.001));
      expect(r.timeShiftHours, closeTo(13.27, 0.02));
    });

    test('طوب رغوي 20 سم + محارة: f عالي وإزاحة 7.5 ساعة', () {
      final r = Iso13786([kFoamBrickLayer, _plaster]).compute();
      expect(r.u, closeTo(0.6907, 0.001));
      expect(r.periodicTransmittance, closeTo(0.3522, 0.001));
      expect(r.decrementFactor, closeTo(0.5099, 0.001));
      expect(r.timeShiftHours, closeTo(7.475, 0.02));
    });

    test('طوب عادي 25 سم + محارة: f أقل من الرغوي وإزاحة 8.76 ساعة', () {
      final r = Iso13786([kNormalBrickLayer, _plaster]).compute();
      expect(r.u, closeTo(1.6275, 0.001));
      expect(r.decrementFactor, closeTo(0.3475, 0.001));
      expect(r.timeShiftHours, closeTo(8.759, 0.02));
    });

    test('إزاحة الزمن دايمًا بين ٠ و٢٤ ساعة', () {
      for (final layers in [
        [kFoamBrickLayer],
        [kNormalBrickLayer],
        [kFoamBrickLayer, _plaster],
        [kNormalBrickLayer, _plaster],
      ]) {
        final r = Iso13786(layers).compute();
        expect(r.timeShiftHours, greaterThanOrEqualTo(0));
        expect(r.timeShiftHours, lessThan(24));
      }
    });

    test('نسبة العزل النظرية = (١ − f) × ١٠٠', () {
      final r = Iso13786([kFoamBrickLayer, _plaster]).compute();
      expect(r.insulationPercent, closeTo((1 - r.decrementFactor) * 100, 1e-9));
    });

    test('الحيطة الأتقل بتعزل أكتر (f أقل)', () {
      final light = Iso13786([kFoamBrickLayer]).compute();
      final heavy = Iso13786([kNormalBrickLayer]).compute();
      expect(heavy.decrementFactor, lessThan(light.decrementFactor));
    });

    test('الطبقات بتتحفظ وتترجع زي ما هي', () {
      final l = kFoamBrickLayer;
      final back = Layer.fromJson(l.toJson());
      expect(back.thickness, l.thickness);
      expect(back.lambda, l.lambda);
      expect(back.density, l.density);
      expect(back.specificHeat, l.specificHeat);
    });

    test('المقارنة على نفس السمك: الفوم بيكسب في U والعادي في التخميد', () {
      final c = compareWalls(foam: kFoamBrickLayer, normal: kNormalBrickLayer);
      expect(c.sharedThickness, 0.20);
      expect(c.staticWinner, 'الفوم');
      expect(c.foamShared.u, lessThan(c.normalShared.u));
      expect(c.dampingWinner, 'الطوب العادي');
      expect(c.normalShared.decrementFactor,
          lessThan(c.foamShared.decrementFactor));
      expect(c.sameThicknessNote, contains('بنفس السمك'));
      expect(c.sameThicknessNote, contains('الكتلة'));
    });

    test('الحيطة الافتراضية لكل نوع فيها طبقة الطوب + محارة', () {
      expect(defaultWallFor(foam: true).first.name, contains('رغوي'));
      expect(defaultWallFor(foam: false).first.name, contains('عادي'));
      expect(defaultWallFor(foam: true).length, 2);
    });
  });
}
