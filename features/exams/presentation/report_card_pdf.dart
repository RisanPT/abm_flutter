import 'dart:typed_data';

import 'package:abm_madrasa/features/exams/data/exam_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// Finalized report-card palette (navy letterhead + script signatures).
const PdfColor _navy = PdfColor.fromInt(0xFF1F2A44);
const PdfColor _approvedGreen = PdfColor.fromInt(0xFF4C7A51);
const PdfColor _principalBlue = PdfColor.fromInt(0xFF1F4E8C);
const PdfColor _cellBorder = PdfColor.fromInt(0xFFD5D8DD);
const PdfColor _failRed = PdfColor.fromInt(0xFFB91C1C);
const PdfColor _failBg = PdfColor.fromInt(0xFFFEF2F2);

/// Default per-subject grade from a percentage matching `GradeScheme.fallback`.
String _gradeFor(num pct) => GradeScheme.fallback.gradeFor(pct);

const Set<String> _kGenericLoginUsernames = {
  'it_admin',
  'super_admin',
  'head_master',
  'admin',
  'staff',
};

/// Filters out raw internal login slugs such as `it_admin` so printed report cards
/// only display real teacher/principal names.
String _cleanSignerName(String raw) {
  final s = raw.trim();
  if (s.isEmpty || _kGenericLoginUsernames.contains(s.toLowerCase())) return '';
  return s;
}

