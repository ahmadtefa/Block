// ============================================================
// app_shell.dart — الهيكل: التنقل بين التلات صفحات والحالة المشتركة
// ------------------------------------------------------------
// • الصفحة الأولى: القرايات بس (readings_page.dart)
// • الصفحة التانية: الرسم البياني (chart_page.dart)
// • الصفحة التالتة: الإعدادات (settings_page.dart)
// التنقل من تحت (bottom navigation) بتلات أيقونات.
//
// الاتصال بالجهاز والوضع الحي والسجل بيتداروا هنا، والصفحات بتاخد
// البيانات جاهزة — عشان الصفحة الأولى تفضل قرايات بس.
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'chart.dart';
import 'chart_page.dart';
import 'compare.dart';
import 'experiment.dart';
import 'experiments_page.dart';
import 'pdf_report.dart';
import 'iso13786.dart';
import 'prefs.dart';
import 'readings_page.dart';
import 'settings_page.dart';

class AppShell extends StatefulWidget {
  /// عميل الجهاز — الاختبارات بتحط واحد وهمي
  final RigClient? client;

  /// تشغيل المؤقتات والسحب من الشبكة (الاختبارات بتقفله)
  final bool autoPoll;

  final Reading? initialReading;
  final History? initialHistory;
  final int initialTab;
  final DateTime Function()? now;

  /// مجلد أرشيف التجارب (الاختبارات بتحط مجلد مؤقت)
  final Directory? dataDir;

  const AppShell({
    super.key,
    this.client,
    this.autoPoll = true,
    this.initialReading,
    this.initialHistory,
    this.initialTab = 0,
    this.now,
    this.dataDir,
  });

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> {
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
  String? _historyError; // خطأ سحب القرايات المحفوظة — منفصل عن خطأ الاتصال
  DateTime? _historyOkAt; // آخر مرة السجل رجع تمام
  DateTime? _uptimeEpoch; // لحظة تشغيل البورد بساعة الموبايل (لما مفيش نت)
  DateTime? _lastUpdate;
  int _rangeHours = 24;
  int _pollSeconds = 2;
  int _tab = 0;

  // التجارب
  ExperimentStore? _store;
  List<Experiment> _experiments = [];
  Experiment? _selected;
  bool _experimentMode = false; // التحليل على التجربة بدل آخر فترة
  UiPrefsStore? _prefs;
  WallConfig _walls = const WallConfig();
  bool _storeReady = false;
  String? _storeError;
  bool _comparing = false;
  Experiment? _cmpA;
  Experiment? _cmpB;

  Timer? _liveTimer; // الوضع الحي
  Timer? _historyTimer; // السجل — كل 5 دقايق

  final GlobalKey _exportChartKey = GlobalKey();

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _client = widget.client ?? RigApi(_urlCtrl.text);
    _tab = widget.initialTab;
    _reading = widget.initialReading;
    _history = widget.initialHistory;
    if (_reading != null) _lastUpdate = _now();
    _loading = widget.autoPoll && _reading == null;
    if (widget.autoPoll) {
      _startTimers();
      _refresh();
    }
    _initStore();
  }

  /// أرشيف التجارب: مجلد التطبيق، ولو مش متاح (اختبارات) مجلد مؤقت
  Future<void> _initStore() async {
    Directory dir;
    try {
      dir = widget.dataDir ?? await getApplicationDocumentsDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final store = ExperimentStore(dir);
    final list = await store.load();
    final prefs = UiPrefsStore(dir);
    final saved = await prefs.load();
    if (!mounted) return;
    setState(() {
      _store = store;
      _experiments = list;
      _storeError = store.error;
      _storeReady = true;
      _prefs = prefs;
      _rangeHours = saved.rangeHours;
      _walls = saved.walls;
      _experimentMode = saved.experimentMode;
      _selected = _experimentMode
          ? (store.openOne ?? (list.isEmpty ? null : list.first))
          : store.openOne;
    });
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
      Duration(seconds: _pollSeconds),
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
        // البورد من غير نت بيبعت وقت «UP+…» — بنحسب منه لحظة التشغيل
        // الحقيقية، وبها نبني وقت كل قراية محفوظة.
        final up = parseUpSeconds(r.time);
        if (r.clock == 'UP' && up != null) {
          _uptimeEpoch = _now().subtract(Duration(seconds: up));
        }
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
        _historyError = null;
        _historyOkAt = _now();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      // خطأ السجل بيتعرض في صفحة الرسم ومش بيتمسح بتحديث القراية اللحظية.
      // القرايات القديمة بتفضل معروضة — مش بنفضّي الشاشة بسبب تحديث فشل.
      setState(() => _historyError = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _historyError = 'حصل خطأ مش متوقع وأنا بسحب السجل: $e');
    }
  }

