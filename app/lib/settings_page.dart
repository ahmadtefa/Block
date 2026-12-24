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
import 'materials.dart';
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


/// محرر خصائص الطوب: نوع المادة + السمك، والقيم التفصيلية تحت «متقدم»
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
          text: (widget.walls.foamThickness * 100).toStringAsFixed(0)),
      'normal_thickness': TextEditingController(
          text: (widget.walls.normalThickness * 100).toStringAsFixed(0)),
      'foam_lambda': TextEditingController(
          text: (widget.walls.foamLambda ?? widget.walls.foamType.lambda)
              .toStringAsFixed(2)),
      'foam_density': TextEditingController(
          text: (widget.walls.foamDensity ?? widget.walls.foamType.density)
              .toStringAsFixed(0)),
      'foam_cp': TextEditingController(
          text: (widget.walls.foamCp ?? widget.walls.foamType.specificHeat)
              .toStringAsFixed(0)),
      'normal_lambda': TextEditingController(
          text: (widget.walls.normalLambda ?? widget.walls.normalType.lambda)
              .toStringAsFixed(2)),
      'normal_density': TextEditingController(
          text: (widget.walls.normalDensity ?? widget.walls.normalType.density)
              .toStringAsFixed(0)),
      'normal_cp': TextEditingController(
          text: (widget.walls.normalCp ?? widget.walls.normalType.specificHeat)
              .toStringAsFixed(0)),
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

  double? _num(String k) =>
      double.tryParse(_c[k]!.text.trim().replaceAll(',', '.'));

  void _save({bool advanced = false}) {
    final foamThickness =
        (_num('foam_thickness') ?? widget.walls.foamThickness * 100) / 100;
    final normalThickness =
        (_num('normal_thickness') ?? widget.walls.normalThickness * 100) / 100;
    widget.onChanged(widget.walls.copyWith(
      foamThickness: foamThickness,
      normalThickness: normalThickness,
      plasterThickness:
          (_num('plaster') ?? widget.walls.plasterThickness * 100) / 100,
      foamLambda: advanced ? _num('foam_lambda') : widget.walls.foamLambda,
      foamDensity: advanced ? _num('foam_density') : widget.walls.foamDensity,
      foamCp: advanced ? _num('foam_cp') : widget.walls.foamCp,
      normalLambda: advanced ? _num('normal_lambda') : widget.walls.normalLambda,
      normalDensity:
          advanced ? _num('normal_density') : widget.walls.normalDensity,
      normalCp: advanced ? _num('normal_cp') : widget.walls.normalCp,
    ));
  }

  /// اختيار نوع جديد: القيم المرجعية بترجع للجديد والتعديلات بتتمسح
  void _pickMaterial({required bool foam, required String id}) {
    final m =
        materialOr(id, foam ? kDefaultFoamMaterial : kDefaultNormalMaterial);
    final prefix = foam ? 'foam' : 'normal';
    _c['${prefix}_lambda']!.text = m.lambda.toStringAsFixed(2);
    _c['${prefix}_density']!.text = m.density.toStringAsFixed(0);
    _c['${prefix}_cp']!.text = m.specificHeat.toStringAsFixed(0);
    widget.onChanged(WallConfig(
      foamMaterial: foam ? m.id : widget.walls.foamMaterial,
      foamThickness: widget.walls.foamThickness,
      normalMaterial: foam ? widget.walls.normalMaterial : m.id,
      normalThickness: widget.walls.normalThickness,
      plasterThickness: widget.walls.plasterThickness,
      foamLambda: foam ? null : widget.walls.foamLambda,
      foamDensity: foam ? null : widget.walls.foamDensity,
      foamCp: foam ? null : widget.walls.foamCp,
      normalLambda: foam ? widget.walls.normalLambda : null,
      normalDensity: foam ? widget.walls.normalDensity : null,
      normalCp: foam ? widget.walls.normalCp : null,
    ));
  }

  Widget _thickness(String key) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text('السمك (سم)',
                  style: TextStyle(
                      fontSize: 11.5, color: mutedColor(context))),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                key: ValueKey(key),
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
                onEditingComplete: _save,
              ),
            ),
          ],
        ),
      );

  Widget _advancedField(String key, String label, String unit) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text('$label ($unit)',
                  maxLines: 2, style: const TextStyle(fontSize: 11.5)),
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
                onSubmitted: (_) => _save(advanced: true),
                onEditingComplete: () => _save(advanced: true),
              ),
            ),
          ],
        ),
      );

  Widget _materialDropdown({required bool foam}) {
    final current =
        foam ? widget.walls.foamMaterial : widget.walls.normalMaterial;
    return DropdownButtonFormField<String>(
      initialValue: current,
      isExpanded: true,
      // لون القايمة صريح: من غير كده البنود بتطلع نص غامق على خلفية غامقة
      dropdownColor: cardColor(context),
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        border: OutlineInputBorder(),
      ),
      style: TextStyle(
        fontFamily: kArabicFont,
        fontFamilyFallback: const ['Roboto'],
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      items: [
        for (final m in kWallMaterials)
          DropdownMenuItem(
            value: m.id,
            child: Text(
              m.label,
              style: TextStyle(
                fontFamily: kArabicFont,
                fontFamilyFallback: const ['Roboto'],
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        _pickMaterial(foam: foam, id: v);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedColor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('غرفة الفوم',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.bold, color: muted)),
        const SizedBox(height: 6),
        _materialDropdown(foam: true),
        if (widget.walls.foamType.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.walls.foamType.note!,
              style: TextStyle(fontSize: 10.5, height: 1.4, color: muted),
            ),
          ),
        _thickness('foam_thickness'),
        const SizedBox(height: 12),
        Text('غرفة الطوب العادي',
            style: TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.bold, color: muted)),
        const SizedBox(height: 6),
        _materialDropdown(foam: false),
        if (widget.walls.normalType.note != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              widget.walls.normalType.note!,
              style: TextStyle(fontSize: 10.5, height: 1.4, color: muted),
            ),
          ),
        _thickness('normal_thickness'),
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          title: Text('متقدم',
              style: TextStyle(
                  fontSize: 12, color: Theme.of(context).colorScheme.primary)),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'قيم المواد — بتتغير لوحدها لما تختار نوع تاني',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
            const SizedBox(height: 8),
            _advancedField('foam_lambda', 'توصيل الفوم λ', 'W/m·K'),
            _advancedField('foam_density', 'كثافة الفوم ρ', 'kg/m³'),
            _advancedField('foam_cp', 'حرارة الفوم النوعية', 'J/kg·K'),
            _advancedField('normal_lambda', 'توصيل العادي λ', 'W/m·K'),
            _advancedField('normal_density', 'كثافة العادي ρ', 'kg/m³'),
            _advancedField('normal_cp', 'حرارة العادي النوعية', 'J/kg·K'),
            _advancedField('plaster', 'سمك المحارة', 'سم'),
          ],
        ),
      ],
    );
  }
}
