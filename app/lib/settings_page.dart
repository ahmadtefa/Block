// ============================================================
// settings_page.dart — صفحة الإعدادات
// ------------------------------------------------------------
// كل حاجة بتتظبط من هنا: عنوان الجهاز، مدة التحديث (الوضع الحي)،
// والفترة الزمنية اللي الرسم بيغطيها، وكمان تصدير تقرير PDF.
// القرايات نفسها مش هنا — مكانها الصفحة الأولى.
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'fmt.dart';
import 'iso13786.dart';
import 'prefs.dart';
import 'theme.dart';

class SettingsPage extends StatelessWidget {
  final TextEditingController urlController;
  final VoidCallback onConnect;
  final bool connecting;

  final bool liveOn;
  final ValueChanged<bool> onLiveChanged;
  final int pollSeconds;
  final ValueChanged<int> onPollChanged;

  final int rangeHours;
  final ValueChanged<int> onRangeChanged;

  /// خصائص الطوب (ISO 13786)
  final WallConfig walls;
  final ValueChanged<WallConfig>? onWallsChanged;

  final int intervalSeconds;
  final String clockLabel;
  final int boot;
  final int sensors;
  final String firmware;
  final bool oldFirmware;

  final bool exporting;
  final VoidCallback onExportPdf;

  const SettingsPage({
    super.key,
    required this.urlController,
    required this.onConnect,
    required this.connecting,
    required this.liveOn,
    required this.onLiveChanged,
    required this.pollSeconds,
    required this.onPollChanged,
    required this.rangeHours,
    required this.onRangeChanged,
    this.walls = const WallConfig(),
    this.onWallsChanged,
    required this.intervalSeconds,
    required this.clockLabel,
    required this.boot,
    required this.sensors,
    required this.firmware,
    required this.oldFirmware,
    required this.exporting,
    required this.onExportPdf,
  });

