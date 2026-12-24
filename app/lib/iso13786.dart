// ============================================================
// iso13786.dart — الخصائص الحرارية الدورية للحيط (ISO 13786:2017)
// ------------------------------------------------------------
// بتحسب القيمة النظرية اللي المفروض تتقاس:
//   • U  = مُعامل الانتقال الحراري (W/m²K)
//   • |Y12| = مُعامل الانتقال الحراري الدوري
//   • f  = مُعامل التخفيض (Decrement Factor) = |Y12| / U
//   • Δt = إزاحة الزمن بالساعات (time shift)
//
// المصدر: ISO 13786:2017 (البنود 7 و8) — وطريقة الحساب زي ما هي منفذة
// في pyiso13786 (AGeissler/pyiso13786، ملف construction.py):
//   δ = sqrt(λ·T / (π·ρ·cp))            (11)  عمق النفاذية الدورية
//   ξ = d / δ                            (13)
//   W11 = W22 = cosh ξ·cos ξ + i·sinh ξ·sin ξ            (14)
//   W12 = −(δ/2λ)·[(sinh ξ cos ξ + cosh ξ sin ξ)
//                   + i(cosh ξ sin ξ − sinh ξ cos ξ)]    (14)
//   W21 = −(λ/δ)·[(sinh ξ cos ξ − cosh ξ sin ξ)
//                  + i(sinh ξ cos ξ + cosh ξ sin ξ)]     (14)
//   Z = W_N · … · W_1, ثم Z = Zse · Z · Zsi  (17)(18)
//   U = 1 / (Rsi + Σ d/λ + Rse)           (ISO 6946)
//   Y12 = −1 / Z12                        (24)
//   f = |Y12| / U                         (25)
//   Δt = arg(Z12) · T / (2π)              (26)
// ============================================================

import 'dart:math' as math;

/// مقاومة السطح الداخلي (m²K/W) — حيطة، ISO 6946
const double kRsiWall = 0.13;

/// مقاومة السطح الخارجي (m²K/W) — حيطة، ISO 6946
const double kRseWall = 0.04;

/// مدة الدورة: ٢٤ ساعة بالثواني
const double kPeriodSeconds = 24 * 3600;

/// عدد مركب بسيط (مش محتاجين مكتبة)
class Cx {
  final double re;
  final double im;
  const Cx(this.re, [this.im = 0]);

  Cx operator +(Cx o) => Cx(re + o.re, im + o.im);
  Cx operator -(Cx o) => Cx(re - o.re, im - o.im);
  Cx operator *(Cx o) => Cx(re * o.re - im * o.im, re * o.im + im * o.re);
  Cx operator /(Cx o) {
    final d = o.re * o.re + o.im * o.im;
    return Cx((re * o.re + im * o.im) / d, (im * o.re - re * o.im) / d);
  }

  Cx scale(double k) => Cx(re * k, im * k);
  double get abs2 => re * re + im * im;
  double get abs => math.sqrt(abs2);
  double get arg => math.atan2(im, re);

  @override
  String toString() => '${re.toStringAsFixed(4)}'
      '${im < 0 ? '-' : '+'}${im.abs().toStringAsFixed(4)}i';
}

/// مصفوفة ٢×٢ مركبة
class M2 {
  final Cx a, b, c, d;
  const M2(this.a, this.b, this.c, this.d);

  static const M2 identity = M2(Cx(1), Cx(0), Cx(0), Cx(1));

  M2 operator *(M2 o) => M2(
        a * o.a + b * o.c,
        a * o.b + b * o.d,
        c * o.a + d * o.c,
        c * o.b + d * o.d,
      );
}

/// طبقة واحدة في الحيطة
class Layer {
  /// الاسم اللي بيتعرض للمستخدم
  final String name;

  /// السمك بالمتر
  final double thickness;

  /// التوصيل الحراري W/(m·K)
  final double lambda;

  /// الكثافة كجم/م³
  final double density;

  /// الحرارة النوعية J/(kg·K)
  final double specificHeat;

  const Layer({
    required this.name,
    required this.thickness,
    required this.lambda,
    required this.density,
    required this.specificHeat,
  });

  /// المقاومة الحرارية m²K/W
  double get resistance => thickness / lambda;

  /// السعة الحرارية للمساحة J/(m²K)
  double get arealCapacity => thickness * density * specificHeat;

  /// الكتلة السطحية كجم/م²
  double get surfaceMass => thickness * density;

  /// عمق النفاذية الدورية بالمتر (ISO 13786 eq. 11)
  double get penetrationDepth => math.sqrt(
        lambda * kPeriodSeconds / (math.pi * density * specificHeat),
      );

  /// ξ = d / δ (eq. 13)
  double get xi => thickness / penetrationDepth;

  Map<String, dynamic> toJson() => {
        'name': name,
        'thickness': thickness,
        'lambda': lambda,
        'density': density,
        'specific_heat': specificHeat,
      };

