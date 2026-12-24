// ============================================================
// pdf_report.dart — تصدير تقرير PDF من داخل التطبيق
// ------------------------------------------------------------
// التقرير بيتبني HTML (عشان العربي يتشكل صح في محرك الويب) وبعدين
// بيتحول PDF بـ Printing.convertHtml. الرسم بيتحط كصورة PNG عالية الدقة.
//
// الصفحات مقصوصة بنفسنا: كل صفحة div بمقاس A4 بالظبط وفيه رقم الصفحة
// ووقت التصدير في الفوتر — عشان الفوتر يظهر في كل صفحة مضمون.
// جدول القرايات بيتقسم على صفحات (kRowsPerPage سطر في الصفحة) وراس الأعمدة
// بيتكرر في أول كل صفحة — كل القرايات بتتطبع من غير اختصار.
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'materials.dart';
import 'compare.dart';
import 'fmt.dart';
import 'iso13786.dart';

/// كل اللي التقرير محتاجه — بيتجمع من الشاشة وقت الضغط على التصدير
class ReportData {
  final String appName;
  final DateTime exportTime;
  final String deviceUrl;
  final String firmware;
  final int intervalSeconds;
  final int rangeHours;
  final List<Sample> samples; // الفترة المختارة
  final RigComparison comparison;
  final Uint8List? chartPng;
  final String clockLabel;

  /// اسم التجربة (لو التحليل على تجربة)
  final String? experimentName;
  final String? experimentRange;

  /// حساسات واقفة وقت التصدير
  final List<String> stuckSensors;

  /// القيمة النظرية (ISO 13786)
  final WallPairComparison? theory;

  /// خصائص الطوب فيها نوع قيمه غير معروفة
  final bool wallUnknown;

  /// نوع مادة غرفة الفوم (لعرض مصدر كل رقم في التقرير)
  final WallMaterial? foamMaterial;

  /// نوع مادة غرفة الطوب العادي
  final WallMaterial? normalMaterial;

  const ReportData({
    required this.appName,
    required this.exportTime,
    required this.deviceUrl,
    required this.firmware,
    required this.intervalSeconds,
    required this.rangeHours,
    required this.samples,
    required this.comparison,
    this.chartPng,
    this.clockLabel = '',
    this.experimentName,
    this.experimentRange,
    this.stuckSensors = const [],
    this.theory,
    this.wallUnknown = false,
    this.foamMaterial,
    this.normalMaterial,
  });
}

const String kPdfAppName = 'قياس عزل الطوب';

/// عدد سطور جدول القرايات في الصفحة الواحدة (خط صغير منظم)
const int kRowsPerPage = 32;

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

