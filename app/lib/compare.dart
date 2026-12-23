// ============================================================
// compare.dart — حسابات المقارنة بين الغرفتين
// ------------------------------------------------------------
// الأرقام اللي تهم:
//   1) أقل/أعلى/متوسط حرارة لكل حساس على الفترة المختارة.
//   2) أعلى حرارة (peak) جو كل غرفة — الأقل = عزل أحسن.
//   3) تأخير الذروة: بعد كام ساعة من ذروة الجو بتحصل ذروة كل غرفة.
//   4) أكبر فرق لحظي بين الغرفتين ووقت حصوله.
// التأخير بيتحسب بعدد القرايات (فرق المؤشر × مدة القراية) مش بالساعة
// الحقيقية — كده بيشتغل صح حتى لو الجهاز ماعندهوش نت ووقته UP+.
// ============================================================

import 'api.dart';
import 'fmt.dart';

/// إحصاء حساس واحد على الفترة المختارة
class SensorStats {
  final double? min;
  final double? max;
  final double? avg;
  final int count;

  const SensorStats({this.min, this.max, this.avg, this.count = 0});

  bool get hasData => count > 0;
}

class RigComparison {
  final bool hasData;
  final int sampleCount;
  final int intervalSeconds;

  /// قرايات آخر تشغيل بس (boot واحد)
  final List<Sample> run;

  final Map<SensorKind, SensorStats> stats;
  final Map<SensorKind, int> peakIndex;

  /// تأخير ذروة كل غرفة عن ذروة الجو بالساعات
  final double? foamLagHours;
  final double? normalLagHours;

  /// الفرق اللحظي: فوم − عادي (سالب = الفوم أبرد)
  final double? instantDelta;

  /// أكبر فرق لحظي بين الغرفتين (بالقيمة المطلقة)
  final double? maxGap;
  final int? maxGapIndex;

  const RigComparison({
    required this.hasData,
    required this.sampleCount,
    required this.intervalSeconds,
    this.run = const [],
    this.stats = const {},
    this.peakIndex = const {},
    this.foamLagHours,
    this.normalLagHours,
    this.instantDelta,
    this.maxGap,
    this.maxGapIndex,
  });

  SensorStats statOf(SensorKind k) =>
      stats[k] ?? const SensorStats();

  double? get peakFoam => statOf(SensorKind.foam).max;
  double? get peakNormal => statOf(SensorKind.normal).max;
  double? get peakAmbient => statOf(SensorKind.ambient).max;

  double? get meanFoam => statOf(SensorKind.foam).avg;
  double? get meanNormal => statOf(SensorKind.normal).avg;
  double? get meanAmbient => statOf(SensorKind.ambient).avg;

  /// وقت أكبر فرق لحظي (لو معروف)
  String? get maxGapAt {
    final i = maxGapIndex;
    if (i == null || i < 0 || i >= run.length) return null;
    return sampleTimeLabel(run[i]);
  }

  /// وقت ذروة الجو / ذروة كل غرفة
  String? peakTimeOf(SensorKind k) {
    final i = peakIndex[k];
    if (i == null || i < 0 || i >= run.length) return null;
    return sampleTimeLabel(run[i]);
  }

  /// الجملة الواحدة اللي بتلخّص النتيجة
  String get verdict {
    if (!hasData) {
      if (sampleCount == 0) {
        return 'لسه مفيش قرايات كفاية. سيب الجهاز شغال 24 ساعة وبعدها ارجع.';
      }
      return 'فيه قرايات ناقصة (حساس مفصول) — النتيجة مش مكتملة.';
    }
    final f = peakFoam, n = peakNormal;
    if (f == null || n == null) {
      return 'فيه قرايات ناقصة (حساس مفصول) — النتيجة مش مكتملة.';
    }

    final diff = (n - f).abs().toStringAsFixed(1);
    final better = f <= n ? 'الفوم' : 'الطوب العادي';
    final worse = f <= n ? 'الطوب العادي' : 'الفوم';

    final lagF = foamLagHours;
    final lagN = normalLagHours;
    String lagText = '';
    if (lagF != null && lagN != null) {
      lagText = ' وذروة الفوم بتتأخر ${formatHours(lagF)} عن ذروة الجو، '
          'مقابل ${formatHours(lagN)} للطوب العادي';
    } else if (lagF != null) {
      lagText = ' وذروة الفوم بتتأخر ${formatHours(lagF)} عن ذروة الجو';
    }

    return '$better أبرد من $worse بـ $diff درجة في أعلى حرارة$lagText — '
        'يعني $better بيعزل أحسن في الفترة اللي اتقاست.';
  }

