// ============================================================
// materials.dart — أنواع الطوب بقيم مرجعية (ISO 10456)
// ------------------------------------------------------------
// المستخدم بيختار النوع + السمك بس، والقيم (λ، ρ، cp) جوه البرنامج.
// القيم دي قيم جداول مرجعية مش مقاسة على حيطة أحمد — وفي «متقدم»
// في الإعدادات يقدر يعدّلها.
// ============================================================

import 'iso13786.dart';

/// مصدر الرقم: جدول مرجعي، أو محسوب من قياس، أو تقديري، أو غير معروف
enum ValueBasis { table, measured, estimated, unknown }

/// وصف عربي لمصدر الرقم
String basisLabel(ValueBasis b) => switch (b) {
      ValueBasis.table => 'قيمة جدول مرجعي',
      ValueBasis.measured => 'محسوبة من القياس',
      ValueBasis.estimated => 'تقديرية',
      ValueBasis.unknown => 'غير معروفة',
    };

/// نوع مادة واحدة
class WallMaterial {
  final String id;
  final String label;

  /// التوصيل الحراري W/(m·K)
  final double lambda;

  /// الكثافة كجم/م³
  final double density;

  /// الحرارة النوعية J/(kg·K)
  final double specificHeat;

  /// السمك الافتراضي بالمتر
  final double defaultThickness;

  /// ملاحظة تظهر للمستخدم جنب النوع (اختيارية)
  final String? note;

  /// true = مفيش قيم منشورة موثوقة للمادة دي، فالحساب النظري بيتوقف
  final bool unknown;

  /// مصدر رقم الكثافة
  final ValueBasis densityBasis;

  /// مصدر رقم λ
  final ValueBasis lambdaBasis;

  const WallMaterial({
    required this.id,
    required this.label,
    required this.lambda,
    required this.density,
    required this.specificHeat,
    required this.defaultThickness,
    this.note,
    this.unknown = false,
    this.densityBasis = ValueBasis.table,
    this.lambdaBasis = ValueBasis.table,
  });

  Layer layer({double? thickness}) => Layer(
        name: label,
        thickness: thickness ?? defaultThickness,
        lambda: lambda,
        density: density,
        specificHeat: specificHeat,
      );
}

/// القايمة القصيرة اللي المستخدم بيشوفها (قيم ISO 10456 المرجعية)
const List<WallMaterial> kWallMaterials = [
  WallMaterial(
    id: 'aac600',
    label: 'طوب رغوي جدولي (AAC 600)',
    lambda: 0.16,
    density: 600,
    specificHeat: 1000,
    defaultThickness: 0.20,
  ),
  WallMaterial(
    id: 'samalout_white',
    label: 'بلوك رغوي',
    lambda: 0.18,
    density: 600,
    specificHeat: 1000,
    defaultThickness: 0.20,
    densityBasis: ValueBasis.measured,
    lambdaBasis: ValueBasis.estimated,
    note: 'الكثافة ٦٠٠ كجم/م³ محسوبة من قياس طوبتك (٦٠×٢٠×٢٠ سم و١٤.٤ كجم). '
        'لكن λ = 0.18 تقديرية من مدى الكثافة دي — مش مقاسة على طوبك. '
        'لو عندك قياس، اكتبه من «متقدم».',
  ),
  WallMaterial(
    id: 'samalout_published',
    label: 'بلوك سمالوط',
    lambda: 0,
    density: 0,
    specificHeat: 1000,
    defaultThickness: 0.20,
    unknown: true,
    densityBasis: ValueBasis.unknown,
    lambdaBasis: ValueBasis.unknown,
    note: 'مفيش مصدر منشور بيطابق بلوك سمالوط نفسه (كثافة وλ)، فالقيم '
        'غير معروفة والحساب النظري متوقف. مش بنستخدم قيم بلوك تاني ولا '
        'تقدير إقليمي مكانها. لو معاك ورقة مواصفات من المصنع، اكتب القيم '
        'من «متقدم».',
  ),
  WallMaterial(
    id: 'aac400',
    label: 'بلوك أبيض خفيف (AAC 400)',
    lambda: 0.12,
    density: 400,
    specificHeat: 1000,
    defaultThickness: 0.20,
  ),
  WallMaterial(
    id: 'cement_block',
    label: 'بلوك أسمنتي',
    lambda: 0.65,
    density: 1400,
    specificHeat: 1000,
    defaultThickness: 0.20,
  ),
  WallMaterial(
    id: 'clay_brick',
    label: 'طوب طيني',
    lambda: 0.50,
    density: 1600,
    specificHeat: 880,
    defaultThickness: 0.25,
  ),
  WallMaterial(
    id: 'solid_brick',
    label: 'طوب طفلي عادي',
    lambda: 0.60,
    density: 1700,
    specificHeat: 840,
    defaultThickness: 0.25,
  ),
];

/// النوع الافتراضي لغرفة الفوم — «بلوك أبيض خفيف» أقرب حاجة لبلوك سمالوط
const String kDefaultFoamMaterial = 'aac400';

/// النوع الافتراضي لغرفة الطوب العادي
const String kDefaultNormalMaterial = 'solid_brick';

WallMaterial? materialById(String id) {
  for (final m in kWallMaterials) {
    if (m.id == id) return m;
  }
  return null;
}

WallMaterial materialOr(String id, String fallbackId) =>
    materialById(id) ?? materialById(fallbackId) ?? kWallMaterials.first;
