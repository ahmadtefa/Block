// ============================================================
// api.dart — الاتصال بجهاز القياس
// ------------------------------------------------------------
// التطبيق بيكلم الجهاز على شبكته الخاصة (Access Point):
//   اسم الشبكة: InsulationRig
//   العنوان:    http://192.168.4.1
// المسارات المستخدمة (فيرموير 1.1):
//   GET /api/live              قراية لحظية (الوضع الحي — كل ثانيتين)
//   GET /api/latest            آخر قراية محفوظة (فيرموير قديم أو الوضع العادي)
//   GET /api/history?limit=N   القرايات المحفوظة (كل 5 دقايق)
// الوحدات: كل الحرارات بالدرجة المئوية.
// ============================================================

import 'dart:convert';

import 'package:http/http.dart' as http;

/// خطأ في الاتصال أو في رد الجهاز — الرسالة بالعربي وجاهزة للعرض
class ApiException implements Exception {
  final String message;
  ApiException(this.message);

  @override
  String toString() => message;
}

/// الجهاز بيرد 404 على /api/live — يعني شغال بفيرموير قديم (1.0)
class OldFirmwareException extends ApiException {
  OldFirmwareException()
      : super('الجهاز شغال بفيرموير قديم — مسار القراية اللحظية مش موجود عليه');
}

/// الحساسات التلاتة — الترتيب ثابت في كل التطبيق
enum SensorKind { foam, normal, ambient }

extension SensorKindInfo on SensorKind {
  /// الاسم المختصر (كروت الشاشة والرسم)
  String get label => switch (this) {
        SensorKind.foam => 'غرفة الفوم',
        SensorKind.normal => 'غرفة الطوب العادي',
        SensorKind.ambient => 'الهوا بره',
      };

  /// الاسم الكامل (التقرير)
  String get longLabel => switch (this) {
        SensorKind.foam => 'جو غرفة الطوب الفوم',
        SensorKind.normal => 'جو غرفة الطوب العادي',
        SensorKind.ambient => 'الهوا بره (في الضل)',
      };

  /// المفتاح اللي بيستخدمه الفيرموير في فلاج MISS
  String get key => switch (this) {
        SensorKind.foam => 'foam',
        SensorKind.normal => 'normal',
        SensorKind.ambient => 'ambient',
      };

  double? valueOf(Sample s) => switch (this) {
        SensorKind.foam => s.foam,
        SensorKind.normal => s.normal,
        SensorKind.ambient => s.ambient,
      };
}

/// وقت الجهاز من نوع "2026-12-19 05:13:45" (NTP) — بيرجع null لو الوقت UP+
DateTime? parseDeviceTime(String raw) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})$')
      .firstMatch(raw.trim());
  if (m == null) return null;
  return DateTime(
    int.parse(m[1]!),
    int.parse(m[2]!),
    int.parse(m[3]!),
    int.parse(m[4]!),
    int.parse(m[5]!),
    int.parse(m[6]!),
  );
}

/// وقت الجهاز من نوع "UP+1d02:20:00" (مفيش نت) — بيرجع الثواني من أول التشغيل
int? parseUpSeconds(String raw) {
  final m = RegExp(r'^UP\+(\d+)d(\d{2}):(\d{2}):(\d{2})$').firstMatch(raw.trim());
  if (m == null) return null;
  return int.parse(m[1]!) * 86400 +
      int.parse(m[2]!) * 3600 +
      int.parse(m[3]!) * 60 +
      int.parse(m[4]!);
}

/// قراية واحدة = سطر واحد من ملف CSV على الجهاز
class Sample {
  final String rawTime; // وقت حقيقي (NTP) أو UP+... لو مفيش نت
  final int boot; // رقم التشغيل — بيفرّق بين المراحل لو البورد قطع
  final double? foam; // حرارة جو غرفة الطوب الفوم
  final double? normal; // حرارة جو غرفة الطوب العادي
  final double? ambient; // حرارة الهوا بره (في الضل)
  final String flags; // OK أو MISS:...

  const Sample({
    required this.rawTime,
    required this.boot,
    this.foam,
    this.normal,
    this.ambient,
    this.flags = '',
  });

  factory Sample.fromJson(Map<String, dynamic> j) {
    double? d(dynamic v) => (v is num) ? v.toDouble() : null;
    return Sample(
      rawTime: (j['t'] ?? '') as String,
      boot: (j['b'] as num?)?.toInt() ?? 0,
      foam: d(j['f']),
      normal: d(j['n']),
      ambient: d(j['a']),
      flags: (j['x'] ?? '') as String,
    );
  }

  /// القراية كاملة لما التلات حساسات قروا
  bool get complete => foam != null && normal != null && ambient != null;

  DateTime? get time => parseDeviceTime(rawTime);

  int? get upSeconds => parseUpSeconds(rawTime);

  double? valueOf(SensorKind k) => k.valueOf(this);

  /// نسخة بوقت حقيقي مشتق: البورد لما ميكونش متوصّل نت بيبعت وقت
  /// «UP+…» (عدّاد تشغيل)، فالتطبيق بيحسب الوقت الحقيقي من وقت استقبال
  /// القراية ناقص مدة التشغيل. كده الفلترة «آخر ٦/١٢/٢٤ ساعة» تشتغل.
  Sample withDerivedTime(DateTime realTime) => Sample(
        rawTime: fmtDeviceTime(realTime),
        boot: boot,
        foam: foam,
        normal: normal,
        ambient: ambient,
        flags: flags,
      );
}

