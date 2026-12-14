import 'package:abm_madrasa/features/students/data/student_portal_repository.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// Branded palette — matches the official annual marksheet so the single-term
// progress card reads as a member of the same family.
const _green = PdfColor.fromInt(0xFF1B3D2F);
const _pink = PdfColor.fromInt(0xFFE6318C);
const _totalBg = PdfColor.fromInt(0xFFBFE3CC);

/// Arabic subject labels (keyed by a normalised English name).
const Map<String, String> _subjectArabicMap = {
  'thilawa': 'تلاوة القرآن',
  'tilawa': 'تلاوة القرآن',
  'thilawath': 'تلاوة القرآن',
  'hifd': 'حفظ القرآن',
  'hifz': 'حفظ القرآن',
  'arabic': 'اللغة العربية',
  'arabiclanguage': 'اللغة العربية',
  'poonilavdua': 'الدينيات والدعاء',
  'poonilav': 'الدينيات والدعاء',
  'dua': 'الدينيات والدعاء',
  'deeniyath': 'الدينيات والدعاء',
  'malayalam': 'مليالم',
};

String _subjectArabic(String name) =>
    _subjectArabicMap[name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')] ?? '';

/// True when the text contains Arabic-script characters (render RTL with Amiri).
bool _hasArabic(String s) => s.runes.any((r) => r >= 0x0600 && r <= 0x06FF);

Future<pw.MemoryImage?> _loadAsset(String path) async {
  try {
    final b = await rootBundle.load(path);
    return pw.MemoryImage(b.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

Future<pw.Font?> _loadFont(String path) async {
  try {
    return pw.Font.ttf(await rootBundle.load(path));
  } catch (_) {
    return null;
  }
}

/// A rendered round Principal seal (used until a real seal PNG is supplied).
pw.Widget _principalSeal({String date = ''}) => pw.Container(
      width: 88,
      height: 88,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(
        shape: pw.BoxShape.circle,
        border: pw.Border.all(color: _green, width: 1.6),
      ),
      child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        pw.Text('THE PRINCIPAL',
            style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: _green)),
        pw.Text('Anas Bin Malik', style: const pw.TextStyle(fontSize: 6, color: _green)),
        pw.Text('Madrasa', style: const pw.TextStyle(fontSize: 6, color: _green)),
        if (date.isNotEmpty) pw.Text(date, style: const pw.TextStyle(fontSize: 5.5, color: _green)),
      ]),
    );

/// Builds and opens (print / save-as-PDF on web, share sheet on mobile) a
/// one-page progress report card for a single term, in the madrasa's branded
/// layout: two org logos flanking a bilingual title, a pink marksheet grid,
/// a green total row, Compliment / Result and Class Teacher / Parent / Principal
/// signatures with a round Principal seal.
///
/// Drop the real PNGs into assets/images/ to replace the text fallbacks:
///   logo_ncnp.png · logo_mathani.png · principal_seal.png · abm_logo.png
/// Arabic text uses the bundled Amiri font (assets/fonts/).
Future<void> shareReportCard(PortalProfile p, ReportRow r) async {
  final doc = pw.Document();
  final total = r.grades.fold<num>(0, (s, g) => s + g.mark);
  final avg = r.grades.isNotEmpty ? total / r.grades.length : 0;

  final watermark = await _loadAsset('assets/images/abm_logo.png');
  final leftLogo = await _loadAsset('assets/images/logo_ncnp.png');
  final rightLogo = await _loadAsset('assets/images/logo_mathani.png');
  final sealImg = await _loadAsset('assets/images/principal_seal.png');
  final arReg = await _loadFont('assets/fonts/Amiri-Regular.ttf');
  final arBold = await _loadFont('assets/fonts/Amiri-Bold.ttf');
  // Formal serif base theme (built-in Times — no asset needed).
  final serif = pw.Font.times();
  final serifBold = pw.Font.timesBold();

  const pink = _pink;
  const green = _green;
  final side = pw.BorderSide(color: pink, width: 0.9);
  pw.TextStyle ar({double size = 10, bool bold = false, PdfColor color = PdfColors.black}) =>
      pw.TextStyle(font: bold ? arBold : arReg, fontSize: size, color: color);

  final year = r.academicYear.isEmpty ? '' : r.academicYear;
  final termLabel = r.term.isEmpty ? 'TERM' : r.term.toUpperCase();

  pw.BoxDecoration dec({bool rt = true, bool b = true, PdfColor? bg}) => pw.BoxDecoration(
        color: bg,
        border: pw.Border(right: rt ? side : pw.BorderSide.none, bottom: b ? side : pw.BorderSide.none),
      );
  pw.Widget gcell({pw.Widget? child, String? text, bool bold = false, pw.Alignment align = pw.Alignment.center, PdfColor? bg, bool rt = true, bool b = true, double minHeight = 22}) =>
      pw.Container(
        decoration: dec(rt: rt, b: b, bg: bg),
        alignment: align,
        constraints: pw.BoxConstraints(minHeight: minHeight),
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 7),
        child: child ??
            pw.Text(text ?? '',
                style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );
  pw.Widget htxt(String t, {double size = 9.5}) => pw.Text(t,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold, letterSpacing: 0.3, color: green));

  pw.Widget lblVal(String label, String value, {String sep = ': '}) => pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text('$label$sep', style: const pw.TextStyle(fontSize: 10.5)),
          pw.Text(value, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
        ],
      );

  pw.Widget logoSlot(pw.MemoryImage? img, String l1, String l2, {required bool left}) {
    if (img != null) {
      return pw.Align(
        alignment: left ? pw.Alignment.centerLeft : pw.Alignment.centerRight,
        child: pw.Image(img, height: 74),
      );
    }
    return pw.Column(
      crossAxisAlignment: left ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Text(l1, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: green)),
        pw.Text(l2, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
      ],
    );
  }

  // Header: two logos flanking the bilingual title + title box.
  final header = pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
    pw.SizedBox(width: 120, child: logoSlot(leftLogo, 'National Center for', 'Non-Profit Sector', left: true)),
    pw.Expanded(
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.Text('ANAS BIN MALIK MADRASA. SHARAFIYA, JEDDAH',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 3),
        pw.Text('مركز أنس بن مالك ﷺ لتعليم الكتاب و السنة بجدة',
            textDirection: pw.TextDirection.rtl, style: ar(size: 12, bold: true)),
        pw.SizedBox(height: 7),
        pw.Container(
          padding: const pw.EdgeInsets.all(2),
          decoration: pw.BoxDecoration(border: pw.Border.all(color: green, width: 1.4), borderRadius: pw.BorderRadius.circular(8)),
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 5),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: green, width: 0.7), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
              pw.Text('PROGRESS REPORT', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.Text([termLabel, year].where((s) => s.isNotEmpty).join('  -  '),
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
        ),
      ]),
    ),
    pw.SizedBox(width: 120, child: logoSlot(rightLogo, 'Mathani Quranic', 'Association', left: false)),
  ]);

  // Marks grid: SUBJECT (bilingual) | MARKS | GRADE.
  final headerRow = pw.Row(children: [
    pw.Expanded(
      flex: 60,
      child: gcell(
        minHeight: 26,
        child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          htxt('SUBJECT', size: 10),
          pw.Text('الموضوع', textDirection: pw.TextDirection.rtl, style: ar(size: 9, bold: true)),
        ]),
      ),
    ),
    pw.Expanded(flex: 20, child: gcell(child: htxt('MARKS'), minHeight: 26)),
    pw.Expanded(flex: 20, child: gcell(child: htxt('GRADE'), minHeight: 26)),
  ]);

  final bodyRows = <pw.Widget>[];
  if (r.grades.isEmpty) {
    bodyRows.add(pw.Row(children: [
      pw.Expanded(flex: 60, child: gcell(text: 'No subjects recorded', align: pw.Alignment.centerLeft)),
      pw.Expanded(flex: 20, child: gcell(text: '—')),
      pw.Expanded(flex: 20, child: gcell(text: '—')),
    ]));
  }
  for (final g in r.grades) {
    final isAr = _hasArabic(g.subject);
    final arabic = isAr ? '' : _subjectArabic(g.subject);
    bodyRows.add(pw.Row(children: [
      pw.Expanded(
        flex: 60,
        child: gcell(
          align: pw.Alignment.centerLeft,
          child: isAr
              ? pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(g.subject, textDirection: pw.TextDirection.rtl, style: ar(size: 11, bold: true, color: green)))
              : pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  pw.Expanded(
                    child: pw.Text(g.subject.toUpperCase(),
                        style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, letterSpacing: 0.2, color: green)),
                  ),
                  if (arabic.isNotEmpty) pw.Text(arabic, textDirection: pw.TextDirection.rtl, style: ar(size: 10)),
                ]),
        ),
      ),
      pw.Expanded(flex: 20, child: gcell(text: '${g.mark}')),
      pw.Expanded(flex: 20, child: gcell(text: g.grade.isEmpty ? '—' : g.grade, bold: true)),
    ]));
  }

  final totalRow = pw.Row(children: [
    pw.Expanded(
      flex: 60,
      child: gcell(
        bg: _totalBg,
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
          pw.Text('المجموع', textDirection: pw.TextDirection.rtl, style: ar(size: 11, bold: true)),
          pw.Text(' / ', style: const pw.TextStyle(fontSize: 11)),
          pw.Text('TOTAL', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 0.3, color: green)),
        ]),
      ),
    ),
    pw.Expanded(flex: 20, child: gcell(text: r.grades.isEmpty ? '' : '$total', bold: true, bg: _totalBg)),
    pw.Expanded(flex: 20, child: gcell(text: '', bg: _totalBg)),
  ]);

  final marksTable = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border(top: side, left: side)),
    child: pw.Column(children: [headerRow, ...bodyRows, totalRow]),
  );

  pw.Widget hBox(String t) => gcell(child: htxt(t), minHeight: 20);
  pw.Widget bodyBox({String text = '', pw.Widget? child}) => gcell(
        child: child ?? pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
        align: pw.Alignment.centerLeft,
        minHeight: 50,
      );

  final complimentBox = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border(top: side, left: side)),
    child: pw.Column(children: [
      pw.Row(children: [pw.Expanded(child: hBox('COMPLIMENT')), pw.Expanded(child: hBox('RESULT'))]),
      pw.Row(children: [
        pw.Expanded(child: bodyBox(text: r.remarks.isEmpty ? '' : r.remarks)),
        pw.Expanded(
          child: bodyBox(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, mainAxisAlignment: pw.MainAxisAlignment.center, children: [
              pw.Text('Average: ${avg.toStringAsFixed(1)}',
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: green)),
              pw.SizedBox(height: 3),
              pw.Text('Attendance: ${r.attendanceRate.toStringAsFixed(0)}%', style: const pw.TextStyle(fontSize: 10)),
            ]),
          ),
        ),
      ]),
    ]),
  );

  final signaturesBox = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border(top: side, left: side)),
    child: pw.Column(children: [
      gcell(child: htxt('SIGNATURES'), minHeight: 20),
      pw.Row(children: [pw.Expanded(child: hBox('CLASS TEACHER')), pw.Expanded(child: hBox('PARENT')), pw.Expanded(child: hBox('PRINCIPAL'))]),
      pw.Row(children: [
        pw.Expanded(child: bodyBox()),
        pw.Expanded(child: bodyBox()),
        pw.Expanded(child: bodyBox()),
      ]),
    ]),
  );

  final sealWidget =
      sealImg != null ? pw.Image(sealImg, width: 110) : _principalSeal(date: DateFormat('dd MMM yyyy').format(DateTime.now()));

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(
      base: serif,
      bold: serifBold,
      // Fallback so unusual glyphs (em-dash, curly quotes) and any Arabic in
      // free-text remarks/names render instead of showing tofu boxes.
      fontFallback: [?arReg, ?arBold],
    ),
    margin: const pw.EdgeInsets.all(30),
    build: (ctx) => pw.Stack(
      alignment: pw.Alignment.center,
      children: [
        if (watermark != null) pw.Opacity(opacity: 0.05, child: pw.Image(watermark, width: 300)),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            header,
            pw.SizedBox(height: 16),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 4),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Row(children: [
                  pw.Expanded(child: lblVal('Name', p.fullName)),
                  pw.Expanded(child: lblVal('Admission No', p.admissionNumber)),
                ]),
                pw.SizedBox(height: 4),
                pw.Row(children: [
                  pw.Expanded(child: lblVal('Class', p.grade)),
                  pw.Expanded(child: lblVal('Shift', (p.shift == null || p.shift!.isEmpty) ? '-' : p.shift!)),
                ]),
                pw.SizedBox(height: 4),
                pw.Row(children: [
                  pw.Expanded(child: lblVal('Term', r.term.isEmpty ? '-' : r.term)),
                  pw.Expanded(child: lblVal('Academic Year', year.isEmpty ? '-' : year)),
                ]),
              ]),
            ),
            pw.SizedBox(height: 14),
            marksTable,
            pw.SizedBox(height: 16),
            complimentBox,
            pw.SizedBox(height: 10),
            signaturesBox,
            pw.SizedBox(height: 4),
            pw.Align(alignment: pw.Alignment.centerRight, child: sealWidget),
          ],
        ),
      ],
    ),
  ));

  final safeTerm = r.term.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  await Printing.layoutPdf(
    onLayout: (_) => doc.save(),
    name: 'ProgressReport_${p.admissionNumber}_$safeTerm.pdf',
  );
}