const String _css = '''
@page { size: 210mm 297mm; margin: 0; }
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; }
body {
  font-family: "Noto Naskh Arabic", "Droid Arabic Naskh", "Tahoma", sans-serif;
  direction: rtl; text-align: right; color: #14202a; font-size: 10.5pt;
  -webkit-print-color-adjust: exact; print-color-adjust: exact;
}
.page {
  position: relative; width: 210mm; height: 296mm;
  padding: 12mm 12mm 20mm 12mm; page-break-after: always; overflow: hidden;
}
.page.last { page-break-after: auto; }
.footer {
  position: absolute; left: 12mm; right: 12mm; bottom: 7mm;
  border-top: 0.35mm solid #cfd8de; padding-top: 2mm;
  font-size: 8pt; color: #5c6b76; display: flex; justify-content: space-between;
}
h1 { font-size: 21pt; margin: 0 0 1mm 0; color: #0d3c6e; }
h2 { font-size: 13pt; margin: 5mm 0 2mm 0; color: #0d3c6e;
     border-bottom: 0.35mm solid #d7e0e7; padding-bottom: 1.5mm; }
.sub { color: #5c6b76; font-size: 10pt; margin-bottom: 4mm; }
table { width: 100%; border-collapse: collapse; }
table.meta td, table.meta th { padding: 1.6mm 2mm; font-size: 9.8pt;
  border-bottom: 0.25mm solid #e3e9ee; }
table.meta th { text-align: right; color: #44555f; font-weight: normal; width: 38%; }
table.meta td { font-weight: bold; }
table.grid th { background: #eef3f7; color: #24404f; font-size: 9.5pt;
  padding: 1.8mm 1.5mm; border: 0.25mm solid #d7e0e7; text-align: center; }
table.grid td { font-size: 9.5pt; padding: 1.5mm 1.5mm; text-align: center;
  border: 0.25mm solid #e3e9ee; }
table.compact td, table.compact th { font-size: 8.2pt; padding: 0.9mm 1mm; }
table.grid tr:nth-child(even) td { background: #f8fafb; }
td.name { text-align: right; }
.verdict { margin-top: 5mm; padding: 3.5mm 4mm; background: #eef8f0;
  border: 0.35mm solid #a9d3b3; border-radius: 2mm; font-size: 11.5pt;
  line-height: 1.65; }
.kpi { display: flex; gap: 3mm; margin-top: 3mm; }
.kpi div { flex: 1; border: 0.3mm solid #d7e0e7; border-radius: 2mm;
  padding: 2.5mm; text-align: center; }
.kpi .v { font-size: 14pt; font-weight: bold; color: #0d3c6e; display: block; }
.kpi .l { font-size: 8.5pt; color: #5c6b76; }
.chart { display: block; margin: 0 auto; width: 100%; height: 88mm; object-fit: contain;
  border: 0.3mm solid #d7e0e7; border-radius: 2mm; }
.note { font-size: 8.5pt; color: #5c6b76; margin-top: 2.5mm; }
.fill { display: flex; align-items: flex-end; margin-bottom: 6mm; font-size: 10.5pt; }
.fill .lbl { white-space: nowrap; color: #24404f; font-weight: bold; }
.fill .dots { flex: 1; border-bottom: 0.3mm dotted #8a9aa5; height: 7mm; margin-right: 2mm; }
.sig { margin-top: 12mm; display: flex; justify-content: space-between; font-size: 10pt; }
.sig div { width: 45%; border-bottom: 0.3mm solid #8a9aa5; padding-top: 14mm; text-align: center; color: #44555f; }
''';

String _footer(int page, int total, DateTime exportTime) => '''
<div class="footer">
  <span>قياس عزل الطوب — تقرير قياس عزل</span>
  <span>صفحة $page من $total — تصدير: ${fmtDateTime(exportTime)}</span>
</div>''';

String _coverPage(ReportData d) {
  final first = d.samples.isEmpty ? null : sampleTimeLabel(d.samples.first);
  final last = d.samples.isEmpty ? null : sampleTimeLabel(d.samples.last);
  final fw = d.firmware.isEmpty ? '—' : d.firmware;
  final clock = d.clockLabel.isEmpty ? '—' : d.clockLabel;
  return '''
<h1>${_esc(d.appName)}</h1>
<div class="sub">تقرير قياس عزل — مقارنة غرفة الطوب الفوم بغرفة الطوب العادي</div>

<table class="meta">
  <tr><th>تاريخ ووقت التصدير</th><td>${fmtDateTime(d.exportTime)}</td></tr>
  <tr><th>عنوان الجهاز</th><td>${_esc(d.deviceUrl)}</td></tr>
  <tr><th>إصدار الفيرموير</th><td>${_esc(fw)}</td></tr>
  <tr><th>الحساسات</th><td>${SensorKind.values.map((k) => k.longLabel).join(' — ')}</td></tr>
  <tr><th>مدة القراية (التسجيل)</th><td>${intervalLabel(d.intervalSeconds)}</td></tr>
  <tr><th>الفترة المشمولة</th><td>${d.experimentName == null ? 'آخر ${d.rangeHours} ساعة' : 'تجربة: ${_esc(d.experimentName!)}'} — ${d.samples.length} قراية</td></tr>
  <tr><th>${d.experimentName == null ? 'الفترة من — إلى' : 'وقت التجربة'}</th><td>${_esc(d.experimentRange ?? '${first ?? '—'} — ${last ?? '—'}')}</td></tr>
  <tr><th>مصدر وقت الجهاز</th><td>${_esc(clock)}</td></tr>
</table>
''';
}

