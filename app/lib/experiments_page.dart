// ============================================================
// experiments_page.dart — التجارب المسماة وأرشيفها
// ------------------------------------------------------------
// • ابدأ تجربة باسم (افتراضي فيه التاريخ) واقفلها لما تخلص.
// • قائمة التجارب المحفوظة على الجهاز، وتختار واحدة للتحليل.
// • تختار اتنين وتشوف أرقامهم جنب بعض والفرق بينهم.
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'compare.dart';
import 'experiment.dart';
import 'theme.dart';

class ExperimentsPage extends StatelessWidget {
  final List<Experiment> experiments;
  final Experiment? selected;
  final bool storeReady;
  final String? storeError;

  final VoidCallback onStart;
  final VoidCallback onStop;
  final ValueChanged<Experiment?> onSelect;
  final void Function(Experiment, String) onRename;
  final void Function(Experiment) onDelete;

  /// تحليل تجربة (بيتحسب من القرايات)
  final RigComparison Function(Experiment) analysisOf;

  final bool comparing;
  final Experiment? compareA;
  final Experiment? compareB;
  final VoidCallback onToggleCompare;
  final void Function(Experiment) onPickCompare;

  const ExperimentsPage({
    super.key,
    required this.experiments,
    required this.selected,
    required this.storeReady,
    required this.storeError,
    required this.onStart,
    required this.onStop,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
    required this.analysisOf,
    required this.comparing,
    required this.compareA,
    required this.compareB,
    required this.onToggleCompare,
    required this.onPickCompare,
  });

