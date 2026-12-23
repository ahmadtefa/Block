// ============================================================
// fmt.dart — تنسيق الأرقام والتواريخ بالعربي
// ------------------------------------------------------------
// كل النصوص اللي بتظهر للمستخدم عربي — مفيش كلمة إنجليزي في الشاشة.
// التواريخ والأرقام بأرقام لاتينية (زي ما الجهاز بيكتبها) لأنها أوضح
// في القرايات الهندسية، والكلام حوالين الرقم عربي.
// ============================================================

import 'api.dart';

String two(int n) => n < 10 ? '0$n' : '$n';

/// 2026/12/19
String fmtDate(DateTime t) => '${t.year}/${two(t.month)}/${two(t.day)}';

/// 2026/12/19 — 05:13:45
String fmtDateTime(DateTime t) =>
    '${fmtDate(t)} — ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';

/// 05:13:45
String fmtTime(DateTime t) =>
    '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';

/// 22.5°
String fmtTemp(double? v, {int digits = 1}) =>
    v == null ? '—' : '${v.toStringAsFixed(digits)}°';

/// 22.5 درجة
String fmtTempWords(double? v) =>
    v == null ? '—' : '${v.toStringAsFixed(1)} درجة';

String _arCount(int n, String one, String two_, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two_;
  if (n >= 3 && n <= 10) return '$n $few';
  return '$n $many';
}

/// كل 5 دقايق
String intervalLabel(int seconds) {
  if (seconds <= 0) return '—';
  if (seconds < 60) return 'كل ${_arCount(seconds, 'ثانية', 'ثانيتين', 'ثواني', 'ثانية')}';
  final m = (seconds / 60).round();
  return 'كل ${_arCount(m, 'دقيقة', 'دقيقتين', 'دقايق', 'دقيقة')}';
}

/// قبل 12 ثانية / قبل 3 دقايق / قبل ساعتين
String relativeAgo(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inSeconds < 5) return 'دلوقتي';
  if (d.inSeconds < 60) {
    return 'قبل ${_arCount(d.inSeconds, 'ثانية', 'ثانيتين', 'ثواني', 'ثانية')}';
  }
  if (d.inMinutes < 60) {
    return 'قبل ${_arCount(d.inMinutes, 'دقيقة', 'دقيقتين', 'دقايق', 'دقيقة')}';
  }
  if (d.inHours < 24) {
    return 'قبل ${_arCount(d.inHours, 'ساعة', 'ساعتين', 'ساعات', 'ساعة')}';
  }
  return 'قبل ${_arCount(d.inDays, 'يوم', 'يومين', 'أيام', 'يوم')}';
}

/// وقت القراية زي ما يتحط في الجداول
String sampleTimeLabel(Sample s) {
  final t = s.time;
  if (t != null) {
    return '${two(t.month)}/${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }
  final up = s.upSeconds;
  if (up != null) {
    final days = up ~/ 86400;
    final h = (up % 86400) ~/ 3600;
    final m = (up % 3600) ~/ 60;
    final sec = up % 60;
    final clock = '${two(h)}:${two(m)}:${two(sec)}';
    if (days == 0) return 'تشغيل +$clock';
    return 'تشغيل +$daysي $clock';
  }
  return s.rawTime.isEmpty ? '—' : s.rawTime;
}

/// الساعة من غير ثواني (محور الرسم)
String hourMinuteLabel(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