String _summaryPage(ReportData d) {
  final c = d.comparison;

  String statsRow(SensorKind k) {
    final s = c.statOf(k);
    return '<tr><td class="name">${k.longLabel}</td>'
        '<td>${fmtTemp(s.min)}</td>'
        '<td>${fmtTemp(s.max)}</td>'
        '<td>${fmtTemp(s.avg)}</td>'
        '<td>${s.count}</td></tr>';
  }

  String roomRow(SensorKind k, double? lag) {
    final peak = c.statOf(k).max;
    return '<tr><td class="name">${k.label}</td>'
        '<td>${fmtTemp(peak)}</td>'
        '<td>${_esc(c.peakTimeOf(k) ?? '—')}</td>'
        '<td>${lag == null ? '—' : formatHours(lag)}</td></tr>';
  }

  return '''
<h2>ملخص الفترة</h2>
<table class="grid">
  <tr><th>الحساس</th><th>أقل حرارة</th><th>أعلى حرارة</th><th>المتوسط</th><th>عدد القرايات</th></tr>
  ${SensorKind.values.map(statsRow).join('\n  ')}
</table>

<h2>أعلى حرارة لكل غرفة وتأخير الذروة</h2>
<table class="grid">
  <tr><th>الغرفة</th><th>أعلى حرارة</th><th>وقت الذروة</th><th>التأخير عن ذروة الجو</th></tr>
  ${roomRow(SensorKind.foam, c.foamLagHours)}
  ${roomRow(SensorKind.normal, c.normalLagHours)}
</table>

<div class="kpi">
  <div><span class="v">${fmtTemp(c.maxGap)}</span><span class="l">أكبر فرق لحظي بين الغرفتين</span></div>
  <div><span class="v">${_esc(c.maxGapAt ?? '—')}</span><span class="l">وقت أكبر فرق</span></div>
  <div><span class="v">${fmtTemp(c.instantDelta?.abs())}</span><span class="l">الفرق دلوقتي (${(c.instantDelta ?? 0) <= 0 ? 'الفوم أبرد' : 'الفوم أسخن'})</span></div>
</div>

<div class="note">النتيجة المكتوبة في أول صفحة، والمقارنة بالجو في الصفحة اللي قبلها.</div>
${_materialBasisTable(d)}
''';
}

/// صفحة المقارنة بالجو: معدل التغير ونسبة العزل وبطء الاستجابة لكل نوع طوب
/// المتوقع نظريًا (ISO 13786) + المقارنة على نفس السمك
String _theoryBlock(ReportData d) {
  final t = d.theory;
  if (t == null) {
    if (!d.wallUnknown) return '';
    return '''
<h2>المتوقع نظريًا (ISO 13786)</h2>
<div class="note">غير معروف: في نوع طوب مختار مفيش له قيم منشورة موثوقة (كثافة وλ)،
فمفيش حساب نظري في التقرير ده. اختار نوع تاني أو اكتب القيم من «متقدم» في الإعدادات.</div>
''';
  }
  String row(String label, Iso13786Result r, double thickness, double? measured) {
    final diff = measured == null ? null : measured - r.insulationPercent;
    return '<tr><td class="name">$label (${(thickness * 100).round()} سم)</td>'
        '<td>${r.decrementFactor.toStringAsFixed(2)}</td>'
        '<td>${r.timeShiftHours.toStringAsFixed(1)} ساعة</td>'
        '<td>${r.insulationPercent.round()}٪</td>'
        '<td>${r.u.toStringAsFixed(2)}</td>'
        '<td>${measured == null ? '—' : '${measured.round()}٪'}'
        '${diff == null ? '' : ' (${diff >= 0 ? '+' : '−'}${diff.abs().round()})'}</td></tr>';
  }

  return '''
<h2>المتوقع نظريًا (ISO 13786)</h2>
<table class="grid">
  <tr><th>الحيطة</th><th>f</th><th>إزاحة الزمن</th><th>تخفيض متوقع</th><th>U (W/m²K)</th><th>المقاس (الفرق)</th></tr>
  ${row('غرفة الفوم', t.foamOwn, t.foamThickness, d.comparison.insulationOf(SensorKind.foam))}
  ${row('غرفة الطوب العادي', t.normalOwn, t.normalThickness, d.comparison.insulationOf(SensorKind.normal))}
</table>
<div class="note">${_esc(t.sameThicknessNote)}</div>
<div class="note">الأرقام «التقديرية» مش مقاسة على الحيطة — ومصدر كل رقم مذكور في صفحة «ملخص الفترة». الطريقة: ISO 13786:2017.</div>
''';
}

