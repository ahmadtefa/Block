// ============================================================
// prefs.dart — آخر اختيار للمستخدم في صفحة الرسم
// ------------------------------------------------------------
// الفترة (٦/١٢/٢٤ ساعة) أو «التجربة»، بتتحفظ على الجهاز في ملف JSON
// صغير جنب أرشيف التجارب، فالتطبيق بيفتح على نفس الاختيار اللي اتساب.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'iso13786.dart';
import 'materials.dart';

/// الاختيارات المسموحة للفترة (بالساعات)
const List<int> kRangeChoices = [6, 12, 24];

/// خصائص الطوب اللي المستخدم بيعدّلها (قيم مرجعية في الأصل)
class WallConfig {
  /// نوع المادة المختار لغرفة الفوم
  final String foamMaterial;

  /// سمك الفوم بالمتر
  final double foamThickness;

  /// نوع المادة المختار لغرفة الطوب العادي
  final String normalMaterial;

  /// سمك الطوب العادي بالمتر
  final double normalThickness;

  /// سمك المحارة بالمتر
  final double plasterThickness;

  /// تعديلات متقدمة على القيم (اختيارية) — من «متقدم»
  final double? foamLambda;
  final double? foamDensity;
  final double? foamCp;
  final double? normalLambda;
  final double? normalDensity;
  final double? normalCp;

  const WallConfig({
    this.foamMaterial = kDefaultFoamMaterial,
    this.foamThickness = 0.20,
    this.normalMaterial = kDefaultNormalMaterial,
    this.normalThickness = 0.25,
    this.plasterThickness = 0.02,
    this.foamLambda,
    this.foamDensity,
    this.foamCp,
    this.normalLambda,
    this.normalDensity,
    this.normalCp,
  });

  WallMaterial get foamType => materialOr(foamMaterial, kDefaultFoamMaterial);
  WallMaterial get normalType =>
      materialOr(normalMaterial, kDefaultNormalMaterial);

  /// طبقة الفوم بالقيم المختارة (أو المعدّلة في «متقدم»)
  Layer get foam => Layer(
        name: foamType.label,
        thickness: foamThickness,
        lambda: foamLambda ?? foamType.lambda,
        density: foamDensity ?? foamType.density,
        specificHeat: foamCp ?? foamType.specificHeat,
      );

  Layer get normal => Layer(
        name: normalType.label,
        thickness: normalThickness,
        lambda: normalLambda ?? normalType.lambda,
        density: normalDensity ?? normalType.density,
        specificHeat: normalCp ?? normalType.specificHeat,
      );

  Layer get plaster => Layer(
        name: kPlasterLayer.name,
        thickness: plasterThickness,
        lambda: kPlasterLayer.lambda,
        density: kPlasterLayer.density,
        specificHeat: kPlasterLayer.specificHeat,
      );

  WallConfig copyWith({
    String? foamMaterial,
    double? foamThickness,
    String? normalMaterial,
    double? normalThickness,
    double? plasterThickness,
    double? foamLambda,
    double? foamDensity,
    double? foamCp,
    double? normalLambda,
    double? normalDensity,
    double? normalCp,
  }) =>
      WallConfig(
        foamMaterial: foamMaterial ?? this.foamMaterial,
        foamThickness: foamThickness ?? this.foamThickness,
        normalMaterial: normalMaterial ?? this.normalMaterial,
        normalThickness: normalThickness ?? this.normalThickness,
        plasterThickness: plasterThickness ?? this.plasterThickness,
        foamLambda: foamLambda ?? this.foamLambda,
        foamDensity: foamDensity ?? this.foamDensity,
        foamCp: foamCp ?? this.foamCp,
        normalLambda: normalLambda ?? this.normalLambda,
        normalDensity: normalDensity ?? this.normalDensity,
        normalCp: normalCp ?? this.normalCp,
      );

