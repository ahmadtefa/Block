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

/// أقل تغيّر في حرارة الجو يُعتبر «تغيّر» — أقل من كده الجو ثابت
const double kAmbientStableRange = 0.2;

/// أقل معدل تغيّر للجو (°/ساعة) يُعتبر تغيّر — أقل من كده الجو ثابت
const double kAmbientRateStable = 0.05;

/// أقل عدد قرايات يُحسب عليه معدل ونسبة عزل
const int kMinSamplesForRate = 3;

/// أقل ميل (°/ساعة) يستاهل نذكر إن الحرارة بتقرب أو بتبعد عن الجو
const double kTrendMin = 0.3;

/// فرق متوسط (بالدرجة) بين الغرفة والجو يعتبر الغرفة «متحكم في حرارتها»
/// (تكييف أو تدفئة) — ساعتها مقارنة التذبذب بتقيس التكييف مش الحيطة
const double kControlOffset = 3.0;

/// عتبة حساب درجات-الساعة (درجة مئوية)
const double kDegreeHourThreshold = 26.0;

/// أقل من كده (بالدرجة) يعتبر الحساس ما اتغيّرش خالص
const double kStuckRange = 0.1;

/// التانيين لازم يكونوا بيتغيروا بقد كده على الأقل عشان نقول «حساس واقف»
const double kActiveRange = 0.5;

/// أقل مدة (بالساعات) عشان نحكم إن حساس واقف
const double kStuckMinHours = 3.0;

/// مشاكل الحساس
enum SensorIssue { missing, stuck }

// ---------- شروط صلاحية القياس ----------
// القياس بيفضل «مؤشر» مش رقم نهائي إلا لو الشروط دي متحققة
// (ISO 9869 بتشترط فرق حرارة كبير وفترة كفاية).

/// أقل فرق حرارة بين الجو والغرفة (بالدرجة) عشان القياس يبقى معتبر
const double kMinDeltaT = 10.0;

/// أقل مدة قياس (بالساعة)
const double kMinValidHours = 24.0;

/// أقل عدد قرايات
const int kMinValidReadings = 72;

/// خطورة الشرط: ملاحظة صغيرة، ولا حاجة بتخلي الرقم غلط
enum ValiditySeverity { note, blocking }

/// شرط واحد من شروط الصلاحية
class ValidityCheck {
  /// اسم الشرط بالعربي المختصر
  final String label;

  /// القيمة الحالية
  final String detail;

  /// متحقق ولا لأ
  final bool ok;

  /// المفروض يتعمل لو مش متحقق
  final String fix;

  /// note = سطر صغير، blocking = الكرت الأحمر
  final ValiditySeverity severity;

  const ValidityCheck(this.label, this.detail, this.ok, this.fix,
      {this.severity = ValiditySeverity.note});
}

/// نتيجة فحص صلاحية القياس
class MeasurementValidity {
  final List<ValidityCheck> checks;

  /// أكبر فرق حرارة بين الجو والغرف (بالدرجة)
  final double? deltaT;

  const MeasurementValidity(this.checks, {this.deltaT});

  /// صالح = مفيش ولا مشكلة بتخلي الرقم غلط (الملاحظات مش بتمنع)
  bool get valid => blocking.isEmpty;

  /// الحاجات اللي فعلاً بتخلي الرقم غلط (كرت أحمر)
  List<ValidityCheck> get blocking => [
        for (final c in checks)
          if (!c.ok && c.severity == ValiditySeverity.blocking) c,
      ];

  /// ملاحظات صغيرة (سطر واحد، مش خطأ)
  List<ValidityCheck> get notes => [
        for (final c in checks)
          if (!c.ok && c.severity == ValiditySeverity.note) c,
      ];

  /// كل اللي مش متحقق (ملاحظات + مشاكل)
  List<ValidityCheck> get problems =>
      [for (final c in checks) if (!c.ok) c];

