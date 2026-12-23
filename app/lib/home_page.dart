// ============================================================
// home_page.dart — الشاشة الرئيسية
// ------------------------------------------------------------
// • شريط حالة الاتصال + مؤشر آخر تحديث + سحب للتحديث
// • كارت لكل حساس: الاسم، الحرارة، وقت القراية، وحالة «مفصول»
// • اختيار الفترة: 6 / 12 / 24 ساعة
// • رسم بياني + كارت النتيجة + جملة واحدة
// • الوضع الحي: قراية كل ثانيتين من /api/live (ولو الفيرموير قديم
//   بيرجع لـ /api/latest ويقول للمستخدم)
// • زرار تصدير PDF
// السجل المحفوظ على الجهاز يفضل كل 5 دقايق — الوضع الحي مش بيسجل.
// ============================================================

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'api.dart';
import 'chart.dart';
import 'compare.dart';
import 'fmt.dart';
import 'pdf_report.dart';
import 'theme.dart';

class HomePage extends StatefulWidget {
  /// عميل الجهاز — الاختبارات بتحط واحد وهمي
  final RigClient? client;

  /// تشغيل المؤقتات والسحب من الشبكة (الاختبارات بتقفله)
  final bool autoPoll;

  final Reading? initialReading;
  final History? initialHistory;
  final DateTime Function()? now;

  const HomePage({
    super.key,
    this.client,
    this.autoPoll = true,
    this.initialReading,
    this.initialHistory,
    this.now,
  });

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage> {
  static const List<int> kRanges = [6, 12, 24];

  final TextEditingController _urlCtrl =
      TextEditingController(text: 'http://192.168.4.1');
  late RigClient _client;

  Reading? _reading;
  History? _history;
  String? _error;
  bool _loading = false;
  bool _oldFirmware = false;
  bool _liveOn = true;
  bool _pollInFlight = false;
  bool _exporting = false;
  DateTime? _lastUpdate;
  int _rangeHours = 24;

  Timer? _liveTimer; // الوضع الحي — كل ثانيتين
  Timer? _historyTimer; // السجل — كل 5 دقايق

  final GlobalKey _exportChartKey = GlobalKey();

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? RigApi(_urlCtrl.text);
    _reading = widget.initialReading;
    _history = widget.initialHistory;
    if (_reading != null) _lastUpdate = _now();
    _loading = widget.autoPoll && _reading == null;
    if (widget.autoPoll) {
      _startTimers();
      _refresh();
    }
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _historyTimer?.cancel();
    _urlCtrl.dispose();
    super.dispose();
  }

  // ---------- الشبكة ----------

