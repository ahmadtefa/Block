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
import 'fmt.dart';
import 'theme.dart';

class ChartPage extends StatelessWidget {
  final List<Sample> samples;
  final int intervalSeconds;
  final int rangeHours;
  final RigComparison comparison;

  const ChartPage({
    super.key,
    required this.samples,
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
                Text(
                  'آخر $rangeHours ساعة • ${samples.length} قراية',
                  style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (samples.length < 2)
              SizedBox(
                height: 200,
                child: Center(
                  child: Text(
                    'محتاج قرايتين على الأقل في الفترة دي علشان يرسم',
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
          chart,
          const SizedBox(height: 12),
          result,
        ],
      ),
    );
  }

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