  static const List<int> kPollChoices = [2, 5, 10, 30];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          _card(
            context,
            title: 'عنوان الجهاز',
            icon: Icons.router_outlined,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: urlController,
                      keyboardType: TextInputType.url,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        isDense: true,
                        border: const OutlineInputBorder(),
                        hintText: 'http://192.168.4.1',
                        filled: true,
                        fillColor: bgColor(context),
                      ),
                      onSubmitted: (_) => onConnect(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: connecting ? null : onConnect,
                    child: const Text('اتصال'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'وصّل الموبايل على شبكة InsulationRig (بالباسورد اللي حاططه في '
                'الفيرموير) الأول، وبعدين اكتب عنوان الجهاز.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: mutedColor(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            context,
            title: 'مدة التحديث',
            icon: Icons.timer_outlined,
            children: [
              _chips(
                context,
                choices: kPollChoices,
                selected: pollSeconds,
                label: (v) => '$v ثانية',
                onSelected: onPollChanged,
              ),
              const SizedBox(height: 8),
              Text(
                'كل قد إيه التطبيق يسأل الجهاز عن قراية جديدة وهو في الوضع الحي. '
                'السجل المحفوظ على الجهاز بيفضل ${intervalLabel(intervalSeconds)}.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: mutedColor(context),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('الوضع الحي', style: TextStyle(fontSize: 13.5)),
                subtitle: Text(
                  liveOn ? 'شغال — القراية بتتحدث لوحدها' : 'واقف — التحديث يدوي',
                  style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
                ),
                value: liveOn,
                onChanged: onLiveChanged,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            context,
            title: 'الفترة الزمنية للرسم',
            icon: Icons.timeline_outlined,
            children: [
              _chips(
                context,
                choices: kRangeChoices,
                selected: rangeHours,
                label: (v) => '$v ساعة',
                onSelected: onRangeChanged,
              ),
              const SizedBox(height: 8),
              Text(
                'الرسم في صفحة «الرسم» بيغطي آخر $rangeHours ساعة من القرايات المحفوظة.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: mutedColor(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            context,
            title: 'تقرير PDF',
            icon: Icons.picture_as_pdf_outlined,
            children: [
              Text(
                'بيتصدّر من القرايات اللي في الفترة المختارة، ومعاه صورة الرسم '
                'وجداول القرايات والنتيجة.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: mutedColor(context),
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: exporting ? null : onExportPdf,
                icon: exporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(exporting ? 'بيتجهّز…' : 'تصدير تقرير PDF'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            context,
            title: 'عن الجهاز',
            icon: Icons.memory_outlined,
            children: [
              _kv(context, 'السجل المحفوظ', intervalLabel(intervalSeconds)),
              _kv(context, 'مصدر الوقت', clockLabel),
              _kv(context, 'رقم التشغيل', boot == 0 ? '—' : '$boot'),
              _kv(context, 'الحساسات', sensors == 0 ? '—' : '$sensors'),
              _kv(context, 'الفيرموير', firmware.isEmpty ? '—' : firmware),
            ],
          ),
          if (oldFirmware) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: kWarnColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kWarnColor.withValues(alpha: 0.45)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 16, color: kWarnColor),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'الجهاز شغال بفيرموير قديم (مفيش قراية لحظية) — بنعرض آخر '
                      'قراية محفوظة بدالها. حدّث الفيرموير لـ 1.1 لو عايز القراية '
                      'اللحظية.',
                      style: TextStyle(fontSize: 11.5, height: 1.5, color: kWarnColor),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (onWallsChanged != null)
            _card(
              context,
              title: 'خصائص الطوب (الحساب النظري)',
              icon: Icons.foundation_outlined,
              children: [
                Text(
                  'قيم مرجعية من جداول ISO 10456 — عدّلها لو عندك قياس للطوب '
                  'اللي عندك. الحساب النظري بيستخدمها.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: mutedColor(context),
                  ),
                ),
                const SizedBox(height: 10),
                _WallFields(walls: walls, onChanged: onWallsChanged!),
              ],
            ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) =>
      Material(
        color: cardColor(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: lineColor(context)),
        ),
        child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
        ),
      );

  Widget _chips(
    BuildContext context, {
    required List<int> choices,
    required int selected,
    required String Function(int) label,
    required ValueChanged<int> onSelected,
  }) =>
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final v in choices)
            ChoiceChip(
              label: Text(label(v), style: const TextStyle(fontSize: 12.5)),
              selected: v == selected,
              onSelected: (_) => onSelected(v),
            ),
        ],
      );

  Widget _kv(BuildContext context, String label, String value) => Padding(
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
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
}


/// محرر خصائص الطوب: سمك/λ/ρ/cp لكل نوع + سمك المحارة
class _WallFields extends StatefulWidget {
  final WallConfig walls;
  final ValueChanged<WallConfig> onChanged;

  const _WallFields({required this.walls, required this.onChanged});

  @override
  State<_WallFields> createState() => _WallFieldsState();
}

class _WallFieldsState extends State<_WallFields> {
  late final Map<String, TextEditingController> _c;

  @override
  void initState() {
    super.initState();
    _c = {
      'foam_thickness': TextEditingController(
          text: (widget.walls.foam.thickness * 100).toStringAsFixed(0)),
      'foam_lambda': TextEditingController(
          text: widget.walls.foam.lambda.toStringAsFixed(2)),
      'foam_density': TextEditingController(
          text: widget.walls.foam.density.toStringAsFixed(0)),
      'foam_cp': TextEditingController(
          text: widget.walls.foam.specificHeat.toStringAsFixed(0)),
      'normal_thickness': TextEditingController(
          text: (widget.walls.normal.thickness * 100).toStringAsFixed(0)),
      'normal_lambda': TextEditingController(
          text: widget.walls.normal.lambda.toStringAsFixed(2)),
      'normal_density': TextEditingController(
          text: widget.walls.normal.density.toStringAsFixed(0)),
      'normal_cp': TextEditingController(
          text: widget.walls.normal.specificHeat.toStringAsFixed(0)),
      'plaster': TextEditingController(
          text: (widget.walls.plasterThickness * 100).toStringAsFixed(1)),
    };
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  double _v(String k, double fallback) =>
      double.tryParse(_c[k]!.text.trim().replaceAll(',', '.')) ?? fallback;

  void _save() {
    Layer brick(String p, Layer base) => Layer(
          name: base.name,
          thickness: _v('${p}_thickness', base.thickness * 100) / 100,
          lambda: _v('${p}_lambda', base.lambda),
          density: _v('${p}_density', base.density),
          specificHeat: _v('${p}_cp', base.specificHeat),
        );
    widget.onChanged(WallConfig(
      foam: brick('foam', widget.walls.foam),
      normal: brick('normal', widget.walls.normal),
      plasterThickness: _v('plaster', widget.walls.plasterThickness * 100) / 100,
    ));
  }

  Widget _field(String key, String label, String unit) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                '$label ($unit)',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _c[key],
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  border: OutlineInputBorder(),
                ),
                style: const TextStyle(fontSize: 13),
                textAlign: TextAlign.center,
                onSubmitted: (_) => _save(),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('الطوب الرغوي',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.bold, color: muted)),
        const SizedBox(height: 6),
        _field('foam_thickness', 'السمك', 'سم'),
        _field('foam_lambda', 'توصيل λ', 'W/m·K'),
        _field('foam_density', 'كثافة ρ', 'kg/m³'),
        _field('foam_cp', 'حرارة نوعية', 'J/kg·K'),
        const SizedBox(height: 6),
        Text('الطوب العادي',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.bold, color: muted)),
        const SizedBox(height: 6),
        _field('normal_thickness', 'السمك', 'سم'),
        _field('normal_lambda', 'توصيل λ', 'W/m·K'),
        _field('normal_density', 'كثافة ρ', 'kg/m³'),
        _field('normal_cp', 'حرارة نوعية', 'J/kg·K'),
        const SizedBox(height: 6),
        _field('plaster', 'سمك المحارة', 'سم'),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('احفظ الخصائص'),
          ),
        ),
      ],
    );
  }
}