  /// تفاصيل قصيرة تحت الجملة
  String get details {
    if (!hasData) return '';
    final parts = <String>[];
    if (peakAmbient != null) {
      parts.add('أعلى حرارة بره: ${fmtTemp(peakAmbient)}');
    }
    if (meanFoam != null && meanNormal != null && meanAmbient != null) {
      parts.add('المتوسط: فوم ${fmtTemp(meanFoam)} / '
          'عادي ${fmtTemp(meanNormal)} / بره ${fmtTemp(meanAmbient)}');
    }
    if (maxGap != null) {
      parts.add('أكبر فرق بين الغرفتين: ${maxGap!.toStringAsFixed(1)}°'
          '${maxGapAt == null ? '' : ' ($maxGapAt)'}');
    }
    if (instantDelta != null) {
      final d = instantDelta!;
      parts.add('الفرق دلوقتي بين الغرفتين: ${d.abs().toStringAsFixed(1)}° '
          '(${d <= 0 ? 'الفوم أبرد' : 'الفوم أسخن'})');
    }
    return parts.join(' • ');
  }
}

/// مدة الفترة اللي اتقاست
String formatHours(double? h) {
  if (h == null) return '—';
  final totalMinutes = (h * 60).round();
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '$minutes دقيقة';
  if (minutes == 0) return '$hours ساعة';
  return '$hours ساعة و$minutes دقيقة';
}

/// اختيار الفترة (6 / 12 / 24 ساعة) من القرايات المحفوظة.
/// لو الجهاز بيوقّت من النت بنفلتر بالوقت الحقيقي، ولو مفيش نت
/// بنحسب عدد القرايات (كل قراية 5 دقايق).
List<Sample> windowSamples(
  List<Sample> all,
  int hours,
  int intervalSeconds,
) {
  if (all.isEmpty) return const [];
  final last = all.last.time;
  final first = all.first.time;
  if (last != null && first != null && last.isAfter(first)) {
    final from = last.subtract(Duration(hours: hours));
    final byTime = all
        .where((s) => s.time != null && !s.time!.isBefore(from))
        .toList();
    if (byTime.isNotEmpty) return byTime;
  }
  final perHour =
      intervalSeconds > 0 ? (3600 / intervalSeconds).ceil() : 12;
  final n = hours * perHour;
  return all.length <= n ? all : all.sublist(all.length - n);
}

/// بنحسب المقارنة على آخر تشغيل بس (boot واحد)، علشان لو البورد قطع
/// الكهربا والعدّاد رجع من الصفر الأرقام ما تتلخبطش.
RigComparison compareSamples(
  List<Sample> samples, {
  required int intervalSeconds,
}) {
  if (samples.isEmpty) {
    return RigComparison(
      hasData: false,
      sampleCount: 0,
      intervalSeconds: intervalSeconds,
    );
  }

  final lastBoot = samples.last.boot;
  final run = samples.where((s) => s.boot == lastBoot).toList();
  if (run.isEmpty) {
    return RigComparison(
      hasData: false,
      sampleCount: 0,
      intervalSeconds: intervalSeconds,
    );
  }

  final stats = <SensorKind, SensorStats>{};
  final peaks = <SensorKind, int>{};

  for (final k in SensorKind.values) {
    double? mn, mx, sum;
    var n = 0;
    int? peakI;
    for (var i = 0; i < run.length; i++) {
      final v = run[i].valueOf(k);
      if (v == null) continue;
      n++;
      sum = (sum ?? 0) + v;
      if (mn == null || v < mn) mn = v;
      if (mx == null || v > mx) {
        mx = v;
        peakI = i;
      }
    }
    stats[k] = SensorStats(
      min: mn,
      max: mx,
      avg: n == 0 ? null : sum! / n,
      count: n,
    );
    if (peakI != null) peaks[k] = peakI;
  }

  final iAmb = peaks[SensorKind.ambient];

  // التأخير = فرق المؤشر × مدة القراية. لو الذروة قبل الجو، مفيش تأخير.
  double? lag(int? roomIdx) {
    if (roomIdx == null || iAmb == null) return null;
    final steps = roomIdx - iAmb;
    if (steps < 0) return 0;
    return steps * intervalSeconds / 3600.0;
  }

  // أكبر فرق لحظي بين الغرفتين
  double? gap;
  int? gapI;
  for (var i = 0; i < run.length; i++) {
    final f = run[i].foam, nn = run[i].normal;
    if (f == null || nn == null) continue;
    final d = (f - nn).abs();
    if (gap == null || d > gap) {
      gap = d;
      gapI = i;
    }
  }

  final last = run.last;
  final instant = (last.foam != null && last.normal != null)
      ? last.foam! - last.normal!
      : null;

  final pf = stats[SensorKind.foam]?.max;
  final pn = stats[SensorKind.normal]?.max;

  return RigComparison(
    hasData: pf != null && pn != null,
    sampleCount: run.length,
    intervalSeconds: intervalSeconds,
    run: run,
    stats: stats,
    peakIndex: peaks,
    foamLagHours: lag(peaks[SensorKind.foam]),
    normalLagHours: lag(peaks[SensorKind.normal]),
    instantDelta: instant,
    maxGap: gap,
    maxGapIndex: gapI,
  );
}
