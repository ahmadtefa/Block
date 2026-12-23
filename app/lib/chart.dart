// ============================================================
// chart.dart — رسم بياني للتلاتة على نفس المحور
// ------------------------------------------------------------
// الرسم مرسوم بـ CustomPainter (مفيش مكتبة رسم خارجية).
// • محور الحرارة على اليمين (زي ما العربي بيقرأ).
// • محور الساعات تحت بـ 4 أرقام: من أول الفترة لغاية "دلوقتي".
// • لون ثابت لكل حساس في الفاتح والغامق.
// • علامة على ذروة كل غرفة.
// • الخط بيتقطع عند القراية الناقصة (حساس مفصول) ويرجع يكمل بعدها.
// ============================================================

import 'dart:typed_data';
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

/// ألوان الحساسات — ثابتة
Color colorOf(SensorKind k) => switch (k) {
      SensorKind.foam => kFoamColor,
      SensorKind.normal => kNormalColor,
      SensorKind.ambient => kAmbientColor,
    };

/// لوحة الرسم: نسخة الشاشة (بتتبع الثيم) ونسخة التقرير (بيضا للطباعة)
class ChartPalette {
  final Color background;
  final Color grid;
  final Color axisText;
  final bool bright; // نسخة التقرير: ألوان أوضح على الورق

  const ChartPalette({
    required this.background,
    required this.grid,
    required this.axisText,
    this.bright = false,
  });

  static const paper = ChartPalette(
    background: Color(0xFFFFFFFF),
    grid: Color(0xFFDDE4EA),
    axisText: Color(0xFF4A5A66),
    bright: true,
  );

  static ChartPalette of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ChartPalette(
      background: Colors.transparent,
      grid: dark ? const Color(0xFF2C3740) : const Color(0xFFE3EAF1),
      axisText: dark ? const Color(0xFF9FB0BC) : const Color(0xFF78909C),
    );
  }
}

class TempChart extends StatelessWidget {
  final List<Sample> samples;
  final int intervalSeconds; // مدة القراية بالثواني (5 دقايق = 300)
  final int rangeHours; // الفترة المختارة: 6 / 12 / 24
  final bool print; // نسخة التقرير: خلفية بيضا وألوان أوضح
  final bool showLegend;

  const TempChart({
    super.key,
    required this.samples,
    this.intervalSeconds = 300,
    this.rangeHours = 24,
    this.print = false,
    this.showLegend = true,
  });

  @override
  Widget build(BuildContext context) {
    if (samples.length < 2) {
      return SizedBox(
        height: 200,
        child: Center(
          child: Text(
            'محتاج قرايتين على الأقل علشان يرسم',
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final palette = print ? ChartPalette.paper : ChartPalette.of(context);
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1.45,
          child: CustomPaint(
            painter: TempChartPainter(
              samples: samples,
              intervalSeconds: intervalSeconds,
              rangeHours: rangeHours,
              palette: palette,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        if (showLegend) ...[
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final k in SensorKind.values)
                _LegendDot(color: colorOf(k), label: k.label),
            ],
          ),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12.5)),
      ],
    );
  }
}

/// الرسام — برا الكلاس عشان التقرير يقدر يستخدمه لو التقاط الويدجت فشل
class TempChartPainter extends CustomPainter {
  final List<Sample> samples;
  final int intervalSeconds;
  final int rangeHours;
  final ChartPalette palette;