  /// تعديل خصائص الطوب من الإعدادات
  Future<void> _setWalls(WallConfig w) async {
    setState(() => _walls = w);
    await _prefs?.save(UiPrefs(
      rangeHours: _rangeHours,
      experimentMode: _experimentMode,
      walls: _walls,
    ));
  }

  /// «جرّب تاني» من كرت خطأ السجل
  Future<void> _retryHistory() async {
    setState(() => _historyError = null);
    await _loadHistory();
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

  void _setLive(bool on) {
    setState(() => _liveOn = on);
    if (on) {
      _startTimers();
      _pollLive();
    } else {
      _liveTimer?.cancel();
      _liveTimer = null;
    }
  }

  void _setPollSeconds(int seconds) {
    setState(() => _pollSeconds = seconds);
    if (_liveOn) _startTimers();
  }

  // ---------- بيانات العرض ----------

  int get _interval =>
      _history?.intervalSeconds ?? _reading?.intervalSeconds ?? 300;

  List<Sample> get _allSamples {
    final raw = _history?.samples ?? const <Sample>[];
    final epoch = _uptimeEpoch;
    if (epoch == null) return raw;
    return [
      for (final s in raw)
        if (s.time != null)
          s
        else if (s.upSeconds != null)
          s.withDerivedTime(epoch.add(Duration(seconds: s.upSeconds!)))
        else
          s,
    ];
  }

  /// البورد مش بيبعت وقت حقيقي وبنحسب الوقت من ساعة الموبايل
  bool get _derivedClock => _uptimeEpoch != null && (_reading?.clock == 'UP');

  List<Sample> get _window => windowSamples(_allSamples, _rangeHours, _interval);

  /// القرايات اللي التحليل بيتحسب عليها: التجربة (لو وضع التجربة) أو آخر فترة
  List<Sample> get _analysisSamples {
    final e = _selected;
    if (!_experimentMode || e == null) return _window;
    return experimentSamples(_allSamples, e);
  }

  /// القيمة النظرية للحيطين (ISO 13786) بقيم المواد المرجعية
  bool get _wallsUnknown =>
      _walls.foamType.unknown || _walls.normalType.unknown;

  WallPairComparison? get _theory => _wallsUnknown
      ? null
      : compareWalls(foam: _walls.foam, normal: _walls.normal);

  /// اختيار الفترة من صفحة الرسم أو الإعدادات.
  /// null = «التجربة»، ٦/١٢/٢٤ = آخر فترة بالساعات.
  /// الاختيار بيتحفظ على الجهاز.
  Future<void> _setRangeMode(int? hours) async {
    setState(() {
      if (hours == null) {
        final pick = _selected ??
            (_experiments.isEmpty ? null : _experiments.first);
        if (pick != null) {
          _experimentMode = true;
          _selected = pick;
        }
      } else {
        _experimentMode = false;
        _rangeHours = hours;
      }
    });
    await _prefs?.save(UiPrefs(
      rangeHours: _rangeHours,
      experimentMode: _experimentMode,
      walls: _walls,
    ));
  }

  RigComparison _analysisFor(Experiment e) => compareSamples(
        experimentSamples(_allSamples, e),
        intervalSeconds: _interval,
        currentBoot: _reading?.boot,
      );

  RigComparison get _comparison => compareSamples(
        _analysisSamples,
        intervalSeconds: _interval,
        currentBoot: _reading?.boot,
      );

  // ---------- التجارب ----------

  Future<void> _startExperiment() async {
    final store = _store;
    if (store == null) return;
    final now = _now();
    final name = await _askName(Experiment.defaultName(now));
    if (name == null) return;
    await store.start(now, name: name);
    if (!mounted) return;
    setState(() {
      _experiments = store.items;
      _selected = store.openOne;
    });
    _toast('التجربة بدأت — القرايات من دلوقتي بتتحسب عليها');
  }

  Future<void> _stopExperiment() async {
    final store = _store;
    final open = store?.openOne;
    if (store == null || open == null) return;
    await store.close(open.id, _now());
    if (!mounted) return;
    setState(() {
      _experiments = store.items;
      if (_selected?.id == open.id) _selected = open.closed(_now());
    });
    _toast('التجربة اتقفلت — أرقامها اتثبتت');
  }

  Future<String?> _askName(String initial) async {
    final ctrl = TextEditingController(text: initial);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم التجربة'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('ابدأ'),
          ),
        ],
      ),
    );
    return (res == null || res.isEmpty) ? null : res;
  }

  Future<void> _renameExperiment(Experiment e, String name) async {
    final store = _store;
    if (store == null) return;
    await store.rename(e.id, name);
    if (!mounted) return;
    setState(() {
      _experiments = store.items;
      if (_selected?.id == e.id) _selected = e.renamed(name);
    });
  }

  Future<void> _deleteExperiment(Experiment e) async {
    final store = _store;
    if (store == null) return;
    await store.remove(e.id);
    if (!mounted) return;
    setState(() {
      _experiments = store.items;
      if (_selected?.id == e.id) _selected = null;
      if (_cmpA?.id == e.id) _cmpA = null;
      if (_cmpB?.id == e.id) _cmpB = null;
    });
  }

  void _pickCompare(Experiment e) {
    setState(() {
      if (_cmpA?.id == e.id) {
        _cmpA = null;
      } else if (_cmpB?.id == e.id) {
        _cmpB = null;
      } else if (_cmpA == null) {
        _cmpA = e;
      } else if (_cmpB == null) {
        _cmpB = e;
      } else {
        _cmpA = _cmpB;
        _cmpB = e;
      }
    });
  }

  bool get _connected =>
      _error == null && (_reading != null || _allSamples.isNotEmpty);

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
    final samples = _analysisSamples;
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
        comparison: compareSamples(
          samples,
          intervalSeconds: _interval,
          currentBoot: _reading?.boot,
        ),
        chartPng: png,
        clockLabel:
            _reading?.clock == 'NTP' ? 'وقت من النت' : 'عدّاد تشغيل (مفيش نت)',
        experimentName: _experimentMode ? _selected?.name : null,
        experimentRange: _experimentMode ? _selected?.rangeLabel : null,
        theory: _theory,
        wallUnknown: _wallsUnknown,
        foamMaterial: _walls.foamType,
        normalMaterial: _walls.normalType,
        stuckSensors: [for (final k in _comparison.stuckSensors) k.label],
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
    final r = _reading;
    final clock = r == null
        ? '—'
        : (r.clock == 'NTP' ? 'وقت من النت' : 'عدّاد تشغيل (مفيش نت)');

    return Scaffold(
      appBar: AppBar(
        title: const Text('قياس عزل الطوب'),
        actions: [
          if (_tab == 1)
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
          IndexedStack(
            index: _tab,
            children: [
              ReadingsPage(
                reading: r,
                stuckSensors: _comparison.stuckSensors,
                clock: _derivedClock
                    ? 'DERIVED'
                    : (r?.clock ?? _history?.clock ?? ''),
                lastUpdate: _lastUpdate,
                error: _error,
                loading: _loading,
                connected: _connected,
                liveOn: _liveOn,
                onRefresh: _refresh,
                now: _now,
              ),
              ChartPage(
                samples: _analysisSamples,
                experiment: _experimentMode ? _selected : null,
                experimentMode: _experimentMode,
                hasExperiments: _experiments.isNotEmpty,
                onRangeMode: _setRangeMode,
                theory: _theory,
                wallUnknown: _wallsUnknown,
                stuckSensors: _comparison.stuckSensors,
                deviceAnswers: _reading != null,
                historyError: _historyError,
                historyOkAt: _historyOkAt,
                historySkipped: _history?.skipped ?? 0,
                onRetryHistory: _retryHistory,
                intervalSeconds: _interval,
                rangeHours: _rangeHours,
                comparison: _comparison,
              ),
              ExperimentsPage(
                experiments: _experiments,
                selected: _selected,
                storeReady: _storeReady,
                storeError: _storeError,
                onStart: _startExperiment,
                onStop: _stopExperiment,
                onSelect: (e) => setState(() => _selected = e),
                onRename: _renameExperiment,
                onDelete: _deleteExperiment,
                analysisOf: _analysisFor,
                comparing: _comparing,
                compareA: _cmpA,
                compareB: _cmpB,
                onToggleCompare: () => setState(() {
                  _comparing = !_comparing;
                  if (!_comparing) {
                    _cmpA = null;
                    _cmpB = null;
                  }
                }),
                onPickCompare: _pickCompare,
              ),
              SettingsPage(
                urlController: _urlCtrl,
                onConnect: _connect,
                connecting: _loading,
                liveOn: _liveOn,
                onLiveChanged: _setLive,
                pollSeconds: _pollSeconds,
                onPollChanged: _setPollSeconds,
                rangeHours: _rangeHours,
                onRangeChanged: (v) => _setRangeMode(v),
                walls: _walls,
                onWallsChanged: _setWalls,
                intervalSeconds: _interval,
                clockLabel: clock,
                boot: r?.boot ?? 0,
                sensors: r?.sensors ?? 0,
                firmware: r?.firmware ?? _history?.firmware ?? '',
                oldFirmware: _oldFirmware,
                exporting: _exporting,
                onExportPdf: _exportPdf,
              ),
            ],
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.thermostat_outlined),
            selectedIcon: Icon(Icons.thermostat),
            label: 'القرايات',
          ),
          NavigationDestination(
            icon: Icon(Icons.show_chart),
            selectedIcon: Icon(Icons.show_chart),
            label: 'الرسم',
          ),
          NavigationDestination(
            icon: Icon(Icons.science_outlined),
            selectedIcon: Icon(Icons.science),
            label: 'التجارب',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
