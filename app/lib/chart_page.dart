// ============================================================
// chart_page.dart — صفحة القرايات البيانية
// ------------------------------------------------------------
// الرسم لوحده في صفحة مستقلة، وتحته النتيجة المكتوبة (ذروة كل حساس،
// تأخير الذروة، والفرق اللحظي بين الغرفتين).
// الفترة الزمنية (6/12/24 ساعة) بتتظبط من صفحة الإعدادات.
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'chart.dart';
import 'compare.dart';
import 'experiment.dart';
import 'fmt.dart';
import 'iso13786.dart';
import 'prefs.dart';
import 'theme.dart';

class ChartPage extends StatelessWidget {
  final List<Sample> samples;

  /// الجهاز بيرد على القراية اللحظية (حتى لو مفيش قرايات محفوظة)
  final bool deviceAnswers;

  /// خطأ سحب القرايات المحفوظة (لو حصل)
  final String? historyError;

  /// آخر مرة السجل رجع فيها تمام (عشان نقول إن اللي معروض قديم)
  final DateTime? historyOkAt;

  /// عدد السطور التالفة اللي اتخطّت في آخر رد
  final int historySkipped;

  /// «جرّب تاني»
  final VoidCallback? onRetryHistory;

  /// القيمة النظرية (ISO 13786) — اختيارية
  final WallPairComparison? theory;

  /// خصائص الطوب فيها نوع قيمه غير معروفة → الحساب النظري متوقف
  final bool wallUnknown;

  /// التجربة اللي التحليل بيتحسب عليها (null = آخر فترة)
  final Experiment? experiment;

  /// الوضع الحالي: تحليل على التجربة؟
  final bool experimentMode;

  /// فيه تجارب محفوظة (زرار «التجربة» بيتفعّل بيها)
  final bool hasExperiments;

  /// تغيير الفترة: null = التجربة، ٦/١٢/٢٤ = آخر فترة بالساعات
  final ValueChanged<int?>? onRangeMode;

  /// حساسات واقفة
  final List<SensorKind> stuckSensors;
  final int intervalSeconds;
  final int rangeHours;
  final RigComparison comparison;

