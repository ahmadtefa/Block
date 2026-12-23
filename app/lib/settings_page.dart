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
  static const List<int> kRangeChoices = [6, 12, 24];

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
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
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