/// مصدر أرقام المواد: محسوبة من القياس / تقديرية / غير معروفة / جدول
String _materialBasisTable(ReportData d) {
  final f = d.foamMaterial;
  final n = d.normalMaterial;
  String line(String room, WallMaterial? m) {
    if (m == null) return '';
    String cell(double v, ValueBasis b, String unit) {
      if (b == ValueBasis.unknown) return 'غير معروفة';
      final num = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
      return '${basisLabel(b)} (<span dir="ltr">$num $unit</span>)';
    }

    return '<div class="note">$room — ${_esc(m.label)}: '
        'الكثافة ${cell(m.density, m.densityBasis, 'كجم/م³')}، '
        'و λ ${cell(m.lambda, m.lambdaBasis, 'W/m·K')}.</div>';
  }

  final lines = [line('غرفة الفوم', f), line('غرفة الطوب العادي', n)]
      .where((r) => r.isNotEmpty)
      .join('\n');
  if (lines.isEmpty) return '';
  return '<h2>مصدر أرقام المواد</h2>\n$lines';
}

/// شروط صلاحية القياس — نفس منطق الشاشة
String _validityBlock(RigComparison c) {
  final v = c.validity;
  final rows = [
    for (final chk in v.checks)
      '<tr><td class="name">${_esc(chk.label)}</td>'
          '<td>${_esc(chk.detail)}</td>'
          '<td>${chk.ok ? 'متحقق' : 'مش متحقق'}</td></tr>',
  ].join('\n  ');
  final fixes = v.blocking
      .map((chk) =>
          '<div class="note">• ${_esc(chk.label)} — ${_esc(chk.fix)}</div>')
      .join('\n');
  return '''
<h2>شروط صلاحية القياس</h2>
<table class="grid">
  <tr><th>الشرط</th><th>القيمة الحالية</th><th>الحالة</th></tr>
  $rows
</table>
<div class="verdict" style="${v.valid ? '' : 'background:#fdf5e6;border-color:#e0c07a'}">
${v.valid ? 'القياس صالح للحكم على العزل.' : 'القياس مش صالح للحكم على العزل — الأرقام تحت مؤشر مش رقم نهائي.'}
</div>
${v.notes.isEmpty ? '' : '<div class="note">ملاحظات (مش أخطاء — النتيجة بتتحسن لو اتظبطت): ${_esc(v.notes.map((c) => '${c.label} (${c.detail})').join('، '))}</div>'}
$fixes''';
}

String _comparisonPage(ReportData d) {
  final c = d.comparison;

  String row(SensorKind k) {
    final rate = c.rateOf(k);
    final ins = c.insulationOf(k);
    final lag = k == SensorKind.foam
        ? c.foamLagHours
        : (k == SensorKind.normal ? c.normalLagHours : null);
    final gap = c.instantGapToAmbient(k);
    final df = c.decrementFactorOf(k);
    final insText = ins == null
        ? (c.ambientRateSteady ? 'الجو ثابت' : '—')
        : '${ins.round()}٪';
    final gapText = gap == null
        ? '—'
        : '${gap.abs().toStringAsFixed(1)}° '
            '${gap >= 0 ? 'أبرد من الجو' : 'أسخن من الجو'}';
    return '<tr><td class="name">${k.longLabel}</td>'
        '<td>${rate == null ? '—' : rate.toStringAsFixed(2)}</td>'
        '<td>${_esc(insText)}</td>'
        '<td>${df == null ? '—' : df.toStringAsFixed(2)}</td>'
        '<td>${lag == null ? '—' : formatHours(lag)}</td>'
        '<td>${_esc(gapText)}</td></tr>';
  }

  final foamIns = c.insulationOf(SensorKind.foam);
  final normalIns = c.insulationOf(SensorKind.normal);
  final ambientRate = c.ambientRate;

  return '''
<h2>المقارنة بالجو — مين أبعد عن الجو وأبطأ تغيّرًا؟</h2>
<div class="verdict">${_esc(c.exposureSummary)}</div>

${d.stuckSensors.isEmpty ? '' : '<div class="verdict" style="background:#fdeeee;border-color:#e3a4a4">تحذير: حساس واقف — ' '${_esc(d.stuckSensors.join(' و'))}. القراية ثابتة من أكتر من ٣ ساعات والتانيين بيتغيروا، فتخفيض التذبذب والمعدلات مش موثوقة.</div>'}

${_validityBlock(c)}

<div class="kpi">
  <div><span class="v">${foamIns == null ? '—' : '${foamIns.round()}٪'}</span><span class="l">نسبة عزل غرفة الفوم</span></div>
  <div><span class="v">${normalIns == null ? '—' : '${normalIns.round()}٪'}</span><span class="l">نسبة عزل الطوب العادي</span></div>
  <div><span class="v">${ambientRate == null ? '—' : '${ambientRate.toStringAsFixed(2)}°'}</span><span class="l">معدل تغيّر الجو في الساعة</span></div>
</div>

<table class="grid">
  <tr><th>الحساس</th><th>معدل التغير (°/ساعة)</th><th>تخفيض التذبذب</th><th>مُعامل التخفيض DF</th><th>بطء الاستجابة</th><th>الفرق دلوقتي عن الجو</th></tr>
  ${SensorKind.values.map(row).join('\n  ')}
</table>

${_theoryBlock(d)}
''';
}