  const ChartPage({
    super.key,
    required this.samples,
    this.deviceAnswers = false,
    this.historyError,
    this.historyOkAt,
    this.historySkipped = 0,
    this.onRetryHistory,
    this.theory,
    this.wallUnknown = false,
    this.experiment,
    this.experimentMode = false,
    this.hasExperiments = false,
    this.onRangeMode,
    this.stuckSensors = const [],
    required this.intervalSeconds,
    required this.rangeHours,
    required this.comparison,
  });

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final chart = Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'الرسم البياني',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                Flexible(
                  child: Text(
                    'آخر $rangeHours ساعة من آخر قراية • ${samples.length} قراية',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
                  ),
                ),
              ],
            ),
            if (historySkipped > 0) ...[
              const SizedBox(height: 4),
              Text(
                '$historySkipped سطر في رد البورد مش مفهوم — اتخطّى والباقي مرسوم',
                style: TextStyle(fontSize: 11, color: mutedColor(context)),
              ),
            ],
            const SizedBox(height: 10),
            if (samples.length < 2)
              SizedBox(
                height: 200,
                child: Center(
                  child: Text(
                    samples.isEmpty && deviceAnswers
                        ? 'الجهاز بيرد على القراية اللحظية، بس مفيش قرايات '
                            'محفوظة راجعة من /api/history — يعني ملف السجل على '
                            'البورد نفسه فاضي أو مش بيتكتب.'
                        : 'محتاج قرايتين على الأقل في الفترة دي علشان يرسم',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: mutedColor(context)),
                  ),
                ),
              )
            else
              TempChart(
                samples: samples,
                intervalSeconds: intervalSeconds,
                rangeHours: rangeHours,
              ),
          ],
        ),
      ),
    );

    final result = _resultCard(context);
    return SafeArea(
      top: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(landscape ? 12 : 14, 8, landscape ? 12 : 14, 20),
        children: [
          if (onRangeMode != null) ...[
            _rangeBar(context),
            const SizedBox(height: 10),
          ],
          _experimentStrip(context),
          const SizedBox(height: 10),
          if (stuckSensors.isNotEmpty) ...[
            _stuckCard(context),
            const SizedBox(height: 10),
          ],
          _degreeHoursCard(context),
          if (comparison.validity.blocking.isNotEmpty) ...[
            const SizedBox(height: 12),
            _validityCard(context),
          ],
          if (comparison.validity.blocking.isEmpty &&
              comparison.validity.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              comparison.validity.noteLine,
              style: TextStyle(
                  fontSize: 11, height: 1.45, color: mutedColor(context)),
            ),
          ],
          const SizedBox(height: 12),
          if (historyError != null) ...[
            _historyErrorCard(context, historyError!),
            const SizedBox(height: 12),
          ],
          _exposureSection(context),
          if (theory == null && wallUnknown) ...[
            _unknownWallCard(context),
            const SizedBox(height: 10),
          ],
          if (theory != null) ...[
            const SizedBox(height: 12),
            _theoryCard(context, theory!),
          ],
          const SizedBox(height: 12),
          chart,
          const SizedBox(height: 12),
          result,
        ],
      ),
    );
  }

  /// شريط «التجربة الحالية: … من … لـ…»
  Widget _experimentStrip(BuildContext context) {
    final e = experiment;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: e == null
              ? lineColor(context)
              : kGoodColor.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            e == null ? Icons.timeline_outlined : Icons.science_outlined,
            size: 16,
            color: e == null
                ? mutedColor(context)
                : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              e == null
                  ? 'التحليل على آخر $rangeHours ساعة (من آخر قراية)'
                  : 'التجربة الحالية: ${e.name} — ${e.rangeLabel}',
              maxLines: 2,
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  /// درجات-ساعة فوق ٢٦° لكل حساس
  Widget _degreeHoursCard(BuildContext context) {
    final c = comparison;
    Widget cell(SensorKind k) {
      final v = c.degreeHoursOf(k);
      return Expanded(
        child: Column(
          children: [
            Text(
              k.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colorOf(k),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                v == null ? '—' : v.toStringAsFixed(1),
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: 40,
                  height: 1.1,
                  fontWeight: FontWeight.bold,
                  color: colorOf(k),
                ),
              ),
            ),
            Text(
              'درجة-ساعة',
              style: TextStyle(fontSize: 9.5, color: mutedColor(context)),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: lineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'درجات-ساعة فوق ٢٦°',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(children: [
            cell(SensorKind.foam),
            cell(SensorKind.normal),
            cell(SensorKind.ambient),
          ]),
          const SizedBox(height: 6),
          Text(
            'مجموع (الحرارة − ٢٦) × عدد الساعات للأجزاء اللي فوق ٢٦ بس — '
            'كل ما يقل، الجو كان أبرد جوه.',
            style: TextStyle(
                fontSize: 10.5, color: mutedColor(context), height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _stuckCard(BuildContext context) {
    final names = stuckSensors.map((k) => k.label).join(' و');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: kBadColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBadColor.withValues(alpha: 0.55), width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, size: 22, color: kBadColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'حساس واقف: $names',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: kBadColor,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'القراية ثابتة من أكتر من ٣ ساعات والتانيين بيتغيروا — '
                  'تخفيض التذبذب والمعدلات مش موثوقة.',
                  style: TextStyle(fontSize: 11.5, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyErrorCard(BuildContext context, String msg) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kBadColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kBadColor.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.sd_card_alert_outlined, size: 18, color: kBadColor),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'مش قادر أسحب القرايات المحفوظة من البورد',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: kBadColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(msg, style: const TextStyle(fontSize: 12, height: 1.5)),
            if (historyOkAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'اللي تحت آخر نسخة نجحت ${fmtTime(historyOkAt!)} — مش قراية جديدة',
                style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
              ),
            ],
            if (onRetryHistory != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  onPressed: onRetryHistory,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('جرّب تاني'),
                ),
              ),
            ],
          ],
        ),
      );

  // ---------- شريط الفترة ----------

  Widget _rangeBar(BuildContext context) {
    final muted = mutedColor(context);
    Widget chip(String label, int? hours, bool selected, bool enabled) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 12.5)),
          selected: selected,
          showCheckmark: false,
          onSelected: enabled && onRangeMode != null
              ? (_) => onRangeMode!(hours)
              : null,
          labelStyle: TextStyle(
            color: selected ? null : (enabled ? null : muted),
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final h in kRangeChoices)
            chip('$h ساعة', h, !experimentMode && rangeHours == h, true),
          chip('التجربة', null, experimentMode, hasExperiments),
        ],
      ),
    );
  }

  Widget _unknownWallCard(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: lineColor(context)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.help_outline,
                size: 18, color: mutedColor(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('المتوقع نظريًا: غير معروف',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5)),
                  const SizedBox(height: 4),
                  Text(
                    'في نوع طوب مختار مفيش له قيم منشورة موثوقة (كثافة وλ)، '
                    'فمش بنحسب عليه حاجة. اختار نوع تاني أو اكتب القيم من '
                    '«متقدم» في الإعدادات.',
                    style: TextStyle(
                        fontSize: 11.5, height: 1.45, color: mutedColor(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  // ---------- المتوقع نظريًا (ISO 13786) ----------

  Widget _theoryCard(BuildContext context, WallPairComparison t) {
    final muted = mutedColor(context);
    Widget row(String label, SensorKind k, Iso13786Result res, double thickness) {
      final measured = comparison.insulationOf(k);
      final diff =
          measured == null ? null : measured - res.insulationPercent;
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$label — ${(thickness * 100).round()} سم',
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            Text(
              'نظريًا: تخفيض ${res.insulationPercent.round()}٪ · '
              'f = ${res.decrementFactor.toStringAsFixed(2)} · '
              'إزاحة ${res.timeShiftHours.toStringAsFixed(1)} ساعة · '
              'U = ${res.u.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: muted),
            ),
            Text(
              diff == null
                  ? 'المقاس: مش متاح'
                  : 'المقاس: ${measured!.round()}٪ — الفرق '
                      '${diff.abs().round()} نقطة '
                      '${diff >= 0 ? 'أعلى' : 'أقل'} من النظري',
              style: TextStyle(fontSize: 11.5, height: 1.4, color: muted),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: lineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.functions,
                  size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'المتوقع نظريًا (ISO 13786)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'قيم مواد مرجعية مش مقاسة على حيطتك — تعدّلها من الإعدادات.',
            style: TextStyle(fontSize: 10.5, color: muted),
          ),
          row('غرفة الفوم', SensorKind.foam, t.foamOwn, t.foamThickness),
          row('غرفة الطوب العادي', SensorKind.normal, t.normalOwn,
              t.normalThickness),
          const SizedBox(height: 8),
          Text(
            t.sameThicknessNote,
            style: TextStyle(fontSize: 11, height: 1.45, color: muted),
          ),
        ],
      ),
    );
  }

  // ---------- صلاحية القياس ----------

  Widget _validityCard(BuildContext context) {
    final v = comparison.validity;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: kWarnColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: kWarnColor.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, size: 18, color: kWarnColor),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'القياس مش صالح للحكم على العزل',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: kWarnColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'الأرقام اللي تحت بتتغير مع ظرف القياس — استخدمها كمؤشر، '
            'مش كرقم نهائي.',
            style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
          ),
          for (final c in v.blocking) ...[
            const SizedBox(height: 8),
            Text(
              '• ${c.label} (${c.detail})',
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 10, top: 2),
              child: Text(
                c.fix,
                style: TextStyle(
                    fontSize: 11, height: 1.4, color: mutedColor(context)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- مين بيتأثر بالجو أكتر ----------

  Widget _exposureSection(BuildContext context) {
    final c = comparison;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: lineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows,
                  size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'مين أبعد عن الجو وأبطأ تغيّرًا؟',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            c.exposureSummary,
            style: const TextStyle(fontSize: 13, height: 1.6),
          ),
          const SizedBox(height: 6),
          Text(
            _methodLine(c),
            style: TextStyle(fontSize: 10.5, color: mutedColor(context)),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _exposureTile(context, SensorKind.foam)),
                const SizedBox(width: 10),
                Expanded(child: _exposureTile(context, SensorKind.normal)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _methodLine(RigComparison c) {
    final rate = c.ambientRate;
    final rateText =
        rate == null ? '—' : '${rate.toStringAsFixed(2)}° في الساعة';
    return 'الجو بره بيتغير $rateText • '
        'المعدل = (أعلى − أقل) ÷ عدد ساعات الفترة';
  }

  Widget _exposureTile(BuildContext context, SensorKind kind) {
    final c = comparison;
    final color = colorOf(kind);
    final pct = c.insulationOf(kind);
    final rate = c.rateOf(kind);
    final gap = c.instantGapToAmbient(kind);
    final lag = kind == SensorKind.foam ? c.foamLagHours : c.normalLagHours;
    final steady = c.ambientRateSteady;
    final valid = c.validity.blocking.isEmpty;
    final bigText = pct != null ? '${pct.round()}%' : (steady ? 'ثابت' : '—');
    // القياس مش صالح: الرقم يفضل معروض بس باهت مش كرقم واثق
    final bigColor = valid ? color : color.withValues(alpha: 0.45);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.2),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [color.withValues(alpha: 0.12), cardColor(context)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            kind.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              bigText,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 64,
                height: 1.1,
                fontWeight: FontWeight.bold,
                color: bigColor,
              ),
            ),
          ),
          Text(
            valid ? 'تخفيض تذبذب الجو' : 'تخفيض التذبذب — مؤشر مش نهائي',
            style: TextStyle(fontSize: 11, color: mutedColor(context)),
          ),
          const SizedBox(height: 10),
          _mini(
            context,
            'معدل التغير',
            rate == null ? '—' : '${rate.toStringAsFixed(2)}°/ساعة',
          ),
          const SizedBox(height: 4),
          _mini(
            context,
            'مُعامل التخفيض DF',
            c.decrementFactorOf(kind) == null
                ? '—'
                : c.decrementFactorOf(kind)!.toStringAsFixed(2),
          ),
          const SizedBox(height: 4),
          _mini(
            context,
            'دلوقتي',
            gap == null
                ? '—'
                : '${gap >= 0 ? 'أبرد بـ' : 'أسخن بـ'} '
                    '${gap.abs().toStringAsFixed(1)}°',
          ),
          const SizedBox(height: 4),
          _mini(context, 'بطء الاستجابة', _shortHours(lag)),
        ],
      ),
    );
  }

  /// صيغة قصيرة للساعات جوه بطاقة صغيرة: «3س 25د»
  String _shortHours(double? h) {
    if (h == null) return '—';
    final total = (h * 60).round();
    final hours = total ~/ 60;
    final minutes = total % 60;
    if (hours == 0) return '$minutes د';
    if (minutes == 0) return '$hours س';
    return '$hours س $minutes د';
  }

  Widget _mini(BuildContext context, String label, String value) => Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: mutedColor(context)),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 5,
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      );

  Widget _resultCard(BuildContext context) {
    final c = comparison;
    final has = c.hasData;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: has ? kGoodColor.withValues(alpha: 0.08) : cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: has ? kGoodColor.withValues(alpha: 0.35) : lineColor(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(has ? Icons.insights : Icons.hourglass_empty,
                  size: 18, color: kGoodColor),
              const SizedBox(width: 8),
              const Text(
                'النتيجة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _kv(context, 'أعلى حرارة — غرفة الفوم', fmtTemp(c.peakFoam), kFoamColor),
          _kv(context, 'أعلى حرارة — غرفة الطوب العادي', fmtTemp(c.peakNormal),
              kNormalColor),
          _kv(context, 'أعلى حرارة بره', fmtTemp(c.peakAmbient), kAmbientColor),
          _kv(context, 'تأخير ذروة الفوم', formatHours(c.foamLagHours), null),
          _kv(context, 'تأخير ذروة الطوب العادي', formatHours(c.normalLagHours),
              null),
          _kv(
            context,
            'الفرق اللحظي بين الغرفتين',
            c.instantDelta == null
                ? '—'
                : '${c.instantDelta!.abs().toStringAsFixed(1)}° '
                    '(${c.instantDelta! <= 0 ? 'الفوم أبرد' : 'الفوم أسخن'})',
            null,
          ),
          const SizedBox(height: 10),
          Text(c.verdict, style: const TextStyle(fontSize: 13, height: 1.7)),
          if (c.details.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              c.details,
              style: TextStyle(
                fontSize: 11,
                color: mutedColor(context),
                height: 1.6,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String label, String value, Color? color) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 12, color: mutedColor(context)),
              ),
            ),
            Text(
              value,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      );
}