  void _startTimers() {
    _liveTimer?.cancel();
    _historyTimer?.cancel();
    _liveTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pollLive(),
    );
    _historyTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => _loadHistory(),
    );
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = _reading == null);
    await _pollLive();
    await _loadHistory();
    if (mounted) setState(() => _loading = false);
  }

  /// قراية لحظية — مش بتمنع الشاشة، ولو فيه طلب شغال بنتجاهل الجديد
  Future<void> _pollLive() async {
    if (_pollInFlight) return;
    _pollInFlight = true;
    try {
      final r = _oldFirmware ? await _client.latest() : await _client.live();
      if (!mounted) return;
      setState(() {
        _reading = r;
        _lastUpdate = _now();
        _error = null;
      });
    } on OldFirmwareException {
      if (!mounted) return;
      setState(() => _oldFirmware = true);
      try {
        final r = await _client.latest();
        if (!mounted) return;
        setState(() {
          _reading = r;
          _lastUpdate = _now();
          _error = null;
        });
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() => _error = e.message);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      _pollInFlight = false;
    }
  }

  Future<void> _loadHistory() async {
    try {
      final h = await _client.history(limit: 288);
      if (!mounted) return;
      setState(() {
        _history = h;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أسحب القرايات — جرّب تحديث تاني');
    }
  }

  void _connect() {
    final url = _urlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    setState(() {
      _client = RigApi(url);
      _reading = null;
      _history = null;
      _error = null;
      _oldFirmware = false;
      _loading = true;
    });
    _refresh();
  }

  void _toggleLive() {
    setState(() => _liveOn = !_liveOn);
    if (_liveOn) {
      _startTimers();
      _pollLive();
    } else {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
  }

  // ---------- بيانات العرض ----------

  int get _interval => _history?.intervalSeconds ?? _reading?.intervalSeconds ?? 300;

  List<Sample> get _allSamples => _history?.samples ?? const [];

  List<Sample> get _window => windowSamples(_allSamples, _rangeHours, _interval);

  RigComparison get _comparison =>
      compareSamples(_window, intervalSeconds: _interval);

  bool get _connected => _error == null && (_reading != null || _allSamples.isNotEmpty);

  // ---------- التصدير ----------

  Future<Uint8List?> _captureChart() async {
    final key = _exportChartKey.currentContext;
    if (key == null) return null;
    final obj = key.findRenderObject();
    if (obj is! RenderRepaintBoundary) return null;
    final image = await obj.toImage(pixelRatio: 2.6);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _exportPdf() async {
    if (_exporting) return;
    final samples = _window;
    if (samples.isEmpty) {
      _toast('مفيش قرايات في الفترة دي — التقرير محتاج قرايات');
      return;
    }
    setState(() => _exporting = true);
    try {
      // نرسم نسخة التقرير (خلفية بيضا) وناخد منها صورة عالية الدقة
      await WidgetsBinding.instance.endOfFrame;
      Uint8List? png;
      try {
        png = await _captureChart();
      } catch (_) {
        png = null;
      }
      png ??= await renderChartPng(
        samples: samples,
        intervalSeconds: _interval,
        rangeHours: _rangeHours,
      );

      final now = _now();
      final data = ReportData(
        appName: kPdfAppName,
        exportTime: now,
        deviceUrl: _client.baseUrl,
        firmware: _reading?.firmware ?? _history?.firmware ?? '',
        intervalSeconds: _interval,
        rangeHours: _rangeHours,
        samples: samples,
        comparison: compareSamples(samples, intervalSeconds: _interval),
        chartPng: png,
        clockLabel: _reading?.clock == 'NTP' ? 'وقت من النت' : 'عدّاد تشغيل (مفيش نت)',
      );
      await exportReport(data);
      _toast('تقرير PDF جاهز');
    } catch (e) {
      _toast('مش قادر أعمل ملف PDF: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- الشاشة ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('قياس عزل الطوب'),
        actions: [
          IconButton(
            tooltip: 'تصدير PDF',
            onPressed: _exporting ? null : _exportPdf,
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(
        clipBehavior: Clip.none,
        children: [
          RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
              children: [
                _statusCard(),
                const SizedBox(height: 10),
                _updateRow(),
                const SizedBox(height: 12),
                if (_loading) _loadingCard(),
                if (_error != null) _errorCard(_error!),
                if (!_loading && _error == null && _allSamples.isEmpty)
                  _emptyCard(),
                if (_missingSensors.isNotEmpty) _missingBanner(),
                if (_reading != null) _sensorRow(),
                const SizedBox(height: 12),
                _chartCard(),
                const SizedBox(height: 12),
                _resultCard(),
                const SizedBox(height: 10),
                _footerNote(),
              ],
            ),
          ),
          // نسخة التقرير: بتترسم بره الشاشة وقت التصدير بس، عشان
          // ناخد منها صورة PNG بخلفية بيضا للطباعة
          if (_exporting)
            Positioned(
              left: -3200,
              top: 0,
              child: RepaintBoundary(
                key: _exportChartKey,
                child: Container(
                  width: 1000,
                  height: 760,
                  color: const Color(0xFFFFFFFF),
                  padding: const EdgeInsets.all(14),
                  child: TempChart(
                    samples: _window,
                    intervalSeconds: _interval,
                    rangeHours: _rangeHours,
                    print: true,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<SensorKind> get _missingSensors => [
        for (final k in SensorKind.values)
          if (_reading != null && _reading!.isMissing(k)) k,
      ];

  String _readingTimeLabel(String raw) {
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

  Widget _statusCard() {
    final cs = Theme.of(context).colorScheme;
    final ok = _connected;
    final color = ok ? kGoodColor : kBadColor;
    final fw = _reading?.firmware ?? _history?.firmware ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  ok ? 'متصل بالجهاز' : 'مش متصل',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: color,
                  ),
                ),
                const SizedBox(width: 8),
                if (ok)
                  Expanded(
                    child: Text(
                      'حساسات: ${_reading?.sensors ?? '—'}'
                      '${fw.isEmpty ? '' : ' • فيرموير $fw'}',
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (_liveOn)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'وضع حي',
                      style: TextStyle(fontSize: 10.5, color: cs.primary),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _urlCtrl,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      hintText: 'http://192.168.4.1',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _loading ? null : _connect,
                  child: const Text('اتصال'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: _toggleLive,
                  child: Text(_liveOn ? 'إيقاف' : 'تشغيل'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'وصّل الموبايل على شبكة InsulationRig (بالباسورد اللي حاططه في الفيرموير) الأول.',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
            if (_oldFirmware) ...[
              const SizedBox(height: 8),
              _notice(
                'الجهاز شغال بفيرموير قديم (مفيش قراية لحظية) — بنعرض آخر قراية '
                'محفوظة كل ثانيتين بدالها. حدّث الفيرموير لـ 1.1 لو عايز القراية اللحظية.',
                kWarnColor,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _notice(String text, Color color) => Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 16, color: color),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 11.5, color: color, height: 1.5),
              ),
            ),
          ],
        ),
      );

  Widget _updateRow() {
    final cs = Theme.of(context).colorScheme;
    final at = _lastUpdate;
    return Row(
      children: [
        Expanded(
          child: Text(
            at == null
                ? 'آخر تحديث: —'
                : 'آخر تحديث ${fmtTime(at)} (${relativeAgo(at, _now())})',
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
        ),
        const SizedBox(width: 8),
        SegmentedButton<int>(
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          segments: [
            for (final h in kRanges)
              ButtonSegment<int>(value: h, label: Text('$h س')),
          ],
          selected: {_rangeHours},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _rangeHours = v.first),
        ),
      ],
    );
  }

  Widget _loadingCard() => Card(
        child: const Padding(
          padding: EdgeInsets.all(18),
          child: Row(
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
        ),
      );

  Widget _errorCard(String msg) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: kBadColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBadColor.withValues(alpha: 0.4)),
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
              onPressed: _refresh,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );

  Widget _emptyCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              const Icon(Icons.hourglass_empty, size: 26),
              const SizedBox(height: 8),
              const Text(
                'لسه مفيش قرايات محفوظة على الجهاز.',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 4),
              const Text(
                'سيب الجهاز شغال — بيسجل قراية كل 5 دقايق.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 10),
              FilledButton.tonal(
                onPressed: _refresh,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );

  Widget _missingBanner() => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: kWarnColor.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kWarnColor.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.sensors_off, size: 17, color: kWarnColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'حساس مفصول: ${_missingSensors.map((k) => k.label).join(' و')} — '
                'التانيين بيسجلوا عادي. راجع السلك.',
                style: const TextStyle(fontSize: 11.5, height: 1.5),
              ),
            ),
            TextButton(onPressed: _refresh, child: const Text('تحديث')),
          ],
        ),
      );

  Widget _sensorRow() => Row(
        children: [
          for (final k in SensorKind.values) ...[
            if (k != SensorKind.values.first) const SizedBox(width: 8),
            _sensorCard(k),
          ],
        ],
      );

  Widget _sensorCard(SensorKind kind) {
    final r = _reading;
    final missing = r == null || r.isMissing(kind);
    final value = r?.valueOf(kind);
    final color = colorOf(kind);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 7),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              kind.label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: color, height: 1.3),
            ),
            const SizedBox(height: 6),
            Text(
              missing ? '—' : fmtTemp(value),
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: missing
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
            const SizedBox(height: 2),
            if (missing)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: kBadColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'مفصول',
                  style: TextStyle(fontSize: 10, color: kBadColor),
                ),
              )
            else
              Text(
                _readingTimeLabel(r.time),
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chartCard() {
    final samples = _window;
    final cs = Theme.of(context).colorScheme;
    return Card(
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
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                Text(
                  'آخر $_rangeHours ساعة • ${samples.length} قراية',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (samples.length < 2)
              SizedBox(
                height: 180,
                child: Center(
                  child: Text(
                    'محتاج قرايتين على الأقل في الفترة دي علشان يرسم',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else
              TempChart(
                samples: samples,
                intervalSeconds: _interval,
                rangeHours: _rangeHours,
              ),
          ],
        ),
      ),
    );
  }

  Widget _resultCard() {
    final c = _comparison;
    final cs = Theme.of(context).colorScheme;
    final has = c.hasData;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: has
            ? kGoodColor.withValues(alpha: 0.07)
            : cs.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: has
              ? kGoodColor.withValues(alpha: 0.35)
              : cs.outlineVariant,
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
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _kv('أعلى حرارة — غرفة الفوم', fmtTemp(c.peakFoam)),
          _kv('أعلى حرارة — غرفة الطوب العادي', fmtTemp(c.peakNormal)),
          _kv('أعلى حرارة بره', fmtTemp(c.peakAmbient)),
          _kv('تأخير ذروة الفوم', formatHours(c.foamLagHours)),
          _kv('تأخير ذروة الطوب العادي', formatHours(c.normalLagHours)),
          _kv(
            'الفرق اللحظي بين الغرفتين',
            c.instantDelta == null
                ? '—'
                : '${c.instantDelta!.abs().toStringAsFixed(1)}° '
                    '(${c.instantDelta! <= 0 ? 'الفوم أبرد' : 'الفوم أسخن'})',
          ),
          const SizedBox(height: 10),
          Text(
            c.verdict,
            style: const TextStyle(fontSize: 13, height: 1.7),
          ),
          if (c.details.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              c.details,
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, height: 1.6),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kv(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );

  Widget _footerNote() {
    final r = _reading;
    final clock = r == null
        ? '—'
        : (r.clock == 'NTP' ? 'وقت من النت' : 'عدّاد تشغيل (مفيش نت)');
    return Text(
      'السجل المحفوظ: ${intervalLabel(_interval)} • مصدر الوقت: $clock'
      '${r == null ? '' : ' • تشغيل رقم ${r.boot}'}',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 10.5,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        height: 1.6,
      ),
    );
  }
}