/// 2026-12-19 05:13:45 — نفس الشكل اللي البورد بيبعته
String fmtDeviceTime(DateTime t) {
  String two(int n) => n < 10 ? '0$n' : '$n';
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// قراية الجهاز الحالية — نفس الشكل في /api/live و /api/latest
class Reading {
  final String time;
  final String clock; // NTP أو UP
  final String firmware;
  final int boot;
  final int sensors;
  final int intervalSeconds;
  final int readMs; // مدة القراية اللحظية (ملي ثانية)
  final double? foam;
  final double? normal;
  final double? ambient;
  final String flags;
  final Map<String, bool> missing; // حساس مفصول حسب رد /api/live
  final bool live; // جاي من /api/live

  const Reading({
    required this.time,
    this.clock = 'UP',
    this.firmware = '',
    this.boot = 0,
    this.sensors = 0,
    this.intervalSeconds = 300,
    this.readMs = 0,
    this.foam,
    this.normal,
    this.ambient,
    this.flags = '',
    this.missing = const {},
    this.live = false,
  });

  factory Reading.fromJson(Map<String, dynamic> j) {
    double? d(dynamic v) => (v is num) ? v.toDouble() : null;
    final l = (j['latest'] as Map?)?.cast<String, dynamic>() ?? const {};
    final miss = (j['miss'] as Map?)?.cast<String, dynamic>();
    return Reading(
      time: (j['time'] ?? '') as String,
      clock: (j['clock'] ?? 'UP') as String,
      firmware: (j['fw'] ?? '') as String,
      boot: (j['boot'] as num?)?.toInt() ?? 0,
      sensors: (j['sensors'] as num?)?.toInt() ?? 0,
      intervalSeconds: (j['interval_s'] as num?)?.toInt() ?? 300,
      readMs: (j['read_ms'] as num?)?.toInt() ?? 0,
      foam: d(l['f']),
      normal: d(l['n']),
      ambient: d(l['a']),
      flags: (l['x'] ?? '') as String,
      missing: miss == null
          ? const {}
          : {
              for (final e in miss.entries)
                e.key: e.value == true,
            },
      live: j['live'] == true,
    );
  }

  double? valueOf(SensorKind k) => switch (k) {
        SensorKind.foam => foam,
        SensorKind.normal => normal,
        SensorKind.ambient => ambient,
      };

  /// الحساس مفصول: القراية null أو الفيرموير قال miss
  bool isMissing(SensorKind k) =>
      valueOf(k) == null || (missing[k.key] ?? false);
}

/// القرايات المحفوظة على الجهاز
class History {
  final int intervalSeconds;
  final String clock;
  final String firmware;
  final List<Sample> samples;

  const History({
    required this.intervalSeconds,
    required this.clock,
    required this.samples,
    this.firmware = '',
  });

  bool get isEmpty => samples.isEmpty;
}

/// العقد اللي التطبيق بيستخدمه — عشان الاختبارات تقدر تحط جهاز وهمي
abstract class RigClient {
  String get baseUrl;

  /// آخر قراية محفوظة (/api/latest)
  Future<Reading> latest();

  /// قراية لحظية (/api/live) — بترمي [OldFirmwareException] لو الفيرموير قديم
  Future<Reading> live();

  /// القرايات المحفوظة (/api/history)
  Future<History> history({int limit});
}

/// عميل الاتصال الحقيقي بالجهاز
class RigApi implements RigClient {
  @override
  final String baseUrl;

  RigApi(this.baseUrl);

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  Future<http.Response> _get(
    String path, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      return await http.get(_u(path)).timeout(timeout);
    } catch (_) {
      throw ApiException(
          'مش قادر أوصل للجهاز — اتأكد إنك على شبكة InsulationRig');
    }
  }

  Reading _parse(http.Response r) {
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return Reading.fromJson(m);
  }

  @override
  Future<Reading> latest() async {
    final r = await _get('/api/latest');
    if (r.statusCode != 200) {
      throw ApiException('الجهاز رد بكود ${r.statusCode}');
    }
    try {
      return _parse(r);
    } catch (_) {
      throw ApiException('رد الجهاز مش مفهوم — جرّب تحديث تاني');
    }
  }

  @override
  Future<Reading> live() async {
    final r = await _get('/api/live');
    if (r.statusCode == 404) throw OldFirmwareException();
    if (r.statusCode != 200) {
      throw ApiException('الجهاز رد بكود ${r.statusCode}');
    }
    try {
      return _parse(r);
    } catch (_) {
      throw ApiException('رد الجهاز مش مفهوم — جرّب تحديث تاني');
    }
  }

  @override
  Future<History> history({int limit = 288}) async {
    final r = await _get('/api/history?limit=$limit',
        timeout: const Duration(seconds: 20));
    if (r.statusCode != 200) {
      throw ApiException('الجهاز رد بكود ${r.statusCode}');
    }
    try {
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final list = (m['samples'] as List? ?? const [])
          .map((e) => Sample.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
      return History(
        intervalSeconds: (m['interval_s'] as num?)?.toInt() ?? 300,
        clock: (m['clock'] ?? '') as String,
        firmware: (m['fw'] ?? '') as String,
        samples: list,
      );
    } catch (_) {
      throw ApiException('مش قادر أسحب القرايات — جرّب تحديث تاني');
    }
  }
}
