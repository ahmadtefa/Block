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

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// نوع الفشل — عشان الرسالة تقول الحقيقة وتفرّق بين الحالات
enum ApiErrorKind {
  network, // الجهاز مش موجود على الشبكة
  timeout, // الجهاز موجود بس الطلب أخد وقت طويل
  status, // الجهاز رد بكود غير 200
  badJson, // الرد وصل بس مش JSON مفهوم
  other,
}

/// خطأ في الاتصال أو في رد الجهاز — الرسالة بالعربي وجاهزة للعرض
class ApiException implements Exception {
  final String message;
  final ApiErrorKind kind;
  final int? statusCode;

  ApiException(this.message, {this.kind = ApiErrorKind.other, this.statusCode});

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

/// وقت القراية زي ما الجهاز بعته — بنقبل نص «2026-12-19 05:13:45» أو
/// «UP+1d02:20:00»، وكمان رقم (ثواني تشغيل أو epoch) لو الفيرموير بعت رقم.
String rawTimeOf(dynamic v) {
  if (v is String) return v.trim();
  if (v is num) {
    final n = v.toInt();
    if (n > 1000000000) {
      // epoch بالثواني
      return fmtDeviceTime(DateTime.fromMillisecondsSinceEpoch(n * 1000));
    }
    final d = n ~/ 86400;
    final h = (n % 86400) ~/ 3600;
    final m = (n % 3600) ~/ 60;
    final sec = n % 60;
    String two(int x) => x < 10 ? '0$x' : '$x';
    return 'UP+${d}d${two(h)}:${two(m)}:${two(sec)}';
  }
  return '';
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
    double? d(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v.trim());
      return null;
    }