/// Loads any bundled image asset as a PDF image, or null if it isn't present.
Future<pw.MemoryImage?> _loadAsset(String path) async {
  try {
    final bytes = await rootBundle.load(path);
    return pw.MemoryImage(bytes.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

/// Loads a bundled TTF font for the PDF, or null if it can't be read.
Future<pw.Font?> _loadFont(String path) async {
  try {
    return pw.Font.ttf(await rootBundle.load(path));
  } catch (_) {
    return null;
  }
}

/// True when the text contains Arabic-script characters (so it must render
/// right-to-left with the Amiri font instead of the Latin serif).
bool _hasArabic(String s) => s.runes.any((r) => r >= 0x0600 && r <= 0x06FF);

bool _isHalfYearlyName(String name) {
  final n = name.toLowerCase();
  return n.contains('half') || n.contains('mid-term') || n.contains('term 1');
}

bool _isFinalName(String name) => name.toLowerCase().contains('final');

/// Builds the student's official exam marksheet from their exam results.
///
/// Pairs the class's Half-Yearly → "First Term" and Final → "Final Exam" into the
/// combined annual marksheet (a single term still renders); falls back to the single
/// restyled report card for a non-term exam (e.g. a class test). Held results are
/// ignored. Returns false when the student has no usable exam result to print (the
/// caller can then fall back to another card or show a message).
///
/// Shared by the staff/exam "My Results" view and the student portal so both download
/// the same official pink marksheet.
Future<bool> downloadStudentExamMarksheet({
  required List<ExamResult> results,
  required String studentName,
  String admissionNumber = '',
  String classroom = '',
  String shift = '',
  GradeScheme? scheme,
}) async {
  final usable = results.where((r) => r.exam != null && !r.hold).toList();
  if (usable.isEmpty) return false;
  String clsOf(ExamResult r) => r.classroom.isNotEmpty ? r.classroom : (r.exam?.classroom ?? '');
  final cls = classroom.isNotEmpty ? classroom : clsOf(usable.first);
  final pool = usable.where((r) => clsOf(r) == cls).toList();
  final scope = pool.isNotEmpty ? pool : usable;
  ExamResult? ft;
  ExamResult? fe;
  for (final r in scope) {
    if (ft == null && _isHalfYearlyName(r.exam!.name)) ft = r;
    if (fe == null && _isFinalName(r.exam!.name)) fe = r;
  }
  // Term-specific vs combined (per the finalized workflow):
  //  • Only a First Term result (no Final yet) → single-term report card.
  //  • A Final result exists → combined First Term + Final Exam card.
  if (fe == null) {
    final r = ft ?? scope.first;
    await printReportCard(exam: r.exam!, result: r, studentName: studentName, admissionNumber: admissionNumber, scheme: scheme);
    return true;
  }
  await printAnnualMarksheet(
    studentName: studentName,
    admissionNumber: admissionNumber,
    classroom: cls.isNotEmpty ? cls : clsOf(fe),
    shift: shift.isNotEmpty ? shift : (fe.exam?.shift ?? fe.shift),
    firstTerm: ft != null ? (ft.exam!, ft) : null,
    finalExam: (fe.exam!, fe),
    scheme: scheme,
  );
  return true;
}

/// Generates and previews/prints a branded report card for one student's exam.
///
/// [classTeacherName]/[principalName] print on the sign-off line + seal; [approved]
/// and [published] annotate the workflow state. When [holdReason] is non-empty the
/// card renders an "ON HOLD" banner instead of claiming the result is final.
Future<void> printReportCard({
  required Exam exam,
  required ExamResult result,
  required String studentName,
  String admissionNumber = '',
  String classTeacherName = '',
  String principalName = '',
  bool approved = false,
  bool published = false,
  String holdReason = '',
  GradeScheme? scheme,
}) async {
  final doc = pw.Document();
  final logo = await _loadAsset('assets/images/logo_mathani.png');
  final arReg = await _loadFont('assets/fonts/Amiri-Regular.ttf');
  final arBold = await _loadFont('assets/fonts/Amiri-Bold.ttf');
  final script = await _loadFont('assets/fonts/GreatVibes-Regular.ttf');
  final sans = pw.Font.helvetica();
  final sansBold = pw.Font.helveticaBold();

  final ctName = _cleanSignerName(classTeacherName).isNotEmpty
      ? classTeacherName.trim()
      : (_cleanSignerName(exam.assignedTeacher).isNotEmpty
          ? exam.assignedTeacher.trim()
          : _cleanSignerName(exam.classApprovedBy));
  final pName = _cleanSignerName(principalName).isNotEmpty
      ? principalName.trim()
      : _cleanSignerName(exam.publishedBy);
  final isApproved = approved || exam.classApproved;
  final isPublished = published || exam.published;
  final effectiveScheme = scheme ?? GradeScheme.fallback;
  final resultPassed = effectiveScheme.isResultPassing(exam, result);
  final displayGrade = resultPassed ? result.grade : effectiveScheme.failingGrade;
  final classroom = result.classroom.isEmpty ? exam.classroom : result.classroom;
  final shift = exam.shift.isEmpty ? 'Shift-1' : exam.shift;
  final examDate = exam.date != null
      ? DateFormat('dd-MMM-yyyy').format(exam.date!)
      : DateFormat('dd-MMM-yyyy').format(DateTime.now());

  pw.TextStyle ar({double size = 10, bool bold = false, PdfColor color = PdfColors.black}) =>
      pw.TextStyle(font: bold ? arBold : arReg, fontSize: size, color: color);

  final letterhead = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1)),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logo != null) ...[pw.Image(logo, height: 60), pw.SizedBox(width: 14)],
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Text('ANAS BIN MALIK MADRASA SHARAFIYA, JEDDAH', textAlign: pw.TextAlign.center,
                style: pw.TextStyle(font: sansBold, fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('مركز أنس بن مالك رضي الله عنه لتعليم الكتاب و السنة بجدة',
                textDirection: pw.TextDirection.rtl, style: ar(size: 13, bold: true)),
          ])),
        ]),
      ),
      pw.Container(width: double.infinity, color: _navy, padding: const pw.EdgeInsets.symmetric(vertical: 9),
        child: pw.Center(child: pw.Text('REPORT CARD',
            style: pw.TextStyle(font: sansBold, color: PdfColors.white, fontSize: 17, fontWeight: pw.FontWeight.bold, letterSpacing: 5)))),
    ]),
  );

  pw.Widget info(String label, String value, {pw.CrossAxisAlignment align = pw.CrossAxisAlignment.start, pw.TextAlign ta = pw.TextAlign.left}) =>
      pw.Column(crossAxisAlignment: align, children: [
        pw.Text(label, textAlign: ta, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
        pw.SizedBox(height: 2),
        pw.Text(value.isEmpty ? ' ' : value, textAlign: ta, style: pw.TextStyle(font: sansBold, fontSize: 11, fontWeight: pw.FontWeight.bold)),
      ]);
  final infoSection = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(children: [
      pw.Expanded(flex: 34, child: info('Student', studentName)),
      pw.Expanded(flex: 18, child: info('ID', admissionNumber)),
      pw.Expanded(flex: 24, child: info('Class', classroom)),
      pw.Expanded(flex: 24, child: info('Shift', shift)),
    ]),
    pw.SizedBox(height: 12),
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: info('Exam', exam.name)),
      info('Date', examDate, align: pw.CrossAxisAlignment.end, ta: pw.TextAlign.right),
    ]),
  ]);

  pw.Widget th(String t) => pw.Container(alignment: pw.Alignment.center, padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: pw.Text(t, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: sansBold, color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold)));
  pw.Widget td({
    pw.Widget? child,
    String? text,
    bool bold = false,
    pw.Alignment align = pw.Alignment.center,
    double minHeight = 30,
    PdfColor color = PdfColors.black,
    PdfColor? bg,
  }) =>
      pw.Container(
        color: bg,
        alignment: align,
        constraints: pw.BoxConstraints(minHeight: minHeight),
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 7),
        child: child ??
            pw.Text(
              text ?? '',
              style: pw.TextStyle(
                font: bold ? sansBold : sans,
                fontSize: 10,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: color,
              ),
            ),
      );
  pw.Widget subjCell(String name) => td(align: pw.Alignment.centerLeft, child: _hasArabic(name)
      ? pw.Text(name, textDirection: pw.TextDirection.rtl, style: ar(size: 11, bold: true))
      : pw.Text(name, style: pw.TextStyle(font: sansBold, fontSize: 10, fontWeight: pw.FontWeight.bold)));

  const flexes = [28.0, 12.0, 12.0, 12.0, 12.0, 12.0, 12.0];
  final headerCells = ['Subject', 'External Marks', 'Internal Marks', 'Total Marks', 'Max Marks', '%', 'Grade'];
  final headerTr = pw.TableRow(decoration: const pw.BoxDecoration(color: _navy),
      children: [for (final h in headerCells) th(h)]);
  final markBySubj = {for (final m in result.marks) m.subject: m};
  final rowSubjects = exam.subjects.isNotEmpty
      ? exam.subjects
      : [for (final m in result.marks) ExamSubject(name: m.subject, maxMarks: 0)];
  final dataRows = [
    for (final subj in rowSubjects)
      () {
        final m = markBySubj[subj.name];
        final hasInt = exam.hasInternalFor(subj);
        final maxTotal = subj.maxMarks > 0 ? exam.subjectMaxTotal(subj) : 0;
        if (m == null) {
          return pw.TableRow(children: [
            subjCell(subj.name),
            td(text: '-'),
            td(text: '-'),
            td(text: '-', bold: true),
            td(text: maxTotal > 0 ? '$maxTotal' : '-'),
            td(text: '-'),
            td(text: '-'),
          ]);
        }
        final total = hasInt ? m.combined : m.score;
        final pct = maxTotal > 0 ? (total / maxTotal) * 100 : 0;
        final subjPass = subj.effectivePassMark(effectiveScheme.passMark);
        final subjFailed = maxTotal > 0 && pct < subjPass;
        final markColor = subjFailed ? _failRed : PdfColors.black;
        final markBg = subjFailed ? _failBg : null;
        return pw.TableRow(children: [
          subjCell(subj.name),
          td(text: '${m.score}', bold: subjFailed, color: markColor, bg: markBg),
          td(text: hasInt ? '${m.internalTotal}' : '-', bold: subjFailed, color: markColor, bg: markBg),
          td(text: '$total', bold: true, color: markColor, bg: markBg),
          td(text: '$maxTotal', bg: markBg),
          td(text: '${pct.toStringAsFixed(1)}%', bold: subjFailed, color: markColor, bg: markBg),
          td(
            text: subjFailed ? effectiveScheme.failingGrade : (scheme?.gradeFor(pct) ?? _gradeFor(pct)),
            bold: subjFailed,
            color: markColor,
            bg: markBg,
          ),
        ]);
      }(),
  ];
  final marksTable = pw.Table(
    border: pw.TableBorder.all(color: _cellBorder, width: 0.8),
    columnWidths: {for (var i = 0; i < flexes.length; i++) i: pw.FlexColumnWidth(flexes[i])},
    children: [headerTr, ...dataRows],
  );

  final summary = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.8)),
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('${result.total} / ${result.maxTotal}', style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Text('Total', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.Text('${result.percentage} %', style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Text('Percentage', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Text(displayGrade, style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold, color: resultPassed ? PdfColors.black : _failRed)),
        pw.Text('Grade', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
    ]),
  );

  pw.TextStyle scriptStyle(PdfColor c) => script != null
      ? pw.TextStyle(font: script, fontSize: 30, color: c)
      : pw.TextStyle(font: pw.Font.timesItalic(), fontSize: 24, fontStyle: pw.FontStyle.italic, color: c);
  final signatures = pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Approved', style: scriptStyle(_approvedGreen)),
      pw.Text(ctName.isNotEmpty ? 'By $ctName (Class Teacher)' : 'By Class Teacher',
          style: const pw.TextStyle(fontSize: 8, letterSpacing: 1.5, color: PdfColors.grey700)),
    ]),
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Text('Principal', style: scriptStyle(_principalBlue)),
      if (pName.isNotEmpty)
        pw.Text(pName, style: pw.TextStyle(font: sansBold, fontSize: 8.5, letterSpacing: 1.0, color: _principalBlue)),
      pw.Text('ANAS BIN MALIK - MADRASA', style: pw.TextStyle(fontSize: 8, letterSpacing: 1.5, color: _principalBlue)),
    ]),
  ]);

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
    margin: const pw.EdgeInsets.all(26),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      letterhead,
      if (holdReason.isNotEmpty) ...[
        pw.SizedBox(height: 10),
        pw.Container(width: double.infinity, padding: const pw.EdgeInsets.all(9),
          decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFFFEF2F2), border: pw.Border.all(color: const PdfColor.fromInt(0xFFDC2626))),
          child: pw.Text('RESULT ON HOLD — $holdReason', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFFB91C1C)))),
      ],
      pw.SizedBox(height: 14),
      infoSection,
      pw.SizedBox(height: 14),
      marksTable,
      pw.SizedBox(height: 16),
      summary,
      if (scheme != null && holdReason.isEmpty) ...[
        pw.SizedBox(height: 8),
        pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: pw.BoxDecoration(
              color: resultPassed ? const PdfColor.fromInt(0xFFE7F3EC) : const PdfColor.fromInt(0xFFFBE9E9),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              resultPassed ? 'RESULT: PASS' : 'RESULT: FAIL',
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold,
                color: resultPassed ? _approvedGreen : const PdfColor.fromInt(0xFFB91C1C)),
            ),
          ),
        ),
      ],
      if (isApproved || isPublished) ...[
        pw.SizedBox(height: 6),
        pw.Text(
          [
            if (isApproved) 'Approved by Class Teacher${ctName.isNotEmpty ? ' ($ctName)' : ''}',
            if (isPublished) pName.isNotEmpty ? 'Published by Principal ($pName)' : 'Published',
          ].join('  ·  '),
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
      ],
      pw.SizedBox(height: 30),
      signatures,
    ]),
  ));

  await Printing.layoutPdf(onLayout: (_) => doc.save());
}

ExamMark? _markFor(ExamResult? r, String subject) {
  if (r == null) return null;
  for (final m in r.marks) {
    if (m.subject == subject) return m;
  }
  return null;
}

