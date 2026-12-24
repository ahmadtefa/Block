// ============================================================
// experiment.dart — التجارب المسماة وأرشيفها
// ------------------------------------------------------------
// التجربة = اسم + وقت بداية + وقت نهاية (لو اتقفلت).
// التحليل (معدل التغير / نسبة العزل / بطء الاستجابة / درجات-ساعة)
// بيتحسب على قرايات التجربة بس، مش على آخر ٦/٢٤ ساعة.
// الأرشيف بيتحفظ على الجهاز في ملف JSON واحد.
// ============================================================

import 'dart:convert';
import 'dart:io';

import 'api.dart';
import 'fmt.dart';

class Experiment {
  final String id;
  final String name;
  final DateTime startedAt;
  final DateTime? endedAt;

  const Experiment({
    required this.id,
    required this.name,
    required this.startedAt,
    this.endedAt,
  });

  bool get isOpen => endedAt == null;

  Duration? get duration => endedAt?.difference(startedAt);

  Experiment closed(DateTime at) => Experiment(
        id: id,
        name: name,
        startedAt: startedAt,
        endedAt: at,
      );

  Experiment renamed(String newName) => Experiment(
        id: id,
        name: newName,
        startedAt: startedAt,
        endedAt: endedAt,
      );

  /// هل الوقت ده جوه التجربة؟
  bool contains(DateTime t) {
    if (t.isBefore(startedAt)) return false;
    final end = endedAt;
    if (end != null && t.isAfter(end)) return false;
    return true;
  }

  /// «من ٢٤/١٢ ٠٢:٤٩ لـ ٢٤/١٢ ٠٦:٠٠» — أو «مفتوحة»
  String get rangeLabel {
    final from = '${two(startedAt.day)}/${two(startedAt.month)} '
        '${two(startedAt.hour)}:${two(startedAt.minute)}';
    final end = endedAt;
    if (end == null) return 'من $from — مفتوحة';
    final to = '${two(end.day)}/${two(end.month)} '
        '${two(end.hour)}:${two(end.minute)}';
    return 'من $from لـ $to';
  }

  /// مدة التجربة بشكل مقروء
  String get durationLabel {
    final d = duration;
    if (d == null) return 'مفتوحة';
    final hours = d.inHours;
    final minutes = d.inMinutes % 60;
    if (hours == 0) return '$minutes دقيقة';
    return '$hours ساعة و$minutes دقيقة';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'start': startedAt.toIso8601String(),
        'end': endedAt?.toIso8601String(),
      };

  factory Experiment.fromJson(Map<String, dynamic> j) => Experiment(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        startedAt: DateTime.parse('${j['start']}'),
        endedAt: j['end'] == null ? null : DateTime.parse('${j['end']}'),
      );

  /// الاسم الافتراضي: «تجربة 24/12 02:49»
  static String defaultName(DateTime at) =>
      'تجربة ${two(at.day)}/${two(at.month)} '
      '${two(at.hour)}:${two(at.minute)}';
}

/// أرشيف التجارب — ملف JSON واحد على الجهاز
class ExperimentStore {
  final Directory dir;
  final String fileName;
  List<Experiment> items = [];
  String? error;

  ExperimentStore(this.dir, {this.fileName = 'experiments.json'});

  File get file => File('${dir.path}/$fileName');

  Future<List<Experiment>> load() async {
    try {
      if (!await file.exists()) {
        items = [];
        return items;
      }
      final raw = await file.readAsString();
      final list = jsonDecode(raw) as List;
      items = [
        for (final e in list)
          Experiment.fromJson((e as Map).cast<String, dynamic>()),
      ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
      error = null;
    } catch (e) {
      // ملف تالف أو مش قابل للقراية: منمسحوش، بنبدأ فاضي ونقول للمستخدم
      items = [];
      error = 'مش قادر أقرا أرشيف التجارب: $e';
    }
    return items;
  }

  Future<void> save() async {
    await dir.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode([for (final e in items) e.toJson()]),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  /// التجربة المفتوحة الحالية (واحدة كحد أقصى)
  Experiment? get openOne {
    for (final e in items) {
      if (e.isOpen) return e;
    }
    return null;
  }

  Future<Experiment> start(DateTime at, {String? name}) async {
    final e = Experiment(
      id: '${at.millisecondsSinceEpoch}',
      name: (name == null || name.trim().isEmpty)
          ? Experiment.defaultName(at)
          : name.trim(),
      startedAt: at,
    );
    items = [e, ...items.where((x) => !x.isOpen)];
    await save();
    return e;
  }

  Future<void> close(String id, DateTime at) async {
    items = [
      for (final e in items) e.id == id ? e.closed(at) : e,
    ];
    await save();
  }

  Future<void> rename(String id, String name) async {
    items = [for (final e in items) e.id == id ? e.renamed(name) : e];
    await save();
  }

  Future<void> remove(String id) async {
    items = items.where((e) => e.id != id).toList();
    await save();
  }
}

/// قرايات التجربة بس (بالوقت). القرايات اللي ملهاش وقت بتتستبعد.
List<Sample> experimentSamples(List<Sample> all, Experiment e) => [
      for (final s in all)
        if (s.time != null && e.contains(s.time!)) s,
    ];