    return Sample(
      rawTime: rawTimeOf(j['t']),
      boot: _asInt(j['b']) ?? 0,
      foam: d(j['f']),
      normal: d(j['n']),
      ambient: d(j['a']),
      flags: '${j['x'] ?? ''}',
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

  /// عدد السطور التالفة اللي اتخطّت في الرد
  final int skipped;

  /// العدد اللي الجهاز قال إنه بعته (لو موجود)
  final int? reportedCount;

  const History({
    required this.intervalSeconds,
    required this.clock,
    required this.samples,
    this.firmware = '',
    this.skipped = 0,
    this.reportedCount,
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
    Map<String, String>? headers,
  }) async {
    final sw = Stopwatch()..start();
    try {
      return await http.get(_u(path), headers: headers).timeout(timeout);
    } on TimeoutException {
      throw ApiException(
        'الجهاز موجود على الشبكة بس ما ردّش على $path خلال '
        '${timeout.inSeconds} ثانية — الطلب أخد وقت طويل',
        kind: ApiErrorKind.timeout,
      );
    } catch (_) {
      throw ApiException(
        'مش قادر أوصل للجهاز على $path (فشل الاتصال بعد '
        '${sw.elapsedMilliseconds} مللي ثانية) — اتأكد إنك على شبكة InsulationRig',
        kind: ApiErrorKind.network,
      );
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
    final path = '/api/history?limit=$limit';
    final sw = Stopwatch()..start();
    // البورد بيسيب السوكيتس مفتوحة لو سبناها، فبنقفل بعد كل طلب
    const hdr = {'Connection': 'close'};

    try {
      return parseHistoryBody(await _streamedBody(path, headers: hdr));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.status || e.kind == ApiErrorKind.badJson) {
        rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
      try {
        return parseHistoryBody(await _streamedBody(path, headers: hdr));
      } on ApiException catch (e2) {
        throw ApiException(
          '${e2.message} — والمحاولة التانية فشلت كمان بعد '
          '${sw.elapsed.inSeconds} ثانية',
          kind: e2.kind,
          statusCode: e2.statusCode,
        );
      }
    }
  }

  /// بنقرا الرد كـstream بدل ما نستنى نهايته:
  /// الفيرموير بيبعت السجل مقسّم (chunked)، ولو ما قفلش الرد صح — زي ما
  /// بيحصل على البورد اللي شغال — http.get العادي بيستنى لنهاية الرد
  /// لحد المهلة ويرمي استثناء، وكل اللي وصل بيضيع.
  /// هنا بنلم اللي وصل، ولو البيانات سكتت (idle) أو الاتصال اتقطع بنحلل
  /// اللي معانا.
  Future<String> _streamedBody(
    String path, {
    Map<String, String>? headers,
    Duration idle = const Duration(seconds: 6),
    Duration total = const Duration(seconds: 45),
  }) async {
    final client = http.Client();
    final sw = Stopwatch()..start();
    final buf = BytesBuilder(copy: false);
    var bytes = 0;
    try {
      final req = http.Request('GET', _u(path));
      if (headers != null) req.headers.addAll(headers);
      http.StreamedResponse resp;
      try {
        resp = await client.send(req).timeout(const Duration(seconds: 12));
      } on TimeoutException {
        throw ApiException(
          'الجهاز ما بدأش يبعت السجل خلال ١٢ ثانية — الطلب أخد وقت طويل',
          kind: ApiErrorKind.timeout,
        );
      } catch (_) {
        throw ApiException(
          'مش قادر أوصل للجهاز على $path (فشل الاتصال بعد '
          '${sw.elapsedMilliseconds} مللي ثانية) — اتأكد إنك على شبكة InsulationRig',
          kind: ApiErrorKind.network,
        );
      }
      if (resp.statusCode != 200) {
        throw ApiException(
          'الجهاز رد على طلب السجل بكود ${resp.statusCode}',
          kind: ApiErrorKind.status,
          statusCode: resp.statusCode,
        );
      }
      try {
        await for (final chunk in resp.stream.timeout(idle)) {
          buf.add(chunk);
          bytes += chunk.length;
          if (sw.elapsed > total) break;
        }
      } catch (_) {
        // الرد اتقطع أو سكت: بنكمّل باللي وصل
      }
    } finally {
      client.close();
    }
    if (bytes == 0) {
      throw ApiException(
        'الجهاز فتح الاتصال بس ما بعتش أي بيانات من السجل (بعد '
        '${sw.elapsed.inSeconds} ثانية)',
        kind: ApiErrorKind.timeout,
      );
    }
    return utf8.decode(buf.takeBytes(), allowMalformed: true);
  }
}

/// ترميم رد اتقطع في النص: بناخد آخر سطر كامل ونقفل الأقواس
String repairTruncatedJson(String body) {
  final t = body.trimRight();
  if (t.isEmpty) return t;
  if (t.endsWith(']}')) return t;
  final cut = t.lastIndexOf('}');
  if (cut < 0) return t;
  return '${t.substring(0, cut + 1)}]}';
}

/// تحليل رد /api/history — متسامح: السطر التالف بيتخطى والباقي بيرسم
History parseHistoryBody(String body) {
  dynamic decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    // الرد ممكن يكون اتقطع في النص (البورد ما قفلش الاستجابة) — بنرمّمه
    try {
      decoded = jsonDecode(repairTruncatedJson(body));
    } catch (_) {
      throw ApiException(
        'رد السجل وصل بس مش JSON مفهوم (${body.length} حرف)',
        kind: ApiErrorKind.badJson,
      );
    }
  }
  if (decoded is! Map) {
    throw ApiException(
      'رد السجل مش بالشكل المتوقع (${decoded.runtimeType})',
      kind: ApiErrorKind.badJson,
    );
  }
  final m = decoded.cast<String, dynamic>();
  final raw = m['samples'];
  final samples = <Sample>[];
  var skipped = 0;
  if (raw is List) {
    for (final e in raw) {
      try {
        if (e is Map) {
          samples.add(Sample.fromJson(e.cast<String, dynamic>()));
        } else {
          skipped++;
        }
      } catch (_) {
        skipped++;
      }
    }
  } else if (raw != null) {
    skipped = 1;
  }
  return History(
    intervalSeconds: _asInt(m['interval_s']) ?? 300,
    clock: '${m['clock'] ?? ''}',
    firmware: '${m['fw'] ?? ''}',
    samples: samples,
    skipped: skipped,
    reportedCount: _asInt(m['count']),
  );
}

int? _asInt(dynamic v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim());
  return null;
}