  @override
  Widget build(BuildContext context) {
    Experiment? open;
    for (final e in experiments) {
      if (e.isOpen) {
        open = e;
        break;
      }
    }
    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          _currentCard(context, open),
          const SizedBox(height: 12),
          if (!storeReady)
            Text(
              storeError == null
                  ? 'بيتم تحميل أرشيف التجارب…'
                  : 'أرشيف التجارب مش متاح: $storeError',
              style: TextStyle(fontSize: 12, color: mutedColor(context)),
            ),
          if (experiments.isEmpty && storeReady) _emptyCard(context),
          if (experiments.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'التجارب المحفوظة (${experiments.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: onToggleCompare,
                  icon: Icon(
                    comparing ? Icons.close : Icons.compare_arrows,
                    size: 18,
                  ),
                  label: Text(comparing ? 'إلغاء المقارنة' : 'قارن اتنين'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final e in experiments) ...[
              _experimentCard(context, e),
              const SizedBox(height: 8),
            ],
          ],
          if (comparing) ...[
            const SizedBox(height: 4),
            _compareCard(context),
          ],
        ],
      ),
    );
  }

  Widget _currentCard(BuildContext context, Experiment? open) {
    final color = open == null ? lineColor(context) : kGoodColor;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.science_outlined,
                  size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              const Text(
                'التجربة الحالية',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const Spacer(),
              if (open != null)
                const Text(
                  'مفتوحة',
                  style: TextStyle(
                    fontSize: 11,
                    color: kGoodColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            open == null
                ? 'مفيش تجربة مفتوحة — التحليل شغال على آخر فترة (٦/١٢/٢٤ ساعة).'
                : '${open.name} — ${open.rangeLabel}',
            style:
                TextStyle(fontSize: 12.5, height: 1.6, color: mutedColor(context)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (open == null)
                FilledButton.icon(
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('ابدأ تجربة'),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: onStop,
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('اقفل التجربة'),
                ),
              if (selected != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: TextButton(
                    onPressed: () => onSelect(null),
                    child: const Text(
                      'رجّع لآخر فترة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lineColor(context)),
        ),
        child: Text(
          'لسه مفيش تجارب محفوظة. اضغط «ابدأ تجربة» قبل ما تسيب البورد يشتغل، '
          'واقفلها لما تخلص — الأرقام بتتحسب على التجربة بس.',
          style: TextStyle(fontSize: 12, height: 1.6, color: mutedColor(context)),
        ),
      );

  Widget _experimentCard(BuildContext context, Experiment e) {
    final isSelected = selected?.id == e.id;
    final isA = compareA?.id == e.id;
    final isB = compareB?.id == e.id;
    final c = analysisOf(e);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: comparing
          ? () => onPickCompare(e)
          : () => onSelect(isSelected ? null : e),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isA || isB
                ? Theme.of(context).colorScheme.primary
                : (isSelected ? kGoodColor : lineColor(context)),
            width: isA || isB || isSelected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (isA || isB)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isA ? 'أ' : 'ب',
                      style: const TextStyle(fontSize: 10.5),
                    ),
                  )
                else if (e.isOpen)
                  const Text(
                    'مفتوحة',
                    style: TextStyle(fontSize: 10.5, color: kGoodColor),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${e.rangeLabel} • ${e.durationLabel} • ${c.sampleCount} قراية',
              style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _miniValue(context, 'عزل الفوم',
                      c.insulationOf(SensorKind.foam), kFoamColor),
                ),
                Expanded(
                  child: _miniValue(context, 'عزل العادي',
                      c.insulationOf(SensorKind.normal), kNormalColor),
                ),
                IconButton(
                  tooltip: 'اسم التجربة',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _renameDialog(context, e),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'مسح',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onDelete(e),
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniValue(BuildContext context, String label, double? pct, Color color) =>
      Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '$label ${pct == null ? '—' : '${pct.round()}٪'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      );

  Future<void> _renameDialog(BuildContext context, Experiment e) async {
    final ctrl = TextEditingController(text: e.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم التجربة'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) onRename(e, name);
  }

  Widget _compareCard(BuildContext context) {
    final a = compareA, b = compareB;
    if (a == null || b == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor(context)),
        ),
        child: Text(
          'اختار تجربتين من القائمة (${a == null ? 'أ' : 'ب'} لسه) — '
          'اضغط على التجربة وهيتبدّل ترتيبها.',
          style: TextStyle(fontSize: 12, color: mutedColor(context)),
        ),
      );
    }
    final ca = analysisOf(a);
    final cb = analysisOf(b);

    String pct(double? v) => v == null ? '—' : '${v.round()}٪';
    String num1(double? v) => v == null ? '—' : v.toStringAsFixed(2);

    Widget row(String label, String va, String vb, String diff) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(label,
                    style: TextStyle(fontSize: 11.5, color: mutedColor(context))),
              ),
              Expanded(
                flex: 2,
                child: Text(va,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                flex: 2,
                child: Text(vb,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                flex: 2,
                child: Text(diff,
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 11.5, color: mutedColor(context))),
              ),
            ],
          ),
        );

    String diffOf(double? x, double? y, {bool pct = false}) {
      if (x == null || y == null) return '—';
      final d = y - x;
      final sign = d >= 0 ? '+' : '−';
      final v = pct ? d.abs().round().toString() : d.abs().toStringAsFixed(2);
      return '$sign$v${pct ? '٪' : ''}';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: lineColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'مقارنة: ${a.name} مقابل ${b.name}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 10),
          row('', 'أ', 'ب', 'الفرق'),
          const Divider(height: 12),
          row('تخفيض تذبذب الفوم', pct(ca.insulationOf(SensorKind.foam)),
              pct(cb.insulationOf(SensorKind.foam)),
              diffOf(ca.insulationOf(SensorKind.foam),
                  cb.insulationOf(SensorKind.foam), pct: true)),
          row('تخفيض تذبذب الطوب العادي', pct(ca.insulationOf(SensorKind.normal)),
              pct(cb.insulationOf(SensorKind.normal)),
              diffOf(ca.insulationOf(SensorKind.normal),
                  cb.insulationOf(SensorKind.normal), pct: true)),
          row('معدل تغير الفوم °/س', num1(ca.rateOf(SensorKind.foam)),
              num1(cb.rateOf(SensorKind.foam)),
              diffOf(ca.rateOf(SensorKind.foam), cb.rateOf(SensorKind.foam))),
          row('درجات-ساعة الفوم', num1(ca.degreeHoursOf(SensorKind.foam)),
              num1(cb.degreeHoursOf(SensorKind.foam)),
              diffOf(ca.degreeHoursOf(SensorKind.foam),
                  cb.degreeHoursOf(SensorKind.foam))),
          row('درجات-ساعة العادي', num1(ca.degreeHoursOf(SensorKind.normal)),
              num1(cb.degreeHoursOf(SensorKind.normal)),
              diffOf(ca.degreeHoursOf(SensorKind.normal),
                  cb.degreeHoursOf(SensorKind.normal))),
          row('بطء استجابة الفوم', formatHours(ca.foamLagHours),
              formatHours(cb.foamLagHours), ''),
          row('عدد القرايات', '${ca.sampleCount}', '${cb.sampleCount}',
              diffOf(ca.sampleCount.toDouble(), cb.sampleCount.toDouble())),
        ],
      ),
    );
  }
}