/// Combined annual marksheet — a close replica of the madrasa's official printed card.
///
/// Header: two org logos (National Center for Non-Profit Sector + Mathani Quranic
/// Association) flanking the bilingual title block; a pink/magenta grid with First Term
/// (Half-Yearly) and Final Exam side by side (External / Internal / Total each) and a
/// bilingual (English + Arabic) subject column; a green TOTAL row; Compliment / Result
/// and Class Teacher / Parent / Principal signature blocks with a round Principal seal.
///
/// Drop the real PNGs into assets/images/ to replace the text fallbacks:
///   logo_ncnp.png · logo_mathani.png · principal_seal.png
/// Arabic text uses the bundled Amiri font (assets/fonts/).
///
/// Pass whichever term(s) exist; a single term still renders (the other side is blank).
Future<void> printAnnualMarksheet({
  required String studentName,
  String admissionNumber = '',
  required String classroom,
  String shift = 'Shift-1',
  String year = '',
  (Exam, ExamResult)? firstTerm,
  (Exam, ExamResult)? finalExam,
  String classTeacherName = '',
  String principalName = '',
  GradeScheme? scheme,
}) async {
  final doc = pw.Document();
  final logo = await _loadAsset('assets/images/logo_mathani.png');
  final arReg = await _loadFont('assets/fonts/Amiri-Regular.ttf');
  final arBold = await _loadFont('assets/fonts/Amiri-Bold.ttf');
  final script = await _loadFont('assets/fonts/GreatVibes-Regular.ttf');
  final sans = pw.Font.helvetica();
  final sansBold = pw.Font.helveticaBold();

  final side = pw.BorderSide(color: _cellBorder, width: 0.8);

  pw.TextStyle ar({double size = 10, bool bold = false, PdfColor color = PdfColors.black}) =>
      pw.TextStyle(font: bold ? arBold : arReg, fontSize: size, color: color);

  final ftExam = firstTerm?.$1;
  final ftRes = firstTerm?.$2;
  final feExam = finalExam?.$1;
  final feRes = finalExam?.$2;

  // Subject order = union of both terms' subject lists; per-term max (incl. internal).
  final subjects = <String>[];
  final ftMax = <String, int>{};
  final feMax = <String, int>{};
  void collect(Exam? e, Map<String, int> into) {
    if (e == null) return;
    for (final s in e.subjects) {
      if (!subjects.contains(s.name)) subjects.add(s.name);
      into[s.name] = e.subjectMaxTotal(s);
    }
  }

  collect(feExam, feMax);
  collect(ftExam, ftMax);

  final ctName = _cleanSignerName(classTeacherName).isNotEmpty
      ? classTeacherName.trim()
      : (_cleanSignerName(feExam?.assignedTeacher ?? '').isNotEmpty
          ? feExam!.assignedTeacher.trim()
          : (_cleanSignerName(ftExam?.assignedTeacher ?? '').isNotEmpty
              ? ftExam!.assignedTeacher.trim()
              : (_cleanSignerName(feExam?.classApprovedBy ?? '').isNotEmpty
                  ? _cleanSignerName(feExam!.classApprovedBy)
                  : _cleanSignerName(ftExam?.classApprovedBy ?? ''))));
  final pName = _cleanSignerName(principalName).isNotEmpty
      ? principalName.trim()
      : (_cleanSignerName(feExam?.publishedBy ?? '').isNotEmpty
          ? _cleanSignerName(feExam!.publishedBy)
          : _cleanSignerName(ftExam?.publishedBy ?? ''));
  final examDate = feExam?.date ?? ftExam?.date;
  final resolvedYear = year.isNotEmpty
      ? year
      : (feExam?.date ?? ftExam?.date) != null
          ? '${(feExam?.date ?? ftExam!.date)!.year}-${(feExam?.date ?? ftExam!.date)!.year + 1}'
          : '${DateTime.now().year}';

  // ---- navy header cells + grey body cells ---------------------------------
  pw.Widget hcell(String t, {double size = 8.5, double minHeight = 20}) => pw.Container(
        decoration: pw.BoxDecoration(color: _navy, border: pw.Border(right: side, bottom: side)),
        alignment: pw.Alignment.center,
        constraints: pw.BoxConstraints(minHeight: minHeight),
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        child: pw.Text(t, textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: sansBold, color: PdfColors.white, fontSize: size, fontWeight: pw.FontWeight.bold)),
      );
  pw.Widget bcell({pw.Widget? child, String? text, bool bold = false, pw.Alignment align = pw.Alignment.center, PdfColor? bg, double minHeight = 22, PdfColor color = PdfColors.black}) =>
      pw.Container(
        decoration: pw.BoxDecoration(color: bg, border: pw.Border(right: side, bottom: side)),
        alignment: align,
        constraints: pw.BoxConstraints(minHeight: minHeight),
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
        child: child ?? pw.Text(text ?? '', style: pw.TextStyle(font: bold ? sansBold : sans, fontSize: 9.5, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color)),
      );

  // ---- table header (merged term groups) -----------------------------------
  pw.Widget termHeaderBlock(String label) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          hcell(label, size: 9, minHeight: 16),
          pw.Row(children: [
            pw.Expanded(child: hcell('EXT', size: 7.5, minHeight: 20)),
            pw.Expanded(child: hcell('INT', size: 7.5, minHeight: 20)),
            pw.Expanded(child: hcell('TOTAL', size: 7.5, minHeight: 20)),
          ]),
        ],
      );

  final tableHeader = pw.Row(children: [
    pw.Expanded(flex: 26, child: hcell('SUBJECT', size: 9, minHeight: 36)),
    pw.Expanded(flex: 27, child: termHeaderBlock('FIRST TERM')),
    pw.Expanded(flex: 27, child: termHeaderBlock('FINAL EXAM')),
    pw.Expanded(flex: 10, child: hcell('TOTAL', size: 8, minHeight: 36)),
    pw.Expanded(flex: 10, child: hcell('MAX', size: 8, minHeight: 36)),
  ]);

  // ---- body rows -----------------------------------------------------------
  bool subjHasInternal(Exam? e, String subject) {
    if (e == null) return false;
    final subj = e.subjects.where((s) => s.name == subject).firstOrNull;
    return subj != null ? e.hasInternalFor(subj) : e.internalEnabled;
  }
  List<String> triple(Exam? e, ExamResult? r, String subject) {
    final m = _markFor(r, subject);
    if (m == null) return ['', '', ''];
    final on = subjHasInternal(e, subject);
    return [m.score.toString(), on ? m.internalTotal.toString() : '-', (on ? m.combined : m.score).toString()];
  }
  num subjTotal(Exam? e, ExamResult? r, String subject) {
    final m = _markFor(r, subject);
    if (m == null) return 0;
    return subjHasInternal(e, subject) ? m.combined : m.score;
  }

  num ftTotalSum = 0, feTotalSum = 0, ftMaxSum = 0, feMaxSum = 0;
  final passThreshold = scheme?.passMark ?? 40;
  final bodyRows = <pw.Widget>[];
  for (final s in subjects) {
    final ft = triple(ftExam, ftRes, s);
    final fe = triple(feExam, feRes, s);
    final ftT = subjTotal(ftExam, ftRes, s);
    final feT = subjTotal(feExam, feRes, s);
    final ftM = ftMax[s] ?? 0;
    final feM = feMax[s] ?? 0;
    final ftSubj = ftExam?.subjects.where((x) => x.name == s).firstOrNull;
    final feSubj = feExam?.subjects.where((x) => x.name == s).firstOrNull;
    final ftPassCut = ftSubj?.effectivePassMark(passThreshold) ?? passThreshold;
    final fePassCut = feSubj?.effectivePassMark(passThreshold) ?? passThreshold;
    final ftFailed = ftExam != null && _markFor(ftRes, s) != null && ftM > 0 && (ftT / ftM) * 100 < ftPassCut;
    final feFailed = feExam != null && _markFor(feRes, s) != null && feM > 0 && (feT / feM) * 100 < fePassCut;
    final rowMax = ftM + feM;
    ftTotalSum += ftT;
    feTotalSum += feT;
    ftMaxSum += ftM;
    feMaxSum += feM;
    final isAr = _hasArabic(s);
    bodyRows.add(pw.Row(children: [
      pw.Expanded(
        flex: 26,
        child: bcell(
          align: pw.Alignment.centerLeft,
          child: isAr
              ? pw.Text(s, textDirection: pw.TextDirection.rtl, style: ar(size: 11, bold: true))
              : pw.Text(s, style: pw.TextStyle(font: sansBold, fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
        ),
      ),
      pw.Expanded(flex: 9, child: bcell(text: ft[0], bold: ftFailed, color: ftFailed ? _failRed : PdfColors.black, bg: ftFailed ? _failBg : null)),
      pw.Expanded(flex: 9, child: bcell(text: ft[1], bold: ftFailed, color: ftFailed ? _failRed : PdfColors.black, bg: ftFailed ? _failBg : null)),
      pw.Expanded(flex: 9, child: bcell(text: ft[2], bold: ftFailed, color: ftFailed ? _failRed : PdfColors.black, bg: ftFailed ? _failBg : null)),
      pw.Expanded(flex: 9, child: bcell(text: fe[0], bold: feFailed, color: feFailed ? _failRed : PdfColors.black, bg: feFailed ? _failBg : null)),
      pw.Expanded(flex: 9, child: bcell(text: fe[1], bold: feFailed, color: feFailed ? _failRed : PdfColors.black, bg: feFailed ? _failBg : null)),
      pw.Expanded(flex: 9, child: bcell(text: fe[2], bold: feFailed, color: feFailed ? _failRed : PdfColors.black, bg: feFailed ? _failBg : null)),
      pw.Expanded(flex: 10, child: bcell(text: '${ftT + feT}', bold: true, color: (ftFailed || feFailed) ? _failRed : PdfColors.black)),
      pw.Expanded(flex: 10, child: bcell(text: rowMax > 0 ? '$rowMax' : '')),
    ]));
  }

  final grandTotal = ftTotalSum + feTotalSum;
  final grandMax = ftMaxSum + feMaxSum;
  final grandPct = grandMax > 0 ? (grandTotal / grandMax * 100) : 0;
  final grandPctStr = grandPct.toStringAsFixed(2);
  final fePass = feRes == null || scheme == null ? true : scheme.isResultPassing(feExam, feRes);
  final ftPass = ftRes == null || scheme == null ? true : scheme.isResultPassing(ftExam, ftRes);
  final grandPassed = scheme == null ? null : (scheme.passed(grandPct) && fePass && (feExam != null || ftPass));
  final grandGrade = (grandPassed == false && scheme != null)
      ? scheme.failingGrade
      : (scheme?.gradeFor(grandPct) ?? _gradeFor(grandPct));

  const totalBg = PdfColor.fromInt(0xFFEDEFF3);
  final totalRow = pw.Row(children: [
    pw.Expanded(flex: 26, child: bcell(bg: totalBg, align: pw.Alignment.centerLeft,
        child: pw.Text('TOTAL', style: pw.TextStyle(font: sansBold, fontSize: 10, fontWeight: pw.FontWeight.bold)))),
    pw.Expanded(flex: 9, child: bcell(text: '', bg: totalBg)),
    pw.Expanded(flex: 9, child: bcell(text: '', bg: totalBg)),
    pw.Expanded(flex: 9, child: bcell(text: ftTotalSum > 0 ? '$ftTotalSum' : '', bold: true, bg: totalBg)),
    pw.Expanded(flex: 9, child: bcell(text: '', bg: totalBg)),
    pw.Expanded(flex: 9, child: bcell(text: '', bg: totalBg)),
    pw.Expanded(flex: 9, child: bcell(text: feTotalSum > 0 ? '$feTotalSum' : '', bold: true, bg: totalBg)),
    pw.Expanded(flex: 10, child: bcell(text: '$grandTotal', bold: true, bg: totalBg)),
    pw.Expanded(flex: 10, child: bcell(text: grandMax > 0 ? '$grandMax' : '', bold: true, bg: totalBg)),
  ]);

  final marksTable = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border(top: side, left: side)),
    child: pw.Column(children: [tableHeader, ...bodyRows, totalRow]),
  );

  // ---- summary (grand total / percentage / grade) --------------------------
  final summary = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 0.8)),
    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('$grandTotal / $grandMax', style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Text('Grand Total', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        pw.Text('$grandPctStr %', style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.Text('Percentage', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
        pw.Text(grandGrade, style: pw.TextStyle(font: sansBold, fontSize: 13, fontWeight: pw.FontWeight.bold, color: grandPassed == false ? _failRed : PdfColors.black)),
        pw.Text('Grade', style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
      ])),
    ]),
  );

  // ---- script signatures ---------------------------------------------------
  pw.TextStyle scriptStyle(PdfColor c) => script != null
      ? pw.TextStyle(font: script, fontSize: 30, color: c)
      : pw.TextStyle(font: pw.Font.timesItalic(), fontSize: 24, fontStyle: pw.FontStyle.italic, color: c);
  final signatures = pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('Approved', style: scriptStyle(_approvedGreen)),
      pw.Text(ctName.isNotEmpty ? 'By $ctName (Class Teacher)' : 'By Class Teacher',
          style: const pw.TextStyle(fontSize: 8, letterSpacing: 2, color: PdfColors.grey700)),
    ]),
    pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
      pw.Text('Principal', style: scriptStyle(_principalBlue)),
      if (pName.isNotEmpty)
        pw.Text(pName, style: pw.TextStyle(font: sansBold, fontSize: 8.5, letterSpacing: 1.0, color: _principalBlue)),
      pw.Text('ANAS BIN MALIK - MADRASA', style: pw.TextStyle(fontSize: 8, letterSpacing: 1.5, color: _principalBlue)),
    ]),
  ]);

  // ---- letterhead (single Mathani logo + bilingual title + navy band) ------
  final letterhead = pw.Container(
    decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1)),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logo != null) ...[pw.Image(logo, height: 56), pw.SizedBox(width: 14)],
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
            pw.Text('ANAS BIN MALIK MADRASA SHARAFIYA, JEDDAH', textAlign: pw.TextAlign.center,
                style: pw.TextStyle(font: sansBold, fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('مركز أنس بن مالك رضي الله عنه لتعليم الكتاب و السنة بجدة',
                textDirection: pw.TextDirection.rtl, style: ar(size: 13, bold: true)),
          ])),
        ]),
      ),
      pw.Container(width: double.infinity, color: _navy, padding: const pw.EdgeInsets.symmetric(vertical: 8),
        child: pw.Center(child: pw.Text('COMBINED REPORT CARD',
            style: pw.TextStyle(font: sansBold, color: PdfColors.white, fontSize: 16, fontWeight: pw.FontWeight.bold, letterSpacing: 4)))),
    ]),
  );

  pw.Widget info(String label, String value, {pw.CrossAxisAlignment align = pw.CrossAxisAlignment.start, pw.TextAlign ta = pw.TextAlign.left}) =>
      pw.Column(crossAxisAlignment: align, children: [
        pw.Text(label, textAlign: ta, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600)),
        pw.SizedBox(height: 2),
        pw.Text(value.isEmpty ? ' ' : value, textAlign: ta, style: pw.TextStyle(font: sansBold, fontSize: 11, fontWeight: pw.FontWeight.bold)),
      ]);
  final infoSection = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
    pw.Row(children: [
      pw.Expanded(flex: 34, child: info('Student', studentName)),
      pw.Expanded(flex: 18, child: info('ID', admissionNumber)),
      pw.Expanded(flex: 24, child: info('Class', classroom)),
      pw.Expanded(flex: 24, child: info('Shift', shift.isEmpty ? 'Shift-1' : shift)),
    ]),
    pw.SizedBox(height: 10),
    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(child: info('Academic Year', resolvedYear)),
      info('Date', examDate != null ? DateFormat('dd-MMM-yyyy').format(examDate) : '', align: pw.CrossAxisAlignment.end, ta: pw.TextAlign.right),
    ]),
  ]);

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
      margin: const pw.EdgeInsets.all(26),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          letterhead,
          pw.SizedBox(height: 12),
          infoSection,
          pw.SizedBox(height: 12),
          marksTable,
          pw.SizedBox(height: 16),
          summary,
          if (grandPassed != null) ...[
            pw.SizedBox(height: 8),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: grandPassed ? const PdfColor.fromInt(0xFFE7F3EC) : const PdfColor.fromInt(0xFFFBE9E9),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  grandPassed ? 'RESULT: PASS' : 'RESULT: FAIL',
                  style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold,
                    color: grandPassed ? _approvedGreen : const PdfColor.fromInt(0xFFB91C1C)),
                ),
              ),
            ),
          ],
          pw.SizedBox(height: 26),
          signatures,
        ],
      ),
    ),
  );

  await Printing.layoutPdf(onLayout: (_) => doc.save());
}

