// ============================================================
// prefs.dart — آخر اختيار للمستخدم في صفحة الرسم
// ------------------------------------------------------------
// الفترة (٦/١٢/٢٤ ساعة) أو «التجربة»، بتتحفظ على الجهاز في ملف JSON
// صغير جنب أرشيف التجارب، فالتطبيق بيفتح على نفس الاختيار اللي اتساب.
// ============================================================

import 'dart:convert';
import 'dart:io';

/// الاختيارات المسموحة للفترة (بالساعات)
const List<int> kRangeChoices = [6, 12, 24];

class UiPrefs {
  /// الفترة بالساعات لما الوضع «آخر فترة»
  final int rangeHours;

  /// true = التحليل على التجربة المختارة
  final bool experimentMode;

  const UiPrefs({this.rangeHours = 24, this.experimentMode = false});

  UiPrefs copyWith({int? rangeHours, bool? experimentMode}) => UiPrefs(
        rangeHours: rangeHours ?? this.rangeHours,
        experimentMode: experimentMode ?? this.experimentMode,
      );

  Map<String, dynamic> toJson() => {
        'range_hours': rangeHours,
        'experiment_mode': experimentMode,
      };

  factory UiPrefs.fromJson(Map<String, dynamic> j) {
    final h = j['range_hours'];
    final hours = h is num ? h.toInt() : int.tryParse('$h');
    return UiPrefs(
      rangeHours: kRangeChoices.contains(hours) ? hours! : 24,
      experimentMode: j['experiment_mode'] == true,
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