  TempChartPainter({
    required this.samples,
    required this.intervalSeconds,
    required this.rangeHours,
    required this.palette,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;

    // محور الحرارة على اليمين: مساحة للأرقام على اليمين
    // (في نسخة التقرير بنحجز سطر فوق لمفتاح الألوان)
    const left = 8.0, right = 44.0, bottom = 30.0;
    final top = palette.bright ? 30.0 : 14.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;

    if (palette.background != Colors.transparent) {
      canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);
    }

    // حدود الحرارة من البيانات (مع هامش درجة)
    double? minV, maxV;
    for (final s in samples) {
      for (final k in SensorKind.values) {
        final v = s.valueOf(k);
        if (v == null) continue;
        minV = (minV == null || v < minV) ? v : minV;
        maxV = (maxV == null || v > maxV) ? v : maxV;
      }
    }
    if (minV == null || maxV == null) return;
    minV = (minV - 1).floorToDouble();
    maxV = (maxV + 1).ceilToDouble();
    if (maxV - minV < 4) maxV = minV + 4;

    final lo = minV;
    final hi = maxV;
    double xAt(int i) => left + i * w / (samples.length - 1);
    double yAt(double v) => top + h - (v - lo) * h / (hi - lo);

    final grid = Paint()
      ..color = palette.grid
      ..strokeWidth = 1;

    // خطوط أفقية + أرقام الحرارة (على اليمين)
    const gridLines = 4;
    for (var i = 0; i <= gridLines; i++) {
      final v = minV + (maxV - minV) * i / gridLines;
      final y = yAt(v);
      canvas.drawLine(Offset(left, y), Offset(left + w, y), grid);
      _label(
        canvas,
        '${v.toStringAsFixed(0)}°',
        Offset(left + w + 6, y - 7),
        10.5,
        palette.axisText,
      );
    }

    // محور الساعات: 4 أرقام من أول الفترة لغاية دلوقتي
    final parts = [rangeHours, (rangeHours * 2 / 3).round(), (rangeHours / 3).round(), 0];
    for (var i = 0; i < parts.length; i++) {
      final frac = i / (parts.length - 1);
      final x = left + w * frac;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), grid);
      final text = parts[i] == 0 ? 'دلوقتي' : 'قبل ${parts[i]} س';
      _labelCentered(canvas, text, x, top + h + 9, 10, palette.axisText, left, left + w);
    }

    if (palette.bright) _legend(canvas, left + w, top);

    // رسم كل خط (الجو الأول، وبعده الغرفتين)
    _line(canvas, SensorKind.ambient, xAt, yAt, width: 1.8);
    _line(canvas, SensorKind.normal, xAt, yAt, width: 2.3);
    _line(canvas, SensorKind.foam, xAt, yAt, width: 2.3);

    // نقطة على ذروة كل غرفة + رقمها
    _peakDot(canvas, SensorKind.foam, xAt, yAt);
    _peakDot(canvas, SensorKind.normal, xAt, yAt);
  }

  /// مفتاح الألوان جوه الصورة — من اليمين للشمال
  void _legend(Canvas canvas, double rightEdge, double y) {
    var x = rightEdge;
    for (final k in SensorKind.values) {
      final tp = TextPainter(
        text: TextSpan(
          text: k.label,
          style: TextStyle(fontFamily: kArabicFont, fontSize: 11, color: palette.axisText),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width, y - 11));
      x -= tp.width + 5;
      canvas.drawCircle(Offset(x - 3.5, y - 6), 3.5, Paint()..color = colorOf(k));
      x -= 18;
    }
  }

  void _line(
    Canvas canvas,
    SensorKind kind,
    double Function(int) xAt,
    double Function(double) yAt, {
    double width = 2,
  }) {
    final paint = Paint()
      ..color = colorOf(kind)
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Path? path;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i].valueOf(kind);
      if (v == null) {
        // حساس مفصول: نقفل الخط ونبدأ واحد جديد بعد ما يرجع
        if (path != null) {
          canvas.drawPath(path, paint);
          path = null;
        }
        continue;
      }
      final p = Offset(xAt(i), yAt(v));
      if (path == null) {
        path = Path()..moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  void _peakDot(
    Canvas canvas,
    SensorKind kind,
    double Function(int) xAt,
    double Function(double) yAt,
  ) {
    double? best;
    int? idx;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i].valueOf(kind);
      if (v == null) continue;
      if (best == null || v > best) {
        best = v;
        idx = i;
      }
    }
    if (best == null || idx == null) return;
    final c = Offset(xAt(idx), yAt(best));
    canvas.drawCircle(c, 5, Paint()..color = palette.background == Colors.transparent
        ? const Color(0xFFFFFFFF)
        : palette.background);
    canvas.drawCircle(c, 3.4, Paint()..color = colorOf(kind));
    canvas.drawCircle(
      c,
      3.4,
      Paint()
        ..color = colorOf(kind)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    _label(
      canvas,
      '${best.toStringAsFixed(1)}°',
      Offset(c.dx + 7, c.dy - 13),
      9.5,
      colorOf(kind),
    );
  }

  void _label(Canvas canvas, String text, Offset at, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: kArabicFont, fontSize: size, color: color)),
      textDirection: TextDirection.rtl,
    )..layout();
    tp.paint(canvas, at);
  }

  void _labelCentered(
    Canvas canvas,
    String text,
    double cx,
    double y,
    double size,
    Color color,
    double minX,
    double maxX,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: kArabicFont, fontSize: size, color: color)),
      textDirection: TextDirection.rtl,
    )..layout();
    var x = cx - tp.width / 2;
    if (x < minX) x = minX;
    if (x + tp.width > maxX) x = maxX - tp.width;
    tp.paint(canvas, Offset(x, y));
  }

  @override
  bool shouldRepaint(covariant TempChartPainter old) =>
      old.samples != samples ||
      old.intervalSeconds != intervalSeconds ||
      old.rangeHours != rangeHours ||
      old.palette.background != palette.background;
}

/// رسم الرسم البياني لصورة PNG من غير ويدجت — خطة بديلة لو التقاط
/// الـ RepaintBoundary فشل لأي سبب وقت التصدير.
Future<Uint8List> renderChartPng({
  required List<Sample> samples,
  required int intervalSeconds,
  required int rangeHours,
  double width = 1000,
  double height = 640,
  double pixelRatio = 2.5,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(pixelRatio);
  TempChartPainter(
    samples: samples,
    intervalSeconds: intervalSeconds,
    rangeHours: rangeHours,
    palette: ChartPalette.paper,
  ).paint(canvas, Size(width, height));
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (width * pixelRatio).round(),
    (height * pixelRatio).round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  if (data == null) throw StateError('مش قادر أحول الرسم لصورة');
  return data.buffer.asUint8List();
}