/// Generates the raw PDF bytes for a class result gazette / master marks sheet.
Future<Uint8List> buildClassResultGazetteBytes({
  required Exam exam,
  required List<ExamResult> results,
  required List<StudentModel> students,
  GradeScheme? scheme,
}) async {
  const green = PdfColor.fromInt(0xFF1B3D2F);
  final passMark = scheme?.passMark ?? 40;
  final passMarkStr = passMark % 1 == 0 ? '${passMark.toInt()}' : '$passMark';
  final doc = pw.Document();
  final arReg = await _loadFont('assets/fonts/Amiri-Regular.ttf');
  final arBold = await _loadFont('assets/fonts/Amiri-Bold.ttf');
  final sans = pw.Font.helvetica();
  final sansBold = pw.Font.helveticaBold();

  pw.TextStyle ar({double size = 9, bool bold = false, PdfColor color = PdfColors.black}) =>
      pw.TextStyle(font: bold ? arBold : arReg, fontSize: size, color: color);

  final resultsByStudent = {for (final r in results) r.studentId: r};

  // Sort students by result rank/percentage (highest first), then by name
  final sortedStudents = List<StudentModel>.from(students);
  sortedStudents.sort((a, b) {
    final ra = resultsByStudent[a.id];
    final rb = resultsByStudent[b.id];
    if (ra != null && rb != null) {
      return rb.percentage.compareTo(ra.percentage);
    }
    if (ra != null) return -1;
    if (rb != null) return 1;
    return a.fullName.compareTo(b.fullName);
  });

  // KPI Calculations (scoped to the passed students so filtered exports match header stats)
  final studentIds = {for (final s in students) s.id};
  final gradedResults = results.where((r) => r.maxTotal > 0 && studentIds.contains(r.studentId)).toList();
  final classAvg = gradedResults.isNotEmpty
      ? (gradedResults.map((r) => r.percentage).reduce((a, b) => a + b) / gradedResults.length).toStringAsFixed(1)
      : '0.0';
  final highestScore = gradedResults.isNotEmpty
      ? gradedResults.map((r) => r.percentage).reduce((a, b) => a > b ? a : b).toStringAsFixed(1)
      : '0.0';
  final passedCount = gradedResults.where((r) => GradeScheme.resultPassed(exam, r, passMark)).length;
  final passRate = gradedResults.isNotEmpty
      ? ((passedCount / gradedResults.length) * 100).toStringAsFixed(1)
      : '0.0';

  pw.Widget cellText(String text, {bool bold = false, PdfColor color = PdfColors.black, double size = 8.5, pw.TextAlign align = pw.TextAlign.center}) {
    final hasAr = _hasArabic(text);
    return pw.Text(
      text,
      textAlign: align,
      textDirection: hasAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      style: hasAr
          ? ar(size: size + 0.5, bold: bold, color: color)
          : pw.TextStyle(font: bold ? sansBold : sans, fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color),
    );
  }

  pw.Widget thCell(String text, {String? subText}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        alignment: pw.Alignment.center,
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            cellText(text, bold: true, color: PdfColors.white, size: 8),
            if (subText != null)
              pw.Text(subText, style: pw.TextStyle(font: sans, fontSize: 7, color: PdfColors.grey200)),
          ],
        ),
      );

  pw.Widget tdCell(String text, {bool bold = false, pw.Alignment align = pw.Alignment.center, PdfColor color = PdfColors.black, PdfColor? bg}) => pw.Container(
        color: bg,
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
        alignment: align,
        child: cellText(text, bold: bold, color: color, size: 8.5, align: align == pw.Alignment.centerLeft ? pw.TextAlign.left : pw.TextAlign.center),
      );

  final anySubjectInternal = exam.subjects.any((s) => exam.hasInternalFor(s));

  final Map<int, pw.TableColumnWidth> colWidths = {
    0: const pw.FixedColumnWidth(20),
    1: const pw.FlexColumnWidth(2.2),
  };
  int colIdx = 2;
  for (int c = 0; c < exam.subjects.length; c++) {
    colWidths[colIdx++] = const pw.FlexColumnWidth(1.0);
  }
  if (anySubjectInternal) {
    colWidths[colIdx++] = const pw.FixedColumnWidth(32); // Int.
  }
  colWidths[colIdx++] = const pw.FixedColumnWidth(54); // Total
  colWidths[colIdx++] = const pw.FixedColumnWidth(38); // %
  colWidths[colIdx++] = const pw.FixedColumnWidth(34); // Grade
  colWidths[colIdx++] = const pw.FixedColumnWidth(56); // Status

  final tableRows = <pw.TableRow>[
    pw.TableRow(
      decoration: const pw.BoxDecoration(color: green),
      children: [
        thCell('#'),
        thCell('Student Name'),
        for (final s in exam.subjects)
          thCell(
            s.name,
            subText: '(${exam.subjectMaxTotal(s)}${s.passMark != null ? ' · >=${s.passMark! % 1 == 0 ? s.passMark!.toInt() : s.passMark}%' : ''})',
          ),
        if (anySubjectInternal) thCell('Int.'),
        thCell('Total'),
        thCell('%'),
        thCell('Grade'),
        thCell('Status'),
      ],
    ),
  ];

  for (int i = 0; i < sortedStudents.length; i++) {
    final s = sortedStudents[i];
    final r = resultsByStudent[s.id];
    final marksMap = {for (final m in (r?.marks ?? const <ExamMark>[])) m.subject: m};
    final internalSum = r == null ? 0 : r.marks.fold<num>(0, (a, m) => a + m.internalTotal);

    tableRows.add(
      pw.TableRow(
        decoration: i.isOdd ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)) : null,
        children: [
          tdCell('${i + 1}', bold: true),
          tdCell(s.fullName, align: pw.Alignment.centerLeft, bold: true),
          for (final subj in exam.subjects)
            () {
              final mk = marksMap[subj.name];
              if (mk == null) return tdCell('-');
              final earned = exam.hasInternalFor(subj) ? mk.combined : mk.score;
              final subjMax = exam.subjectMaxTotal(subj);
              final subjPass = subj.effectivePassMark(passMark);
              final subjFailed = subjMax > 0 && (earned / subjMax) * 100 < subjPass;
              return tdCell(
                earned % 1 == 0 ? '${earned.toInt()}' : '$earned',
                bold: subjFailed,
                color: subjFailed ? _failRed : PdfColors.black,
                bg: subjFailed ? _failBg : null,
              );
            }(),
          if (anySubjectInternal) tdCell(r != null ? (internalSum % 1 == 0 ? '${internalSum.toInt()}' : '$internalSum') : '-'),
          tdCell(r != null ? '${r.total}/${r.maxTotal}' : '-', bold: true),
          tdCell(r != null ? '${r.percentage}%' : '-', bold: true),
          tdCell(
            r == null
                ? '-'
                : (GradeScheme.resultPassed(exam, r, passMark)
                    ? (r.grade.isNotEmpty ? r.grade : '-')
                    : (scheme?.failingGrade ?? 'F')),
            bold: true,
            color: r != null && r.maxTotal > 0 && !GradeScheme.resultPassed(exam, r, passMark)
                ? _failRed
                : PdfColors.black,
          ),
          tdCell(
            r != null && r.maxTotal > 0 ? (GradeScheme.resultPassed(exam, r, passMark) ? 'PASS' : 'FAIL') : 'PENDING',
            bold: true,
            color: r != null && r.maxTotal > 0
                ? (GradeScheme.resultPassed(exam, r, passMark) ? _approvedGreen : _failRed)
                : PdfColors.grey600,
          ),
        ],
      ),
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
      margin: const pw.EdgeInsets.all(20),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const pw.BoxDecoration(color: green),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('ANAS BIN MALIK MADRASA',
                          style: pw.TextStyle(font: sansBold, color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                      pw.Text('EXAMINATION RESULT GAZETTE',
                          style: pw.TextStyle(font: sansBold, color: const PdfColor.fromInt(0xFFE2B961), fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      cellText('Exam: ${exam.name}', bold: true, color: PdfColors.white, size: 11, align: pw.TextAlign.right),
                      pw.SizedBox(height: 2),
                      cellText('Class: ${exam.classroom} · ${exam.shift}', color: PdfColors.white, size: 9.5, align: pw.TextAlign.right),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _kv('Total Students', '${students.length} (${gradedResults.length} Graded)'),
              _kv('Class Average', '$classAvg%'),
              _kv('Top Score', '$highestScore%'),
              _kv('Pass Rate ($passMarkStr%+)', '$passRate% ($passedCount Passed)'),
              if (exam.assignedTeacher.isNotEmpty) _kv('Class Teacher', exam.assignedTeacher),
              _kv('Date', exam.date != null ? DateFormat('dd MMM yyyy').format(exam.date!) : DateFormat('dd MMM yyyy').format(DateTime.now())),
            ],
          ),
          pw.SizedBox(height: 10),
        ],
      ),
      build: (_) => [
        pw.Table(
          border: pw.TableBorder.all(color: _cellBorder, width: 0.6),
          columnWidths: colWidths,
          children: tableRows,
        ),
        pw.SizedBox(height: 24),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(width: 140, height: 1, color: PdfColors.grey500),
                pw.SizedBox(height: 4),
                pw.Text('Assigned Class Teacher', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(width: 140, height: 1, color: PdfColors.grey500),
                pw.SizedBox(height: 4),
                pw.Text('Examination Controller', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Container(width: 140, height: 1, color: PdfColors.grey500),
                pw.SizedBox(height: 4),
                pw.Text('Head Master / Principal', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

/// Generates and previews/prints a full class result gazette / master marks sheet.
Future<void> printClassResultGazette({
  required Exam exam,
  required List<ExamResult> results,
  required List<StudentModel> students,
  GradeScheme? scheme,
}) async {
  final bytes = await buildClassResultGazetteBytes(
    exam: exam,
    results: results,
    students: students,
    scheme: scheme,
  );
  await Printing.layoutPdf(onLayout: (_) => bytes);
}

/// Builds an Excel (.xlsx) workbook matching the Class Result Gazette layout
/// for [students] and [results].
List<int>? buildClassResultGazetteExcelBytes({
  required Exam exam,
  required List<ExamResult> results,
  required List<StudentModel> students,
  GradeScheme? scheme,
}) {
  final passMark = scheme?.passMark ?? 40;
  final resultsByStudent = {for (final r in results) r.studentId: r};
  final sortedStudents = List<StudentModel>.from(students)
    ..sort((a, b) {
      final ra = resultsByStudent[a.id];
      final rb = resultsByStudent[b.id];
      if (ra != null && rb != null) return rb.percentage.compareTo(ra.percentage);
      if (ra != null) return -1;
      if (rb != null) return 1;
      return a.fullName.compareTo(b.fullName);
    });

  final workbook = xl.Excel.createExcel();
  final sheet = workbook['Gazette'];
  workbook.setDefaultSheet('Gazette');
  for (final k in workbook.sheets.keys.toList()) {
    if (k != 'Gazette') workbook.delete(k);
  }

  final anySubjectInternal = exam.subjects.any((s) => exam.hasInternalFor(s));
  sheet.appendRow([
    xl.TextCellValue('Exam'),
    xl.TextCellValue(exam.name),
    xl.TextCellValue('Class'),
    xl.TextCellValue(exam.classroom),
    xl.TextCellValue('Shift'),
    xl.TextCellValue(exam.shift),
  ]);
  sheet.appendRow([
    xl.TextCellValue('Pass Mark (%)'),
    xl.DoubleCellValue(passMark),
    xl.TextCellValue('Students'),
    xl.IntCellValue(sortedStudents.length),
  ]);
  sheet.appendRow([xl.TextCellValue('')]);

  sheet.appendRow([
    xl.TextCellValue('#'),
    xl.TextCellValue('Student ID'),
    xl.TextCellValue('Student Name'),
    xl.TextCellValue('Shift'),
    for (final s in exam.subjects) xl.TextCellValue('${s.name} (${exam.subjectMaxTotal(s)})'),
    if (anySubjectInternal) xl.TextCellValue('Internal Total'),
    xl.TextCellValue('Total'),
    xl.TextCellValue('Max Total'),
    xl.TextCellValue('%'),
    xl.TextCellValue('Grade'),
    xl.TextCellValue('Status'),
  ]);

  final failStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#B91C1C'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#FEF2F2'),
  );
  final headerStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#1B3D2F'),
  );

  for (int i = 0; i < sortedStudents.length; i++) {
    final s = sortedStudents[i];
    final r = resultsByStudent[s.id];
    final marksMap = {for (final m in (r?.marks ?? const <ExamMark>[])) m.subject: m};
    final internalSum = r == null ? 0 : r.marks.fold<num>(0, (a, m) => a + m.internalTotal);
    final hasGraded = r != null && r.maxTotal > 0;
    final passed = GradeScheme.resultPassed(exam, r, passMark);
    final gradeTxt = !hasGraded ? '-' : (passed ? r.grade : (scheme?.failingGrade ?? 'F'));
    final statusTxt = !hasGraded ? 'PENDING' : (passed ? 'PASS' : 'FAIL');

    final rowValues = <xl.CellValue>[
      xl.IntCellValue(i + 1),
      xl.TextCellValue(s.admissionNumber),
      xl.TextCellValue(s.fullName),
      xl.TextCellValue(s.shift ?? exam.shift),
      for (final subj in exam.subjects)
        () {
          final mk = marksMap[subj.name];
          if (mk == null) return xl.TextCellValue('-');
          final earned = exam.hasInternalFor(subj) ? mk.combined : mk.score;
          return xl.DoubleCellValue(earned.toDouble());
        }(),
      if (anySubjectInternal)
        hasGraded ? xl.DoubleCellValue(internalSum.toDouble()) : xl.TextCellValue('-'),
      hasGraded ? xl.DoubleCellValue(r.total.toDouble()) : xl.TextCellValue('-'),
      hasGraded ? xl.IntCellValue(r.maxTotal.toInt()) : xl.TextCellValue('-'),
      hasGraded ? xl.DoubleCellValue(r.percentage.toDouble()) : xl.TextCellValue('-'),
      xl.TextCellValue(gradeTxt),
      xl.TextCellValue(statusTxt),
    ];
    final rowIndex = sheet.maxRows;
    sheet.appendRow(rowValues);
    for (int j = 0; j < exam.subjects.length; j++) {
      final subj = exam.subjects[j];
      final mk = marksMap[subj.name];
      if (mk == null) continue;
      final earned = exam.hasInternalFor(subj) ? mk.combined : mk.score;
      final maxS = exam.subjectMaxTotal(subj);
      final subjPass = subj.effectivePassMark(passMark);
      if (maxS > 0 && (earned / maxS) * 100 < subjPass) {
        sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 4 + j, rowIndex: rowIndex)).cellStyle = failStyle;
      }
    }
    if (hasGraded && !passed) {
      final gradeCol = 4 + exam.subjects.length + (anySubjectInternal ? 1 : 0) + 3;
      sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: gradeCol, rowIndex: rowIndex)).cellStyle = failStyle;
      sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: gradeCol + 1, rowIndex: rowIndex)).cellStyle = failStyle;
    }
  }

  for (int col = 0; col < 10 + exam.subjects.length; col++) {
    final c = sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3));
    if (c.value != null) c.cellStyle = headerStyle;
  }

  return workbook.encode();
}