  /// ملخص قصير: «القياس مش صالح — فرق الحرارة ١° بس»
  String get summary {
    if (!valid) {
      return 'القياس مش صالح: ${blocking.map((c) => c.label).join('، ')}.';
    }
    if (notes.isEmpty) return 'شروط القياس متحققة.';
    return 'ملاحظات: ${notes.map((c) => c.label).join('، ')}.';
  }

  /// سطر واحد للملاحظات — بيتعرض صغير مش كخطأ
  String get noteLine {
    if (notes.isEmpty) return '';
    return [
      for (final c in notes) '${c.label} (${c.detail}) — ${c.fix}',
    ].join(' ');
  }
}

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

  /// مدى تغيّر حرارة حساس في الفترة (أعلى − أقل)
  double? rangeOf(SensorKind k) {
    final s = statOf(k);
    if (s.min == null || s.max == null) return null;
    return s.max! - s.min!;
  }

  /// مدى تغيّر الجو بره
  double? get ambientRange => rangeOf(SensorKind.ambient);

  /// الجو بره ثابت في الفترة دي (تغيّره أقل من [kAmbientStableRange])
  bool get ambientSteady {
    final a = ambientRange;
    return a != null && a < kAmbientStableRange;
  }

  /// نسبة التأثر: مدى تغيّر الغرفة ÷ مدى تغيّر الجو × 100
  /// كل ما تقل، العزل أحسن. null لو الجو ثابت أو القرايات ناقصة.
  double? exposureOf(SensorKind k) {
    final a = ambientRange;
    final r = rangeOf(k);
    if (a == null || r == null) return null;
    if (a < kAmbientStableRange) return null;
    return r / a * 100;
  }

  /// معدل تغيّر الحرارة بالساعة: (أعلى − أقل) ÷ عدد ساعات الفترة.
  ///
  /// مش (آخر − أول): في دورة يومية كاملة الجو بيرجع لنفس القيمة، فـ(آخر − أول)
  /// بيطلع صفر والجو مش ثابت. المدى ÷ المدة بيدي سرعة التغيّر الحقيقية،
  /// وبيتفق مع تعريف نسبة التأثر (مدى الغرفة ÷ مدى الجو) في نفس الفترة.
  double? rateOf(SensorKind k) {
    if (run.length < kMinSamplesForRate) return null;
    final range = rangeOf(k);
    final hours = (run.length - 1) * intervalSeconds / 3600.0;
    if (range == null || hours <= 0) return null;
    return range / hours;
  }

  /// ميل الاتجاه (°/ساعة): انحدار خط الانحدار على القرايات.
  /// سالب = الغرفة بتبرد، موجب = بتسخن. ده «التغير» بالاتجاه،
  /// غير [rateOf] اللي بيقيس سعة التذبذب.
  double? slopeOf(SensorKind k) {
    if (run.length < 3) return null;
    var n = 0;
    var sx = 0.0, sy = 0.0;
    final xs = <double>[], ys = <double>[];
    for (var i = 0; i < run.length; i++) {
      final v = run[i].valueOf(k);
      if (v == null) continue;
      final x = i * intervalSeconds / 3600.0;
      xs.add(x);
      ys.add(v);
      sx += x;
      sy += v;
      n++;
    }
    if (n < 3) return null;
    final mx = sx / n, my = sy / n;
    var num = 0.0, den = 0.0;
    for (var i = 0; i < n; i++) {
      num += (xs[i] - mx) * (ys[i] - my);
      den += (xs[i] - mx) * (xs[i] - mx);
    }
    if (den == 0) return null;
    return num / den;
  }

  /// معدل تغيّر الجو بره (°/ساعة)
  double? get ambientRate => rateOf(SensorKind.ambient);

  /// الجو بره ثابت (معدل تغيّره أقل من [kAmbientRateStable])
  bool get ambientRateSteady {
    final a = ambientRate;
    return a != null && a.abs() < kAmbientRateStable;
  }

  /// نسبة العزل = (١ − معدل تغيّر الغرفة ÷ معدل تغيّر الجو) × ١٠٠
  /// كل ما تزيد، العزل أحسن. null لو الجو ثابت أو القرايات ناقصة.
  double? insulationOf(SensorKind k) {
    final a = ambientRate;
    final r = rateOf(k);
    if (a == null || r == null) return null;
    if (a.abs() < kAmbientRateStable) return null;
    return (1 - r / a) * 100;
  }

  /// متوسط فرق الغرفة عن الجو بره (سالب = الغرفة أبرد من الجو)
  double? meanOffsetOf(SensorKind k) {
    final r = statOf(k).avg;
    final a = meanAmbient;
    if (r == null || a == null) return null;
    return r - a;
  }

  /// الغرفة بعيدة عن الجو بفرق كبير — يبان فيها تبريد أو تدفئة
  bool likelyControlled(SensorKind k) {
    final o = meanOffsetOf(k);
    return o != null && o.abs() >= kControlOffset;
  }

  /// الغرف اللي يبان إن فيها تبريد/تدفئة
  List<SensorKind> get controlledRooms => [
        for (final k in [SensorKind.foam, SensorKind.normal])
          if (likelyControlled(k)) k,
      ];

  String _roomName(SensorKind k) =>
      k == SensorKind.foam ? 'غرفة الفوم' : 'غرفة الطوب العادي';

  /// ميل الاتجاه: بتبعد عن الجو ولا بتقرب منه (تسريب)
  String? trendLine(SensorKind k) {
    final sl = slopeOf(k);
    final off = meanOffsetOf(k);
    if (sl == null || off == null) return null;
    if (sl.abs() < kTrendMin) return null;
    final towardAmbient = (off > 0 && sl < 0) || (off < 0 && sl > 0);
    final amt = sl.abs().toStringAsFixed(2);
    return towardAmbient
        ? '${_roomName(k)} حرارتها بتقرب من الجو بـ$amt°/ساعة'
        : '${_roomName(k)} حرارتها بتبعد عن الجو بـ$amt°/ساعة';
  }

  /// «غرفة الفوم أبرد من الجو بـ٥.٠°»
  String? offsetLine(SensorKind k) {
    final o = meanOffsetOf(k);
    if (o == null) return null;
    final dir = o <= 0 ? 'أبرد من الجو' : 'أسخن من الجو';
    return '${_roomName(k)} $dir بـ${o.abs().toStringAsFixed(1)}°';
  }

  /// الفرق اللحظي عن الجو بره (موجب = الغرفة أبرد من بره)
  double? instantGapToAmbient(SensorKind k) {
    if (run.isEmpty) return null;
    final last = run.last;
    final amb = last.ambient;
    final v = last.valueOf(k);
    if (amb == null || v == null) return null;
    return amb - v;
  }

  /// سطر واحد فوق كارت المقارنة: رسالة قصيرة لو البيانات مش كفاية،
  /// وإلا نفس حكم [verdict] (الأبطأ تغيّرًا والأبعد عن الجو = عزل أحسن).
  String get exposureSummary {
    if (!hasData) return 'لسه مفيش قرايات كفاية للمقارنة.';
    if (run.length < kMinSamplesForRate) {
      return 'القرايات قليلة في الفترة دي — محتاج $kMinSamplesForRate قرايات '
          'على الأقل عشان نحسب المعدل.';
    }
    if (ambientRateSteady) {
      return 'الجو ثابت في الفترة دي — مفيش تغيّر نقيس بيه تخفيض التذبذب.';
    }
    if (insulationOf(SensorKind.foam) == null ||
        insulationOf(SensorKind.normal) == null) {
      return 'فيه قرايات ناقصة — الأرقام مش مكتملة.';
    }
    return verdict;
  }

  /// درجات-ساعة فوق ٢٦°: مجموع (الحرارة − ٢٦) × عدد الساعات،
  /// للأجزاء اللي فوق ٢٦ بس. رقم بيقول «قد إيه الحر تراكم».
  /// كل قراية بتمثل المدة اللي قبلها (مدة القراية)، فـ٢٨° على ١٣ قراية
  /// كل ٥ دقايق = ٢ × ١٣ × (٥/٦٠) = ٢.١٧ درجة-ساعة.
  double? degreeHoursOf(SensorKind k) {
    if (run.length < 2) return null;
    final hours = intervalSeconds / 3600.0;
    var sum = 0.0;
    var seen = false;
    for (final s in run) {
      final v = s.valueOf(k);
      if (v == null) continue;
      seen = true;
      if (v > kDegreeHourThreshold) {
        sum += (v - kDegreeHourThreshold) * hours;
      }
    }
    return seen ? sum : null;
  }

  /// المدة المسجّلة بالساعات: كل قراية بتمثل مدة القراية اللي بعدها
  /// (٢٨٨ قراية كل ٥ دقايق = ٢٤ ساعة بالظبط)
  double get recordedHours =>
      run.isEmpty ? 0 : run.length * intervalSeconds / 3600.0;

  /// مدة التشغيل اللي القياس اتعمل عليها بالساعات
  double get spanHours =>
      run.length < 2 ? 0 : (run.length - 1) * intervalSeconds / 3600.0;

  /// مشاكل الحساسات: مفصول خالص، أو واقف على نفس القراية والتانيين بيتغيروا
  Map<SensorKind, SensorIssue> get issues {
    final out = <SensorKind, SensorIssue>{};
    for (final k in SensorKind.values) {
      final s = statOf(k);
      if (s.count == 0) {
        out[k] = SensorIssue.missing;
        continue;
      }
      if (spanHours < kStuckMinHours) continue;
      final range = rangeOf(k) ?? 0;
      if (range > kStuckRange) continue;
      final othersChange = SensorKind.values.any((o) =>
          o != k && (rangeOf(o) ?? 0) >= kActiveRange);
      if (othersChange) out[k] = SensorIssue.stuck;
    }
    return out;
  }

  /// أكبر فرق حرارة بين الجو بره والغرف: متوسط |الجو − الغرفة| لكل غرفة،
  /// وناخد الأكبر. لو الفرق صغير، القياس مش بيوريك عزل حقيقي.
  double? get deltaT {
    double? best;
    for (final k in [SensorKind.foam, SensorKind.normal]) {
      var sum = 0.0;
      var n = 0;
      for (final s in run) {
        final a = s.ambient;
        final v = s.valueOf(k);
        if (a == null || v == null) continue;
        sum += (a - v).abs();
        n++;
      }
      if (n == 0) continue;
      final mean = sum / n;
      if (best == null || mean > best) best = mean;
    }
    return best;
  }

  /// مُعامل التخفيض (Decrement Factor) = معدل تغيّر الغرفة ÷ معدل تغيّر الجو
  /// = ١ − نسبة العزل. ١ = مفيش عزل، ٠ = عزل كامل.
  double? decrementFactorOf(SensorKind k) {
    final ins = insulationOf(k);
    if (ins == null) return null;
    return 1 - ins / 100;
  }

  /// فحص شروط صلاحية القياس
  MeasurementValidity get validity {
    final dt = deltaT;
    final hours = recordedHours;
    final dfF = decrementFactorOf(SensorKind.foam);
    final dfN = decrementFactorOf(SensorKind.normal);
    final worstDf = (dfF == null || dfN == null)
        ? (dfF ?? dfN)
        : (dfF > dfN ? dfF : dfN);

    return MeasurementValidity([
      ValidityCheck(
        'فرق الحرارة بين الجو والغرفة أقل من ${kMinDeltaT.round()}°',
        dt == null ? 'مش معروف' : '${dt.toStringAsFixed(1)}°',
        dt == null ? false : dt >= kMinDeltaT,
        'القياس محتاج فرق حرارة ${kMinDeltaT.round()} درجات على الأقل بين '
            'جوه وبره — سيب البورد شغال لحد ما الجو بره يسخن أو يبرد، '
            'أو اعمل القياس في وقت اليوم اللي الفرق فيه أكبر.',
      ),
      ValidityCheck(
        'الفترة أقل من ${kMinValidHours.round()} ساعة',
        formatHours(hours),
        hours >= kMinValidHours,
        'سيب الجهاز يسجّل ${kMinValidHours.round()} ساعة على الأقل — '
            'يوم كامل بيمشي بدورة حر واحدة.',
      ),
      ValidityCheck(
        'القرايات أقل من $kMinValidReadings قراية',
        '$sampleCount قراية',
        sampleCount >= kMinValidReadings,
        'محتاج $kMinValidReadings قراية على الأقل (كل ٥ دقايق) — '
            'يعني ${(kMinValidReadings * 5 / 60).round()} ساعة تسجيل متواصل.',
      ),
      ValidityCheck(
        'فرق كبير بين حرارة الغرفة والجو (الظروف مش متساوية)',
        controlledRooms.isEmpty
            ? 'مفيش'
            : controlledRooms
                .map((k) => offsetLine(k) ?? _roomName(k))
                .join('، '),
        controlledRooms.isEmpty,
        'الفرق الكبير ممكن يكون من تبريد أو تدفئة أو شمس على غرفة واحدة أو '
            'تسريب هوا أو كتلة حرارية مختلفة. عشان المقارنة تبقى عادلة: '
            'نفس بداية الفترة للغرفتين، من غير تبريد أو تدفئة، وشمس واحدة، '
            'وفترة ٢٤ ساعة على الأقل.',
      ),
      ValidityCheck(
        'مُعامل التخفيض أكبر من ١ (تخفيض التذبذب سالب)',
        worstDf == null ? 'مش معروف' : 'DF = ${worstDf.toStringAsFixed(2)}',
        worstDf == null ? false : worstDf <= 1,
        'ده معناه إن الغرفة بتتغير أسرع من الجو — يا إما القرايات لسه قليلة، '
            'يا إما فيه شمس مباشرة أو مصدر حرارة جوه الغرفة. ابعد الشمس '
            'عن الغرف وسيب القياس يوم كامل.',
        severity: ValiditySeverity.blocking,
      ),
    ], deltaT: dt);
  }

  /// الحساسات الواقفة بس (اللي القراية بتاعتها ما اتغيرتش والتانيين بيتغيروا)
  List<SensorKind> get stuckSensors => [
        for (final e in issues.entries)
          if (e.value == SensorIssue.stuck) e.key,
      ];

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

  /// حكم الفترة: بيوصف **سلوك الغرفتين** في الفترة دي، مش عزل المادة.
  ///
  /// المؤشرات: البُعد عن الجو، سعة التذبذب، ميل الاتجاه. لو البُعد وسعة
  /// التذبذب اختلفوا، مفيش فايز — بنقول صريح إننا مش قادرين نحدد، وبنقول
  /// إيه اللي محتاج يتظبط عشان المقارنة تبقى عادلة. مفيش أي ادعاء عن سبب
  /// (تبريد/تدفئة/شمس) لأن القرايات مش بتثبته.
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

    final foamOff = meanOffsetOf(SensorKind.foam);
    final normalOff = meanOffsetOf(SensorKind.normal);
    final foamRate = rateOf(SensorKind.foam);
    final normalRate = rateOf(SensorKind.normal);

    if (foamOff == null ||
        normalOff == null ||
        foamRate == null ||
        normalRate == null) {
      final diff = (n - f).abs().toStringAsFixed(1);
      final better = f <= n ? 'الفوم' : 'الطوب العادي';
      final worse = f <= n ? 'الطوب العادي' : 'الفوم';
      return '$better أبرد من $worse بـ$diff درجة في أعلى حرارة — '
          'ده سلوك الغرفتين في الفترة دي، مش حكم على عزل المادة.';
    }

    final distText = '${_roomName(SensorKind.foam)} '
        '${foamOff <= 0 ? 'أبرد' : 'أسخن'} من الجو بـ'
        '${foamOff.abs().toStringAsFixed(1)}°، و'
        '${_roomName(SensorKind.normal)} '
        '${normalOff <= 0 ? 'أبرد' : 'أسخن'} من الجو بـ'
        '${normalOff.abs().toStringAsFixed(1)}°';
    final rateText = 'سعة التذبذب: الفوم ${foamRate.toStringAsFixed(2)}°/ساعة '
        'مقابل ${normalRate.toStringAsFixed(2)}°/ساعة للطوب العادي';
    final slopeText = _slopeText();

    final foamFarther = foamOff.abs() >= normalOff.abs();
    final foamSlower = foamRate <= normalRate;
    final farther = foamFarther ? 'الفوم' : 'الطوب العادي';
    final slower = foamSlower ? 'الفوم' : 'الطوب العادي';

    const limit = 'الأرقام دي بتوصف سلوك الغرفتين في الفترة دي، مش حكم على '
        'عزل المادة نفسها.';
    const fair = 'عشان المقارنة تبقى عادلة: نفس بداية الفترة للغرفتين، من غير '
        'تبريد أو تدفئة، وشمس واحدة على الغرفتين، وفترة ٢٤ ساعة على الأقل.';

    final head = [
      distText,
      rateText,
      if (slopeText.isNotEmpty) slopeText,
    ].join('. ');

    if (foamFarther != foamSlower) {
      return '$head. المؤشرين متعارضين: $farther أبعد عن الجو، و$slower '
          'أبطأ تغيّرًا — مش قادر أحدد مين عزلُه أحسن من البيانات دي. '
          '$limit $fair';
    }

    return '$head. $farther أبعد عن الجو وأبطأ تغيّرًا في الفترة دي. $limit';
  }

  /// «ميل الاتجاه: الفوم +0.90°/ساعة، والعادي +0.05°/ساعة»
  String _slopeText() {
    final f = slopeOf(SensorKind.foam);
    final n = slopeOf(SensorKind.normal);
    if (f == null || n == null) return '';
    String fmt(double v) => '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(2)}';
    return 'ميل الاتجاه: الفوم ${fmt(f)}°/ساعة، والعادي ${fmt(n)}°/ساعة';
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
    for (final k in [SensorKind.foam, SensorKind.normal]) {
      final t = trendLine(k);
      if (t != null) parts.add(t);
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
///
/// النافذة بتتحسب **من آخر قراية راجعة من البورد** ونرجع بالزمن لورا —
/// مفيش أي مقارنة بساعة الموبايل (DateTime.now) في أي مكان هنا.
/// لو البورد بيوقّت من النت بنفلتر بأوقات القرايات نفسها، ولو مفيش نت
/// (أو الوقت مش حقيقي) بنحسب عدد القرايات (كل قراية 5 دقايق) — ونفس النتيجة:
/// آخر N ساعة من آخر قراية.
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
  int? currentBoot,
}) {
  if (samples.isEmpty) {
    return RigComparison(
      hasData: false,
      sampleCount: 0,
      intervalSeconds: intervalSeconds,
    );
  }

  // فلترة «آخر تشغيل» بتتعمل بس لو رقم التشغيل في السجل موثوق.
  //
  // الرقم اللي في آخر سطر لوحده مش دليل: لو السجل قديم أو السطر الأخير
  // ناقص، عمود التشغيل بيطلع أرقام عشوائية، وساعتها الفلترة بتختار
  // قراية واحدة أو اتنين وتقول «قرايات قليلة» والقرايات موجودة.
  // المرجع الحقيقي هو رقم التشغيل اللي الجهاز بيقوله دلوقتي في /api/live.
  final lastBoot = samples.last.boot;
  final bootTrusted = currentBoot == null || currentBoot == lastBoot;
  var run = bootTrusted
      ? samples.where((s) => s.boot == lastBoot).toList()
      : samples;
  if (run.isEmpty) run = samples;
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