  Map<String, dynamic> toJson() => {
        'foam_material': foamMaterial,
        'foam_thickness': foamThickness,
        'normal_material': normalMaterial,
        'normal_thickness': normalThickness,
        'plaster_thickness': plasterThickness,
        if (foamLambda != null) 'foam_lambda': foamLambda,
        if (foamDensity != null) 'foam_density': foamDensity,
        if (foamCp != null) 'foam_cp': foamCp,
        if (normalLambda != null) 'normal_lambda': normalLambda,
        if (normalDensity != null) 'normal_density': normalDensity,
        if (normalCp != null) 'normal_cp': normalCp,
      };

  factory WallConfig.fromJson(Map<String, dynamic> j) => WallConfig(
        foamMaterial: '${j['foam_material'] ?? kDefaultFoamMaterial}',
        foamThickness: (j['foam_thickness'] as num?)?.toDouble() ?? 0.20,
        normalMaterial: '${j['normal_material'] ?? kDefaultNormalMaterial}',
        normalThickness: (j['normal_thickness'] as num?)?.toDouble() ?? 0.25,
        plasterThickness: (j['plaster_thickness'] as num?)?.toDouble() ?? 0.02,
        foamLambda: (j['foam_lambda'] as num?)?.toDouble(),
        foamDensity: (j['foam_density'] as num?)?.toDouble(),
        foamCp: (j['foam_cp'] as num?)?.toDouble(),
        normalLambda: (j['normal_lambda'] as num?)?.toDouble(),
        normalDensity: (j['normal_density'] as num?)?.toDouble(),
        normalCp: (j['normal_cp'] as num?)?.toDouble(),
      );
}
class UiPrefs {
  /// الفترة بالساعات لما الوضع «آخر فترة»
  final int rangeHours;

  /// true = التحليل على التجربة المختارة
  final bool experimentMode;

  /// خصائص الطوب المستخدمة في الحساب النظري
  final WallConfig walls;

  const UiPrefs({
    this.rangeHours = 24,
    this.experimentMode = false,
    this.walls = const WallConfig(),
  });

  UiPrefs copyWith({int? rangeHours, bool? experimentMode, WallConfig? walls}) =>
      UiPrefs(
        rangeHours: rangeHours ?? this.rangeHours,
        experimentMode: experimentMode ?? this.experimentMode,
        walls: walls ?? this.walls,
      );

  Map<String, dynamic> toJson() => {
        'range_hours': rangeHours,
        'experiment_mode': experimentMode,
        'walls': walls.toJson(),
      };

  factory UiPrefs.fromJson(Map<String, dynamic> j) {
    final h = j['range_hours'];
    final hours = h is num ? h.toInt() : int.tryParse('$h');
    return UiPrefs(
      rangeHours: kRangeChoices.contains(hours) ? hours! : 24,
      experimentMode: j['experiment_mode'] == true,
      walls: j['walls'] is Map
          ? WallConfig.fromJson((j['walls'] as Map).cast<String, dynamic>())
          : const WallConfig(),
    );
  }
}

/// ملف صغير: آخر اختيار للفترة
class UiPrefsStore {
  final Directory dir;
  final String fileName;

  UiPrefsStore(this.dir, {this.fileName = 'ui_prefs.json'});

  File get file => File('${dir.path}/$fileName');

  Future<UiPrefs> load() async {
    try {
      if (!await file.exists()) return const UiPrefs();
      final raw = await file.readAsString();
      final m = jsonDecode(raw);
      if (m is Map) return UiPrefs.fromJson(m.cast<String, dynamic>());
    } catch (_) {
      // ملف تالف: بنبدأ بالإعداد الافتراضي ومش بنكسر التطبيق
    }
    return const UiPrefs();
  }

  Future<void> save(UiPrefs p) async {
    try {
      await dir.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(p.toJson()), flush: true);
      await tmp.rename(file.path);
    } catch (_) {
      // الحفظ مش حرج — الاختيار بيفضل شغال في الجلسة الحالية
    }
  }
}