/// صفحة درجات-ساعة وشرح المعادلات (منفصلة عشان ما تتقطعش في آخر صفحة المقارنة)
String _degreePage(ReportData d) {
  final c = d.comparison;
  return '''
<h2>درجات-ساعة فوق ٢٦°</h2>
<table class="grid">
  <tr><th>الحساس</th><th>درجات-ساعة</th><th>معدل التغير (°/ساعة)</th></tr>
  ${[SensorKind.foam, SensorKind.normal, SensorKind.ambient].map((k) {
    final dh = c.degreeHoursOf(k);
    final rt = c.rateOf(k);
    return '<tr><td class="name">${k.longLabel}</td>'
        '<td>${dh == null ? '—' : dh.toStringAsFixed(2)}</td>'
        '<td>${rt == null ? '—' : rt.toStringAsFixed(2)}</td></tr>';
  }).join('\n  ')}
</table>
<div class="note">درجة-ساعة = مجموع (الحرارة − ٢٦) × عدد الساعات للأجزاء اللي فوق ٢٦ بس.</div>

<div class="note">
  معدل التغير = (أعلى حرارة − أقل حرارة) ÷ عدد ساعات الفترة (${c.run.length} قراية × ${intervalLabel(d.intervalSeconds)}).
  نسبة العزل = (١ − معدل تغير الغرفة ÷ معدل تغير الجو) × ١٠٠ — كل ما تزيد، العزل أحسن.
  بطء الاستجابة = الفرق بين وقت ذروة الغرفة ووقت ذروة الجو.
  ${c.ambientRateSteady ? 'الجو بره كان ثابت في الفترة دي، فنسبة العزل مش محسوبة.' : ''}
</div>
''';
}

String _chartPage(ReportData d) {
  if (d.chartPng == null) {
    return '''
<h2>الرسم البياني</h2>
<div class="note">الرسم مش متاح في النسخة دي (الجهاز ما قدرش ياخد صورة الرسم). الأرقام كاملة في الجداول تحت.</div>
''';
  }
  final b64 = base64Encode(d.chartPng!);
  return '''
<h2>الرسم البياني — آخر ${d.rangeHours} ساعة</h2>
<img class="chart" src="data:image/png;base64,$b64" alt="الرسم البياني" />
<div class="note">محور الحرارة على اليمين، ومحور الساعات تحت من أول الفترة لغاية دلوقتي. الخط بيتقطع عند القراية الناقصة.</div>
''';
}

String _tableHead() => '''
<table class="grid compact">
  <tr><th>الوقت</th><th>غرفة الفوم</th><th>غرفة الطوب العادي</th><th>الهوا بره</th></tr>''';

String _tableRow(Sample s) => '<tr>'
    '<td>${_esc(sampleTimeLabel(s))}</td>'
    '<td>${fmtTemp(s.foam)}</td>'
    '<td>${fmtTemp(s.normal)}</td>'
    '<td>${fmtTemp(s.ambient)}</td>'
    '</tr>';

String _conditionsBlock() => '''
<h2>ظروف التجربة</h2>
<div class="fill"><span class="lbl">مقاس الغرفة (الطول × العرض × الارتفاع):</span><span class="dots"></span></div>
<div class="fill"><span class="lbl">اتجاه الحوائط (الجهة اللي عليها الشمس):</span><span class="dots"></span></div>
<div class="fill"><span class="lbl">التهوية (شباك / مروحة / مقفولة):</span><span class="dots"></span></div>
<div class="fill"><span class="lbl">تاريخ صب الطوب:</span><span class="dots"></span></div>
<div class="fill"><span class="lbl">كثافة الطوب (كجم/م³):</span><span class="dots"></span></div>
<div class="sig"><div>التوقيع</div><div>ملاحظات</div></div>
''';

