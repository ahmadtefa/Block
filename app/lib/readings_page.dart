// ============================================================
// readings_page.dart — الصفحة الأولى: القرايات بس
// ------------------------------------------------------------
// • تلات بطاقات كبيرة: غرفة الفوم / غرفة الطوب العادي / الهوا بره
// • الرقم أكبر ما يمكن: بيتمدد على قد المساحة المتاحة (طولًا أو عرضًا)
// • في العرض الأفقي البطاقات بتترتب جنب بعض والأرقام بتكبر
// • مفيش رسم ولا إعدادات هنا — مكانهم صفحات تانية
// ============================================================

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'chart.dart';
import 'fmt.dart';
import 'theme.dart';

class ReadingsPage extends StatelessWidget {
  final Reading? reading;

  /// مصدر وقت الجهاز: NTP أو UP (عدّاد تشغيل)
  final String clock;

  /// حساسات قرايتها ما اتغيرتش والتانيين بيتغيروا
  final List<SensorKind> stuckSensors;
  final DateTime? lastUpdate;
  final String? error;
  final bool loading;
  final bool connected;
  final bool liveOn;
  final VoidCallback onRefresh;
  final DateTime Function() now;

  const ReadingsPage({
    super.key,
    required this.reading,
    this.clock = '',
    this.stuckSensors = const [],
    required this.lastUpdate,
    required this.error,
    required this.loading,
    required this.connected,
    required this.liveOn,
    required this.onRefresh,
    required this.now,
  });

  List<SensorKind> get _missing => [
        for (final k in SensorKind.values)
          if (reading != null && reading!.isMissing(k)) k,
      ];

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final gap = landscape ? 10.0 : 12.0;
    final tiles = [
      for (final k in SensorKind.values)
        Expanded(
          child: _SensorTile(
            kind: k,
            value: reading?.valueOf(k),
            missing: reading == null || reading!.isMissing(k),
            timeLabel: reading == null ? '—' : _timeLabel(reading!.time),
            landscape: landscape,
          ),
        ),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(landscape ? 12 : 14, 6, landscape ? 12 : 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _statusStrip(context),
            if (clock == 'DERIVED' || clock == 'UP') ...[
              const SizedBox(height: 2),
              Text(
                clock == 'DERIVED'
                    ? 'البورد مش متوصّل نت، فالتطبيق بيحسب وقت كل قراية من '
                        'ساعة الموبايل ومدة تشغيل البورد.'
                    : 'وقت الجهاز عدّاد تشغيل (البورد مش متوصّل نت) — '
                        'أوقات القرايات دي من بداية تشغيل البورد.',
                style: TextStyle(fontSize: 10.5, color: mutedColor(context)),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              _errorCard(context, error!),
            ],
            if (loading && reading == null) ...[
              const SizedBox(height: 10),
              _loadingCard(context),
            ],
            if (_missing.isNotEmpty) ...[
              const SizedBox(height: 10),
              _missingBanner(context),
            ],
            if (stuckSensors.isNotEmpty) ...[
              const SizedBox(height: 10),
              _stuckBanner(context),
            ],
            SizedBox(height: gap),
            Expanded(
              child: landscape
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < tiles.length; i++) ...[
                          if (i > 0) SizedBox(width: gap),
                          tiles[i],
                        ],
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < tiles.length; i++) ...[
                          if (i > 0) SizedBox(height: gap),
                          tiles[i],
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- شريط الحالة ----------

  Widget _statusStrip(BuildContext context) {
    final ok = connected;
    final color = ok ? kGoodColor : kBadColor;
    final at = lastUpdate;
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          ok ? 'متصل بالجهاز' : 'مش متصل',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: color,
          ),
        ),
        if (liveOn) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'وضع حي',
              style: TextStyle(
                fontSize: 10.5,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
        Expanded(
          child: Text(
            at == null
                ? 'آخر تحديث: —'
                : 'آخر تحديث ${fmtTime(at)} (${relativeAgo(at, now())})',
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
          ),
        ),
      ],
    );
  }

  // ---------- البطاقات ----------

  Widget _errorCard(BuildContext context, String msg) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kBadColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kBadColor.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.wifi_off, size: 18, color: kBadColor),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'مشكلة في الاتصال بالجهاز',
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
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: onRefresh,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );

  Widget _loadingCard(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardColor(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor(context)),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('بيتم تحميل القرايات من الجهاز…')),
          ],
        ),
      );

  Widget _missingBanner(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: kWarnColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kWarnColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            const Icon(Icons.sensors_off, size: 17, color: kWarnColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'حساس مفصول: ${_missing.map((k) => k.label).join(' و')} — '
                'التانيين بيسجلوا عادي. راجع السلك.',
                style: const TextStyle(fontSize: 11.5, height: 1.5),
              ),
            ),
          ],
        ),
      );

  /// تحذير واضح: حساس قاعد على نفس القراية والتانيين بيتغيروا
  Widget _stuckBanner(BuildContext context) {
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
                  'القراية مش بتتغير خالص من أكتر من ٣ ساعات والتانيين بيتغيروا — '
                  'غالبًا الحساس فاصل أو مش جوه الطوب. الأرقام اللي فوق مش موثوقة.',
                  style: TextStyle(fontSize: 11.5, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _timeLabel(String raw) {
    final t = parseDeviceTime(raw);
    if (t != null) return fmtTime(t);
    final up = parseUpSeconds(raw);
    if (up != null) {
      final h = (up % 86400) ~/ 3600;
      final m = (up % 3600) ~/ 60;
      final s = up % 60;
      return 'تشغيل +${two(h)}:${two(m)}:${two(s)}';
    }
    return raw.isEmpty ? '—' : raw;
  }
}

/// بطاقة حساس واحدة — اللون ثابت للحساس، والرقم بيكبر على قد المساحة
class _SensorTile extends StatelessWidget {
  final SensorKind kind;
  final double? value;
  final bool missing;
  final String timeLabel;
  final bool landscape;

  const _SensorTile({
    required this.kind,
    required this.value,
    required this.missing,
    required this.timeLabel,
    required this.landscape,
  });

  @override
  Widget build(BuildContext context) {
    final color = colorOf(kind);
    final labelSize = landscape ? 17.0 : 15.5;
    return Container(
      padding: EdgeInsets.fromLTRB(landscape ? 12 : 14, 12, landscape ? 12 : 14, 10),
      decoration: BoxDecoration(
        color: cardColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: missing ? 0.18 : 0.45), width: 1.2),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            color.withValues(alpha: missing ? 0.03 : 0.10),
            cardColor(context),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: missing ? mutedColor(context) : color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  kind.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: labelSize,
                    fontWeight: FontWeight.w600,
                    color: missing ? mutedColor(context) : color,
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  missing ? '—' : fmtTemp(value),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 150,
                    height: 1.05,
                    fontWeight: FontWeight.bold,
                    color: missing ? mutedColor(context) : color,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  timeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: mutedColor(context)),
                ),
              ),
              if (missing)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: kBadColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'مفصول',
                    style: TextStyle(fontSize: 10.5, color: kBadColor),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