  factory Layer.fromJson(Map<String, dynamic> j) => Layer(
        name: '${j['name'] ?? ''}',
        thickness: (j['thickness'] as num?)?.toDouble() ?? 0.1,
        lambda: (j['lambda'] as num?)?.toDouble() ?? 0.5,
        density: (j['density'] as num?)?.toDouble() ?? 1000,
        specificHeat: (j['specific_heat'] as num?)?.toDouble() ?? 1000,
      );
}

/// نتيجة الحساب النظري
class Iso13786Result {
  final double u; // W/(m²K)
  final double periodicTransmittance; // |Y12|
  final double decrementFactor; // f
  final double timeShiftHours; // Δt (إزاحة الزمن بالساعات، ٠..٢٤)
  final double rawPhaseHours; // الطور الخام لـZ12
  final double totalResistance;
  final double thickness;

  const Iso13786Result({
    required this.u,
    required this.periodicTransmittance,
    required this.decrementFactor,
    required this.timeShiftHours,
    required this.rawPhaseHours,
    required this.totalResistance,
    required this.thickness,
  });

  /// نسبة العزل النظرية من نفس التعريف المستخدم في القياس:
  /// نسبة العزل = (١ − f) × ١٠٠  (f = مدى حرارة الغرفة ÷ مدى حرارة الجو)
  double get insulationPercent => (1 - decrementFactor) * 100;
}

/// حساب الحيطة كاملة
class Iso13786 {
  final List<Layer> layers;
  final double rsi;
  final double rse;

  const Iso13786(this.layers, {this.rsi = kRsiWall, this.rse = kRseWall});

  double get totalResistance =>
      rsi + layers.fold(0.0, (s, l) => s + l.resistance) + rse;

  double get uValue => 1 / totalResistance;

  double get thickness => layers.fold(0.0, (s, l) => s + l.thickness);

  /// مصفوفة الطبقة (eq. 14)
  M2 layerMatrix(Layer l) {
    final xi = l.xi;
    final delta = l.penetrationDepth;
    final ch = _cosh(xi), sh = _sinh(xi);
    final cs = math.cos(xi), sn = math.sin(xi);

    final w11 = Cx(ch * cs, sh * sn);
    final w12 = Cx(
      -(delta / (2 * l.lambda)) * (sh * cs + ch * sn),
      -(delta / (2 * l.lambda)) * (ch * sn - sh * cs),
    );
    final w21 = Cx(
      -(l.lambda / delta) * (sh * cs - ch * sn),
      -(l.lambda / delta) * (sh * cs + ch * sn),
    );
    return M2(w11, w12, w21, w11);
  }

  /// Z = Zse · (W_N · … · W_1) · Zsi  (eq. 17, 18)
  M2 constructionMatrix({bool withSurfaces = true}) {
    var z = layers.isEmpty ? M2.identity : layerMatrix(layers.last);
    for (var i = layers.length - 2; i >= 0; i--) {
      z = z * layerMatrix(layers[i]);
    }
    if (!withSurfaces) return z;
    final zsi = M2(Cx(1), Cx(-rsi), Cx(0), Cx(1));
    final zse = M2(Cx(1), Cx(-rse), Cx(0), Cx(1));
    return zse * z * zsi;
  }

  Iso13786Result compute() {
    final z = constructionMatrix();
    final y12 = (Cx(-1) / z.b); // Y12 = −1/Z12  (eq. 24)
    final f = y12.abs / uValue; // f = |Y12| / U  (eq. 25)
    // eq. 26: Δt = (T/2π)·arg(Y12)، و Y12 = −1/Z12 فإزاحة الطور π.
    // بنطبّعها على ٠..٢٤ ساعة.
    final raw = z.b.arg * 24 / (2 * math.pi);
    final dt = ((raw + 12) % 24 + 24) % 24;
    return Iso13786Result(
      u: uValue,
      periodicTransmittance: y12.abs,
      decrementFactor: f,
      timeShiftHours: dt,
      rawPhaseHours: raw,
      totalResistance: totalResistance,
      thickness: thickness,
    );
  }
}

double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;

// ============================================================
// القيم المرجعية الافتراضية لكل نوع حيطة
// ------------------------------------------------------------
// دي قيم مواد مرجعية من جداول ISO 10456 / ISO 13786 (مش مقاسة على
// حيطة أحمد). المستخدم يقدر يعدّلها من الإعدادات.
// ============================================================

/// الطوب الرغوي (AAC) — قيم مرجعية
const Layer kFoamBrickLayer = Layer(
  name: 'طوب رغوي (AAC)',
  thickness: 0.20,
  lambda: 0.16,
  density: 600,
  specificHeat: 1000,
);

/// الطوب الطفلي العادي — قيم مرجعية
const Layer kNormalBrickLayer = Layer(
  name: 'طوب طفلي عادي',
  thickness: 0.25,
  lambda: 0.60,
  density: 1700,
  specificHeat: 840,
);

/// الحيطة الافتراضية: طوب + مونة/محارة من بره (تقديري)
List<Layer> defaultWallFor({required bool foam}) => [
      if (foam) kFoamBrickLayer else kNormalBrickLayer,
      const Layer(
        name: 'محارة أسمنتية (بره)',
        thickness: 0.02,
        lambda: 0.72,
        density: 1800,
        specificHeat: 840,
      ),
    ];
