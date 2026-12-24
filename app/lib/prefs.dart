// ============================================================
// prefs.dart — آخر اختيار للمستخدم في صفحة الرسم
// ------------------------------------------------------------
// الفترة (٦/١٢/٢٤ ساعة) أو «التجربة»، بتتحفظ على الجهاز في ملف JSON
// صغير جنب أرشيف التجارب، فالتطبيق بيفتح على نفس الاختيار اللي اتساب.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'iso13786.dart';

/// الاختيارات المسموحة للفترة (بالساعات)
const List<int> kRangeChoices = [6, 12, 24];

/// خصائص الطوب اللي المستخدم بيعدّلها (قيم مرجعية في الأصل)
class WallConfig {
  final Layer foam;
  final Layer normal;
  final double plasterThickness;

  const WallConfig({
    this.foam = kFoamBrickLayer,
    this.normal = kNormalBrickLayer,
    this.plasterThickness = 0.02,
  });

  Layer get plaster => Layer(
        name: kPlasterLayer.name,
        thickness: plasterThickness,
        lambda: kPlasterLayer.lambda,
        density: kPlasterLayer.density,
        specificHeat: kPlasterLayer.specificHeat,
      );

  Map<String, dynamic> toJson() => {
        'foam': foam.toJson(),
        'normal': normal.toJson(),
        'plaster_thickness': plasterThickness,
      };

  factory WallConfig.fromJson(Map<String, dynamic> j) => WallConfig(
        foam: j['foam'] is Map
            ? Layer.fromJson((j['foam'] as Map).cast<String, dynamic>())
            : kFoamBrickLayer,
        normal: j['normal'] is Map
            ? Layer.fromJson((j['normal'] as Map).cast<String, dynamic>())
            : kNormalBrickLayer,
        plasterThickness: (j['plaster_thickness'] as num?)?.toDouble() ?? 0.02,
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