/// One class/shift exam slice included in a consolidated multi-class Excel report.
class ConsolidatedExamEntry {
  const ConsolidatedExamEntry({
    required this.exam,
    required this.students,
    required this.results,
  });

  final Exam exam;
  final List<StudentModel> students;
  final List<ExamResult> results;
}

String _safeExcelSheetName(String raw, Set<String> used) {
  var cleaned = raw.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ').trim();
  if (cleaned.isEmpty) cleaned = 'Sheet';
  if (cleaned.length > 31) cleaned = cleaned.substring(0, 31).trim();
  var candidate = cleaned;
  int suffix = 2;
  while (used.contains(candidate.toLowerCase())) {
    final tag = ' ($suffix)';
    final maxBase = 31 - tag.length;
    candidate = '${cleaned.length > maxBase ? cleaned.substring(0, maxBase).trim() : cleaned}$tag';
    suffix++;
  }
  used.add(candidate.toLowerCase());
  return candidate;
}

/// Builds a consolidated multi-class Excel (.xlsx) workbook for an exam series
/// (e.g. Half-Yearly Exams across all classes), with:
/// - Sheet 1 (`Class Summary`): class-by-class totals, pass %, averages
/// - Sheet 2 (`All Results`): all students across all classes in one flat table
/// - Sheet 3..N (per-class tabs): subject-by-subject marks with failing marks in red
List<int>? buildConsolidatedExamExcelBytes({
  required String examGroupTitle,
  required List<ConsolidatedExamEntry> entries,
  String shiftFilter = 'All',
  String statusFilter = 'All',
  GradeScheme? scheme,
}) {
  if (entries.isEmpty) return null;
  final passMark = scheme?.passMark ?? 40;
  final failStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#B91C1C'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#FEF2F2'),
  );
  final passStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#15803D'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#F0FDF4'),
  );
  final headerStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#1B3D2F'),
  );
  final titleStyle = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.fromHexString('#1F2A44'),
  );

  final workbook = xl.Excel.createExcel();
  final usedSheetNames = <String>{'class summary', 'all results'};
  final summarySheet = workbook['Class Summary'];
  final allSheet = workbook['All Results'];
  workbook.setDefaultSheet('Class Summary');
  for (final k in workbook.sheets.keys.toList()) {
    if (k != 'Class Summary' && k != 'All Results') workbook.delete(k);
  }

  void styleHeaderRow(xl.Sheet sh, int rowIdx, int colCount) {
    for (int c = 0; c < colCount; c++) {
      sh.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx)).cellStyle = headerStyle;
    }
  }

  // ---- Sheet 1: Class Summary ----
  summarySheet.appendRow([
    xl.TextCellValue('ANAS BIN MALIK MADRASA · CONSOLIDATED EXAM REPORT'),
  ]);
  summarySheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = titleStyle;
  summarySheet.appendRow([
    xl.TextCellValue('Exam Series'),
    xl.TextCellValue(examGroupTitle),
    xl.TextCellValue('Shift Filter'),
    xl.TextCellValue(shiftFilter),
    xl.TextCellValue('Status Filter'),
    xl.TextCellValue(statusFilter),
    xl.TextCellValue('Default Pass %'),
    xl.DoubleCellValue(passMark),
  ]);
  summarySheet.appendRow([xl.TextCellValue('')]);
  summarySheet.appendRow([
    xl.TextCellValue('Class'),
    xl.TextCellValue('Shift'),
    xl.TextCellValue('Exam Title'),
    xl.TextCellValue('Teacher'),
    xl.TextCellValue('Total Students'),
    xl.TextCellValue('Graded'),
    xl.TextCellValue('Passed'),
    xl.TextCellValue('Failed'),
    xl.TextCellValue('Pending'),
    xl.TextCellValue('Pass Rate (%)'),
    xl.TextCellValue('Class Avg (%)'),
    xl.TextCellValue('Top Score (%)'),
  ]);
  styleHeaderRow(summarySheet, 3, 12);

  // ---- Sheet 2: All Results ----
  allSheet.appendRow([
    xl.TextCellValue('ANAS BIN MALIK MADRASA · $examGroupTitle ($shiftFilter)'),
  ]);
  allSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = titleStyle;
  allSheet.appendRow([xl.TextCellValue('')]);
  allSheet.appendRow([
    xl.TextCellValue('#'),
    xl.TextCellValue('Class'),
    xl.TextCellValue('Shift'),
    xl.TextCellValue('Student ID'),
    xl.TextCellValue('Student Name'),
    xl.TextCellValue('Total'),
    xl.TextCellValue('Max Total'),
    xl.TextCellValue('%'),
    xl.TextCellValue('Grade'),
    xl.TextCellValue('Status'),
    xl.TextCellValue('Failed Subjects'),
    xl.TextCellValue('Subject Breakdown'),
  ]);
  styleHeaderRow(allSheet, 2, 12);

  final sortedEntries = List<ConsolidatedExamEntry>.from(entries)
    ..sort((a, b) {
      final clsCmp = a.exam.classroom.compareTo(b.exam.classroom);
      if (clsCmp != 0) return clsCmp;
      return a.exam.shift.compareTo(b.exam.shift);
    });

  int totalStudentsAll = 0, totalGradedAll = 0, totalPassedAll = 0, totalFailedAll = 0;
  int allStudentRowNum = 1;

  for (final entry in sortedEntries) {
    final exam = entry.exam;
    final resultsByStudent = {for (final r in entry.results) r.studentId: r};

    final filteredStudents = entry.students.where((s) {
      final r = resultsByStudent[s.id];
      final hasGraded = r != null && r.maxTotal > 0;
      if (statusFilter == 'Passed') return hasGraded && GradeScheme.resultPassed(exam, r, passMark);
      if (statusFilter == 'Failed') return hasGraded && !GradeScheme.resultPassed(exam, r, passMark);
      return true;
    }).toList()
      ..sort((a, b) {
        final ra = resultsByStudent[a.id];
        final rb = resultsByStudent[b.id];
        if (ra != null && rb != null) return rb.percentage.compareTo(ra.percentage);
        if (ra != null) return -1;
        if (rb != null) return 1;
        return a.fullName.compareTo(b.fullName);
      });

    final graded = [
      for (final s in filteredStudents)
        if (resultsByStudent[s.id] != null && resultsByStudent[s.id]!.maxTotal > 0) resultsByStudent[s.id]!,
    ];
    final passedCnt = graded.where((r) => GradeScheme.resultPassed(exam, r, passMark)).length;
    final failedCnt = graded.length - passedCnt;
    final pendingCnt = filteredStudents.length - graded.length;
    final avgPct = graded.isEmpty
        ? 0.0
        : (graded.fold<double>(0, (s, r) => s + r.percentage) / graded.length);
    final topPct = graded.isEmpty
        ? 0.0
        : graded.map((r) => r.percentage.toDouble()).reduce((a, b) => a > b ? a : b);
    final passRate = graded.isEmpty ? 0.0 : (passedCnt / graded.length) * 100.0;

    totalStudentsAll += filteredStudents.length;
    totalGradedAll += graded.length;
    totalPassedAll += passedCnt;
    totalFailedAll += failedCnt;

    final sumRowIdx = summarySheet.maxRows;
    summarySheet.appendRow([
      xl.TextCellValue(exam.classroom),
      xl.TextCellValue(exam.shift),
      xl.TextCellValue(exam.name),
      xl.TextCellValue(exam.assignedTeacher.isNotEmpty ? exam.assignedTeacher : '-'),
      xl.IntCellValue(filteredStudents.length),
      xl.IntCellValue(graded.length),
      xl.IntCellValue(passedCnt),
      xl.IntCellValue(failedCnt),
      xl.IntCellValue(pendingCnt),
      xl.DoubleCellValue(double.parse(passRate.toStringAsFixed(1))),
      xl.DoubleCellValue(double.parse(avgPct.toStringAsFixed(1))),
      xl.DoubleCellValue(double.parse(topPct.toStringAsFixed(1))),
    ]);
    if (failedCnt > 0) {
      summarySheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: sumRowIdx)).cellStyle = failStyle;
    }

    // Per-class sheet
    final rawTab = '${exam.classroom} ${exam.shift}'.trim();
    final tabName = _safeExcelSheetName(rawTab, usedSheetNames);
    final clsSheet = workbook[tabName];
    final anyInternal = exam.subjects.any((s) => exam.hasInternalFor(s));

    clsSheet.appendRow([
      xl.TextCellValue('Exam'),
      xl.TextCellValue(exam.name),
      xl.TextCellValue('Class'),
      xl.TextCellValue(exam.classroom),
      xl.TextCellValue('Shift'),
      xl.TextCellValue(exam.shift),
      xl.TextCellValue('Pass Mark (%)'),
      xl.DoubleCellValue(passMark),
    ]);
    clsSheet.appendRow([xl.TextCellValue('')]);
    final clsHeaders = <xl.CellValue>[
      xl.TextCellValue('#'),
      xl.TextCellValue('Student ID'),
      xl.TextCellValue('Student Name'),
      xl.TextCellValue('Shift'),
      for (final s in exam.subjects)
        xl.TextCellValue(
          '${s.name} (${exam.subjectMaxTotal(s)}${s.passMark != null ? ' · >=${s.passMark! % 1 == 0 ? s.passMark!.toInt() : s.passMark}%' : ''})',
        ),
      if (anyInternal) xl.TextCellValue('Internal Total'),
      xl.TextCellValue('Total'),
      xl.TextCellValue('Max Total'),
      xl.TextCellValue('%'),
      xl.TextCellValue('Grade'),
      xl.TextCellValue('Status'),
    ];
    final clsHeaderIdx = clsSheet.maxRows;
    clsSheet.appendRow(clsHeaders);
    styleHeaderRow(clsSheet, clsHeaderIdx, clsHeaders.length);

    for (int i = 0; i < filteredStudents.length; i++) {
      final s = filteredStudents[i];
      final r = resultsByStudent[s.id];
      final marksMap = {for (final m in (r?.marks ?? const <ExamMark>[])) m.subject: m};
      final internalSum = r == null ? 0 : r.marks.fold<num>(0, (a, m) => a + m.internalTotal);
      final hasGraded = r != null && r.maxTotal > 0;
      final passed = GradeScheme.resultPassed(exam, r, passMark);
      final gradeTxt = !hasGraded ? '-' : (passed ? r.grade : (scheme?.failingGrade ?? 'F'));
      final statusTxt = !hasGraded ? 'PENDING' : (passed ? 'PASS' : 'FAIL');

      final failedSubjs = <String>[];
      final subjSummaryParts = <String>[];

      final clsRowValues = <xl.CellValue>[
        xl.IntCellValue(i + 1),
        xl.TextCellValue(s.admissionNumber),
        xl.TextCellValue(s.fullName),
        xl.TextCellValue(s.shift ?? exam.shift),
        for (final subj in exam.subjects)
          () {
            final mk = marksMap[subj.name];
            if (mk == null) {
              if (hasGraded) failedSubjs.add('${subj.name} (ABS)');
              subjSummaryParts.add('${subj.name}: -');
              return xl.TextCellValue('-');
            }
            final earned = exam.hasInternalFor(subj) ? mk.combined : mk.score;
            final maxS = exam.subjectMaxTotal(subj);
            final subjPass = subj.effectivePassMark(passMark);
            final earnedStr = earned % 1 == 0 ? '${earned.toInt()}' : '$earned';
            subjSummaryParts.add('${subj.name}: $earnedStr/$maxS');
            if (maxS > 0 && (earned / maxS) * 100 < subjPass) {
              failedSubjs.add('${subj.name} ($earnedStr/$maxS)');
            }
            return xl.DoubleCellValue(earned.toDouble());
          }(),
        if (anyInternal)
          hasGraded ? xl.DoubleCellValue(internalSum.toDouble()) : xl.TextCellValue('-'),
        hasGraded ? xl.DoubleCellValue(r.total.toDouble()) : xl.TextCellValue('-'),
        hasGraded ? xl.IntCellValue(r.maxTotal.toInt()) : xl.TextCellValue('-'),
        hasGraded ? xl.DoubleCellValue(r.percentage.toDouble()) : xl.TextCellValue('-'),
        xl.TextCellValue(gradeTxt),
        xl.TextCellValue(statusTxt),
      ];

      final clsRowIdx = clsSheet.maxRows;
      clsSheet.appendRow(clsRowValues);
      for (int j = 0; j < exam.subjects.length; j++) {
        final subj = exam.subjects[j];
        final mk = marksMap[subj.name];
        if (mk == null) continue;
        final earned = exam.hasInternalFor(subj) ? mk.combined : mk.score;
        final maxS = exam.subjectMaxTotal(subj);
        final subjPass = subj.effectivePassMark(passMark);
        if (maxS > 0 && (earned / maxS) * 100 < subjPass) {
          clsSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 4 + j, rowIndex: clsRowIdx)).cellStyle = failStyle;
        }
      }
      final clsGradeCol = 4 + exam.subjects.length + (anyInternal ? 1 : 0) + 3;
      if (hasGraded && !passed) {
        clsSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: clsGradeCol, rowIndex: clsRowIdx)).cellStyle = failStyle;
        clsSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: clsGradeCol + 1, rowIndex: clsRowIdx)).cellStyle = failStyle;
      } else if (hasGraded && passed) {
        clsSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: clsGradeCol + 1, rowIndex: clsRowIdx)).cellStyle = passStyle;
      }

      // Append to flat All Results sheet
      final flatRowIdx = allSheet.maxRows;
      allSheet.appendRow([
        xl.IntCellValue(allStudentRowNum++),
        xl.TextCellValue(exam.classroom),
        xl.TextCellValue(s.shift ?? exam.shift),
        xl.TextCellValue(s.admissionNumber),
        xl.TextCellValue(s.fullName),
        hasGraded ? xl.DoubleCellValue(r.total.toDouble()) : xl.TextCellValue('-'),
        hasGraded ? xl.IntCellValue(r.maxTotal.toInt()) : xl.TextCellValue('-'),
        hasGraded ? xl.DoubleCellValue(r.percentage.toDouble()) : xl.TextCellValue('-'),
        xl.TextCellValue(gradeTxt),
        xl.TextCellValue(statusTxt),
        xl.TextCellValue(failedSubjs.isEmpty ? '-' : failedSubjs.join(', ')),
        xl.TextCellValue(subjSummaryParts.join(' | ')),
      ]);
      if (hasGraded && !passed) {
        allSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: flatRowIdx)).cellStyle = failStyle;
        allSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: flatRowIdx)).cellStyle = failStyle;
        if (failedSubjs.isNotEmpty) {
          allSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: flatRowIdx)).cellStyle = failStyle;
        }
      } else if (hasGraded && passed) {
        allSheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: flatRowIdx)).cellStyle = passStyle;
      }
    }
  }

  // Totals row at bottom of Class Summary
  final grandPassRate = totalGradedAll > 0 ? (totalPassedAll / totalGradedAll) * 100.0 : 0.0;
  summarySheet.appendRow([
    xl.TextCellValue('TOTAL (${sortedEntries.length} Classes)'),
    xl.TextCellValue(shiftFilter),
    xl.TextCellValue(examGroupTitle),
    xl.TextCellValue(''),
    xl.IntCellValue(totalStudentsAll),
    xl.IntCellValue(totalGradedAll),
    xl.IntCellValue(totalPassedAll),
    xl.IntCellValue(totalFailedAll),
    xl.IntCellValue(totalStudentsAll - totalGradedAll),
    xl.DoubleCellValue(double.parse(grandPassRate.toStringAsFixed(1))),
    xl.TextCellValue('-'),
    xl.TextCellValue('-'),
  ]);

  return workbook.encode();
}

pw.Widget _kv(String k, String v) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(k, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
        pw.Text(v, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
      ],
    );