/// بناء التقرير كامل كـ HTML
String buildReportHtml(ReportData d) {
  // كل قرايات الفترة بتتطبع — مفيش اختصار ومفيش تلخيص، الجدول بيتقسم
  // على صفحات بدل ما يتقص
  final rows = d.samples;

  // أول صفحة: الغلاف + الرسم + النتيجة (زي ما اتطلب: الرسم والنتيجة الأول)
  final pages = <String>[
    '${_coverPage(d)}${_chartPage(d)}'
        '<h2>النتيجة</h2><div class="verdict">${_esc(d.comparison.verdict)}</div>',
    // التفاصيل بعد كده: المقارنة بالجو، وبعدها جداول الفترة
    _comparisonPage(d),
    _degreePage(d),
    _summaryPage(d),
  ];

  // جدول القرايات — مقسوم على صفحات
  if (rows.isEmpty) {
    pages.add('''<h2>القرايات</h2><div class="note">مفيش قرايات في الفترة دي.</div>''');
  } else {
    for (var start = 0; start < rows.length; start += kRowsPerPage) {
      final end = (start + kRowsPerPage) > rows.length
          ? rows.length
          : start + kRowsPerPage;
      final chunk = rows.sublist(start, end);
      final buf = StringBuffer()
        ..writeln('<h2>القرايات (${start + 1} – $end) من ${rows.length}</h2>');
      buf.writeln(_tableHead());
      for (final s in chunk) {
        buf.writeln(_tableRow(s));
      }
      buf.writeln('</table>');
      pages.add(buf.toString());
    }
  }

  // ظروف التجربة: نلحقها بآخر صفحة جدول لو فيها مكان، وإلا صفحة لوحدها
  final lastRows = rows.isEmpty ? 0 : rows.length - ((rows.length - 1) ~/ kRowsPerPage) * kRowsPerPage;
  final lastIsEmpty = rows.isEmpty;
  if (!lastIsEmpty && lastRows <= 12) {
    pages[pages.length - 1] = pages.last + _conditionsBlock();
  } else {
    pages.add(_conditionsBlock());
  }

  final total = pages.length;
  final body = StringBuffer();
  for (var i = 0; i < pages.length; i++) {
    final isLast = i == pages.length - 1;
    body.writeln('<div class="page${isLast ? ' last' : ''}">');
    body.writeln(pages[i]);
    body.writeln(_footer(i + 1, total, d.exportTime));
    body.writeln('</div>');
  }

  return '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head><meta charset="utf-8"><title>${_esc(d.appName)}</title><style>$_css</style></head>
<body>
$body
</body>
</html>''';
}

/// تحويل HTML لـ PDF — محرك الويب بتاع أندرويد هو اللي بيرسم العربي
Future<Uint8List> buildPdfFromHtml(String html) {
  // ignore: deprecated_member_use
  return Printing.convertHtml(
    html: html,
    format: const PdfPageFormat(
      210 * PdfPageFormat.mm,
      297 * PdfPageFormat.mm,
      marginAll: 0,
    ),
  );
}

/// اسم الملف: تقرير-عزل-20261219-0513.pdf
String reportFileName(DateTime t) =>
    'insulation-report-${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}.pdf';

/// مشاركة الـ PDF من خلال شيت المشاركة بتاع أندرويد
Future<void> sharePdfBytes(Uint8List bytes, String filename) async {
  try {
    final dir = await getTemporaryDirectory();
    final shareDir = Directory('${dir.path}/share_plus');
    await shareDir.create(recursive: true);
    final file = File('${shareDir.path}/$filename');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'تقرير قياس عزل الطوب',
      ),
    );
  } catch (_) {
    // لو التخزين أو شيت المشاركة رفضوا، نستخدم مشاركة مكتبة الطباعة
    await Printing.sharePdf(
      bytes: bytes,
      filename: filename,
      subject: 'تقرير قياس عزل الطوب',
    );
  }
}

/// تصدير كامل: HTML ← PDF ← شيت المشاركة
Future<Uint8List> exportReport(ReportData data) async {
  final html = buildReportHtml(data);
  final pdf = await buildPdfFromHtml(html);
  await sharePdfBytes(pdf, reportFileName(data.exportTime));
  return pdf;
}
