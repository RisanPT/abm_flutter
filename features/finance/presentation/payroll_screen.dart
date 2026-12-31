import 'dart:io';

import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/utils/web_download.dart';
import 'package:abm_madrasa/features/finance/data/finance_repository.dart';
import 'package:abm_madrasa/features/finance/domain/payroll_models.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

final _payrollProvider = FutureProvider.autoDispose
    .family<PayrollPreview, ({String month, num deduction, bool autoDeduct, String instituteId, String shift})>((ref, args) async {
  return ref.watch(madrassaFinanceRepositoryProvider).getSalaryPreview(
        month: args.month,
        instituteId: args.instituteId,
        deductionPerClass: args.deduction,
        autoDeduct: args.autoDeduct,
        shift: args.shift == 'All' ? null : args.shift,
      );
});

String _money(num v) => sar(v);

class PayrollScreen extends ConsumerStatefulWidget {
  const PayrollScreen({super.key});

  @override
  ConsumerState<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends ConsumerState<PayrollScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  final _deductionCtrl = TextEditingController(text: '0');
  num _deduction = 0;
  bool _isAutoCalculate = true; // Auto calculate pro-rata deduction by default
  String _selectedShift = 'All'; // 'All', 'Shift-1', 'Shift-2'
  bool _exporting = false;

  String get _monthStr => DateFormat('yyyy-MM').format(_month);

  @override
  void dispose() {
    _deductionCtrl.dispose();
    super.dispose();
  }

  void _applyDeduction() {
    setState(() => _deduction = num.tryParse(_deductionCtrl.text.trim()) ?? 0);
  }

  ({String month, num deduction, bool autoDeduct, String instituteId, String shift}) get _args => (
        month: _monthStr,
        deduction: _isAutoCalculate ? 0 : _deduction,
        autoDeduct: _isAutoCalculate,
        instituteId: ref.read(selectedInstituteProvider).id,
        shift: _selectedShift,
      );

  Future<void> _pay(PayrollRow row) async {
    final messenger = ScaffoldMessenger.of(context);
    String shiftInfo = '';
    if (row.isDualShift && row.shiftsBreakdown.isNotEmpty) {
      final details = row.shiftsBreakdown
          .map((s) => '• ${s.shift}: ${_money(s.net)} (Gross ${_money(s.gross)}, ${s.attended}/${s.expected} classes)')
          .join('\n');
      shiftInfo = '\n\nShift Breakdown:\n$details';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
        title: Text('Confirm salary', style: AbmType.section),
        content: Text(
          'Pay ${_money(row.net)} to ${row.teacherName} for ${DateFormat('MMMM yyyy').format(_month)}?'
          '${row.missed > 0 ? '\n\n(${row.attended}/${row.expected} total classes attended · ${_money(row.deduction)} deducted for ${row.missed} missed${_isAutoCalculate ? ' [Auto Pro-rata]' : ''}.)' : '\n\nFull attendance — full salary.'}'
          '$shiftInfo',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
          AbmButton(label: 'Pay & post to accounts', onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(madrassaFinanceRepositoryProvider).processSalary(
            teacherId: row.teacherId,
            month: _monthStr,
            deductionPerClass: _isAutoCalculate ? 0 : _deduction,
            autoDeduct: _isAutoCalculate,
          );
      ref.invalidate(_payrollProvider);
      messenger.showSnackBar(SnackBar(
        content: Text('Paid ${_money(row.net)} to ${row.teacherName}'),
        backgroundColor: AbmTokens.success,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(friendlyErrorMessage(e)),
        backgroundColor: AbmTokens.danger,
      ));
    }
  }

  // ── Excel export ────────────────────────────────────────────────────────────
  // Exports the payroll exactly as shown (selected month + shift filter + the
  // same deduction mode) as a 3-sheet workbook: Summary (branding, meta and
  // overview totals), Payroll (one clean row per teacher with Attendance % plus
  // Paid/Pending subtotals) and By Shift (per-shift breakdown). The data sheets
  // are contiguous tables with money formatted as numbers, so the office can
  // archive, sort/filter and cross-verify each month's salary run.
  Future<void> _exportExcel() async {
    final messenger = ScaffoldMessenger.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final origin = (box != null && box.hasSize)
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);

    setState(() => _exporting = true);
    try {
      final args = _args;
      final existing = ref.read(_payrollProvider(args));
      final PayrollPreview p =
          existing.hasValue ? existing.value! : await ref.read(_payrollProvider(args).future);

      if (p.rows.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('Nothing to export — no teachers for this month.')));
        return;
      }

      final institute = ref.read(selectedInstituteProvider);
      final instituteName = institute.name.trim().isNotEmpty
          ? institute.name.trim().toUpperCase()
          : 'ANAS BIN MALIK MADRASA';
      final monthLabel = DateFormat('MMMM yyyy').format(_month);
      final shiftLabel = _selectedShift == 'All' ? 'All Shifts' : _selectedShift;
      final modeLabel = _isAutoCalculate
          ? 'Auto pro-rata per missed class'
          : 'Manual: ${_money(_deduction)} per missed class';
      final generatedAt = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

      // Shared styles ---------------------------------------------------------
      final titleStyle = CellStyle(
        bold: true,
        fontSize: 14,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final subTitleStyle = CellStyle(
        bold: true,
        fontSize: 11,
        fontColorHex: ExcelColor.fromHexString('#1F2937'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final metaLabelStyle = CellStyle(
        bold: true,
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#4B5563'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final metaValueStyle = CellStyle(
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#1F2937'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final sectionStyle = CellStyle(
        bold: true,
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        backgroundColorHex: ExcelColor.fromHexString('#1B3D2F'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final headerStyle = CellStyle(
        bold: true,
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        backgroundColorHex: ExcelColor.fromHexString('#1B3D2F'),
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final centerStyle = CellStyle(horizontalAlign: HorizontalAlign.Center, verticalAlign: VerticalAlign.Center);
      final leftStyle = CellStyle(horizontalAlign: HorizontalAlign.Left, verticalAlign: VerticalAlign.Center);
      final intStyle = CellStyle(horizontalAlign: HorizontalAlign.Right, verticalAlign: VerticalAlign.Center);
      final moneyStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.standard_4,
      );
      final pctStyle = CellStyle(
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.standard_9,
      );
      final metricMoneyStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.standard_4,
      );
      final subtotalLabelStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1F2937'),
        backgroundColorHex: ExcelColor.fromHexString('#F3F4F6'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final subtotalStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1F2937'),
        backgroundColorHex: ExcelColor.fromHexString('#F3F4F6'),
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.standard_4,
      );
      final totalLabelStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        backgroundColorHex: ExcelColor.fromHexString('#EDF3EF'),
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );
      final totalStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        backgroundColorHex: ExcelColor.fromHexString('#EDF3EF'),
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
        numberFormat: NumFormat.standard_4,
      );

      CellIndex at(int c, int r) => CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);
      double pct(int attended, int expected) => expected <= 0 ? 0 : attended / expected;

      // Aggregates ------------------------------------------------------------
      final paidRows = p.rows.where((r) => r.alreadyPaid).toList();
      final pendingRows = p.rows.where((r) => !r.alreadyPaid).toList();
      num sumBy(List<PayrollRow> rs, num Function(PayrollRow) f) =>
          rs.fold<num>(0, (a, r) => a + f(r));
      final num avgNet = p.rows.isEmpty ? 0 : p.netTotal / p.rows.length;
      final fullyAttendedCount = p.rows.where((r) => r.fullyAttended).length;
      final totalMissed = p.rows.fold<int>(0, (a, r) => a + r.missed);

      final excel = Excel.createExcel();

      // ===================== Sheet 1 · Summary =============================
      final summary = excel['Summary'];
      summary.setColumnWidth(0, 26.0);
      summary.setColumnWidth(1, 4.0);
      summary.setColumnWidth(2, 22.0);
      var sr = 0;
      summary.merge(at(0, sr), at(2, sr), customValue: TextCellValue(instituteName));
      summary.cell(at(0, sr)).cellStyle = titleStyle;
      sr++;
      summary.merge(at(0, sr), at(2, sr), customValue: TextCellValue('PAYROLL STATEMENT'));
      summary.cell(at(0, sr)).cellStyle = subTitleStyle;
      sr += 2;
      void meta(String k, String v) {
        summary.cell(at(0, sr))
          ..value = TextCellValue(k)
          ..cellStyle = metaLabelStyle;
        summary.cell(at(2, sr))
          ..value = TextCellValue(v)
          ..cellStyle = metaValueStyle;
        sr++;
      }

      meta('Month', monthLabel);
      meta('Shift filter', shiftLabel);
      meta('Deduction mode', modeLabel);
      meta('Generated', generatedAt);
      sr++;
      summary.merge(at(0, sr), at(2, sr), customValue: TextCellValue('OVERVIEW'));
      summary.cell(at(0, sr)).cellStyle = sectionStyle;
      sr++;
      void metricInt(String k, int v) {
        summary.cell(at(0, sr))
          ..value = TextCellValue(k)
          ..cellStyle = metaLabelStyle;
        summary.cell(at(2, sr))
          ..value = IntCellValue(v)
          ..cellStyle = intStyle;
        sr++;
      }

      void metricMoney(String k, num v) {
        summary.cell(at(0, sr))
          ..value = TextCellValue(k)
          ..cellStyle = metaLabelStyle;
        summary.cell(at(2, sr))
          ..value = DoubleCellValue(v.toDouble())
          ..cellStyle = metricMoneyStyle;
        sr++;
      }

      metricInt('Total staff', p.rows.length);
      metricInt('Fully attended', fullyAttendedCount);
      metricInt('Total missed classes', totalMissed);
      metricInt('Paid', paidRows.length);
      metricInt('Pending', pendingRows.length);
      sr++;
      metricMoney('Gross total (SAR)', p.grossTotal);
      metricMoney('Deduction total (SAR)', p.deductionTotal);
      metricMoney('Net total (SAR)', p.netTotal);
      metricMoney('Average net (SAR)', avgNet);
      sr++;
      metricMoney('Net payable — Paid (SAR)', sumBy(paidRows, (r) => r.net));
      metricMoney('Net payable — Pending (SAR)', sumBy(pendingRows, (r) => r.net));

      // ===================== Sheet 2 · Payroll (detail) ====================
      final detail = excel['Payroll'];
      const headers = [
        'Employee ID', 'Teacher Name', 'Shift', 'Basis', 'Expected', 'Attended',
        'Missed', 'On Leave', 'Present Days', 'Attendance %', 'Gross (SAR)',
        'Deduction (SAR)', 'Net (SAR)', 'Status',
      ];
      final widths = [16.0, 30.0, 18.0, 12.0, 11.0, 11.0, 10.0, 11.0, 13.0, 13.0, 15.0, 16.0, 15.0, 12.0];
      for (var c = 0; c < widths.length; c++) {
        detail.setColumnWidth(c, widths[c]);
      }
      for (var c = 0; c < headers.length; c++) {
        detail.cell(at(c, 0))
          ..value = TextCellValue(headers[c])
          ..cellStyle = headerStyle;
      }
      var dr = 1;
      for (final r in p.rows) {
        final isCheckin = r.basis == 'checkin';
        void put(int c, CellValue v, CellStyle style) {
          detail.cell(at(c, dr))
            ..value = v
            ..cellStyle = style;
        }

        put(0, TextCellValue(r.employeeId.isEmpty ? '—' : r.employeeId), centerStyle);
        put(1, TextCellValue(r.teacherName), leftStyle);
        put(2, TextCellValue(r.shifts.isEmpty ? '—' : r.shifts.join(', ')), centerStyle);
        put(3, TextCellValue(isCheckin ? 'Check-in' : 'Classes'), centerStyle);
        put(4, isCheckin ? TextCellValue('—') : IntCellValue(r.expected), centerStyle);
        put(5, isCheckin ? TextCellValue('—') : IntCellValue(r.attended), centerStyle);
        put(6, isCheckin ? TextCellValue('—') : IntCellValue(r.missed), centerStyle);
        put(7, isCheckin ? TextCellValue('—') : IntCellValue(r.onLeave), centerStyle);
        put(8, isCheckin ? IntCellValue(r.presentDays ?? 0) : TextCellValue('—'), centerStyle);
        put(9, (isCheckin || r.expected <= 0) ? TextCellValue('—') : DoubleCellValue(pct(r.attended, r.expected)), pctStyle);
        put(10, DoubleCellValue(r.gross.toDouble()), moneyStyle);
        put(11, DoubleCellValue(r.deduction.toDouble()), moneyStyle);
        put(12, DoubleCellValue(r.net.toDouble()), moneyStyle);
        put(13, TextCellValue(r.alreadyPaid ? 'Paid' : 'Pending'), centerStyle);
        dr++;
      }

      dr++; // blank separator so Excel filter/sort excludes the totals block
      void sumRow(String label, List<PayrollRow> rs, CellStyle labelStyle, CellStyle valStyle) {
        detail.merge(at(0, dr), at(9, dr), customValue: TextCellValue('$label (${rs.length})'));
        detail.cell(at(0, dr)).cellStyle = labelStyle;
        detail.cell(at(10, dr))
          ..value = DoubleCellValue(sumBy(rs, (r) => r.gross).toDouble())
          ..cellStyle = valStyle;
        detail.cell(at(11, dr))
          ..value = DoubleCellValue(sumBy(rs, (r) => r.deduction).toDouble())
          ..cellStyle = valStyle;
        detail.cell(at(12, dr))
          ..value = DoubleCellValue(sumBy(rs, (r) => r.net).toDouble())
          ..cellStyle = valStyle;
        detail.cell(at(13, dr))
          ..value = TextCellValue('')
          ..cellStyle = valStyle;
        dr++;
      }

      sumRow('Subtotal — Paid', paidRows, subtotalLabelStyle, subtotalStyle);
      sumRow('Subtotal — Pending', pendingRows, subtotalLabelStyle, subtotalStyle);
      detail.merge(at(0, dr), at(9, dr), customValue: TextCellValue('TOTALS (${p.rows.length})'));
      detail.cell(at(0, dr)).cellStyle = totalLabelStyle;
      detail.cell(at(10, dr))
        ..value = DoubleCellValue(p.grossTotal.toDouble())
        ..cellStyle = totalStyle;
      detail.cell(at(11, dr))
        ..value = DoubleCellValue(p.deductionTotal.toDouble())
        ..cellStyle = totalStyle;
      detail.cell(at(12, dr))
        ..value = DoubleCellValue(p.netTotal.toDouble())
        ..cellStyle = totalStyle;
      detail.cell(at(13, dr))
        ..value = TextCellValue('')
        ..cellStyle = totalStyle;

      // ===================== Sheet 3 · By Shift ============================
      final byShift = excel['By Shift'];
      const shiftHeaders = [
        'Teacher Name', 'Employee ID', 'Shift', 'Expected', 'Attended',
        'Missed', 'On Leave', 'Gross (SAR)', 'Deduction (SAR)', 'Net (SAR)',
      ];
      final shiftWidths = [30.0, 16.0, 18.0, 11.0, 11.0, 10.0, 11.0, 15.0, 16.0, 15.0];
      for (var c = 0; c < shiftWidths.length; c++) {
        byShift.setColumnWidth(c, shiftWidths[c]);
      }
      for (var c = 0; c < shiftHeaders.length; c++) {
        byShift.cell(at(c, 0))
          ..value = TextCellValue(shiftHeaders[c])
          ..cellStyle = headerStyle;
      }
      var br = 1;
      num sgGross = 0, sgDed = 0, sgNet = 0;
      void shiftLine(PayrollRow r, String shift, CellValue exp, CellValue att,
          CellValue mis, CellValue lv, num gross, num ded, num net) {
        byShift.cell(at(0, br))
          ..value = TextCellValue(r.teacherName)
          ..cellStyle = leftStyle;
        byShift.cell(at(1, br))
          ..value = TextCellValue(r.employeeId.isEmpty ? '—' : r.employeeId)
          ..cellStyle = centerStyle;
        byShift.cell(at(2, br))
          ..value = TextCellValue(shift)
          ..cellStyle = centerStyle;
        byShift.cell(at(3, br))
          ..value = exp
          ..cellStyle = centerStyle;
        byShift.cell(at(4, br))
          ..value = att
          ..cellStyle = centerStyle;
        byShift.cell(at(5, br))
          ..value = mis
          ..cellStyle = centerStyle;
        byShift.cell(at(6, br))
          ..value = lv
          ..cellStyle = centerStyle;
        byShift.cell(at(7, br))
          ..value = DoubleCellValue(gross.toDouble())
          ..cellStyle = moneyStyle;
        byShift.cell(at(8, br))
          ..value = DoubleCellValue(ded.toDouble())
          ..cellStyle = moneyStyle;
        byShift.cell(at(9, br))
          ..value = DoubleCellValue(net.toDouble())
          ..cellStyle = moneyStyle;
        sgGross += gross;
        sgDed += ded;
        sgNet += net;
        br++;
      }

      for (final r in p.rows) {
        final isCheckin = r.basis == 'checkin';
        if (r.shiftsBreakdown.isNotEmpty) {
          for (final s in r.shiftsBreakdown) {
            shiftLine(r, s.shift.isEmpty ? '—' : s.shift, IntCellValue(s.expected),
                IntCellValue(s.attended), IntCellValue(s.missed), IntCellValue(s.onLeave),
                s.gross, s.deduction, s.net);
          }
        } else {
          shiftLine(
            r,
            r.shifts.isEmpty ? (isCheckin ? 'Check-in' : '—') : r.shifts.join(', '),
            isCheckin ? TextCellValue('—') : IntCellValue(r.expected),
            isCheckin ? TextCellValue('—') : IntCellValue(r.attended),
            isCheckin ? TextCellValue('—') : IntCellValue(r.missed),
            isCheckin ? TextCellValue('—') : IntCellValue(r.onLeave),
            r.gross,
            r.deduction,
            r.net,
          );
        }
      }
      br++;
      byShift.merge(at(0, br), at(6, br), customValue: TextCellValue('TOTALS'));
      byShift.cell(at(0, br)).cellStyle = totalLabelStyle;
      byShift.cell(at(7, br))
        ..value = DoubleCellValue(sgGross.toDouble())
        ..cellStyle = totalStyle;
      byShift.cell(at(8, br))
        ..value = DoubleCellValue(sgDed.toDouble())
        ..cellStyle = totalStyle;
      byShift.cell(at(9, br))
        ..value = DoubleCellValue(sgNet.toDouble())
        ..cellStyle = totalStyle;

      // Drop the auto-created default sheet and open the workbook on Summary.
      final defName = excel.getDefaultSheet();
      if (defName != null && defName != 'Summary' && defName != 'Payroll' && defName != 'By Shift') {
        excel.delete(defName);
      }
      excel.setDefaultSheet('Summary');

      final bytes = excel.encode();
      if (bytes == null) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not build the Excel file.')));
        return;
      }
      final safeShift = _selectedShift == 'All' ? 'all' : _selectedShift.toLowerCase().replaceAll('-', '');
      final fname = 'payroll_${_monthStr}_$safeShift.xlsx';
      const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

      if (kIsWeb) {
        triggerBrowserDownload(bytes, fname, mime);
        messenger.showSnackBar(SnackBar(content: Text('Downloaded $fname')));
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fname');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: mime, name: fname)],
          text: 'Payroll — $monthLabel ($shiftLabel)',
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed to export Excel: ${friendlyErrorMessage(e)}')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // ── PDF export ─────────────────────────────────────────────────────────────
  Future<void> _exportPdf() async {
    final messenger = ScaffoldMessenger.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final origin = (box != null && box.hasSize)
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);

    setState(() => _exporting = true);
    try {
      final args = _args;
      final existing = ref.read(_payrollProvider(args));
      final PayrollPreview p =
          existing.hasValue ? existing.value! : await ref.read(_payrollProvider(args).future);

      if (p.rows.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('Nothing to export — no staff for this month.')));
        return;
      }

      final institute = ref.read(selectedInstituteProvider);
      final instituteName = institute.name.trim().isNotEmpty
          ? institute.name.trim().toUpperCase()
          : 'ANAS BIN MALIK MADRASA';
      final monthLabel = DateFormat('MMMM yyyy').format(_month);
      final shiftLabel = _selectedShift == 'All' ? 'All Shifts' : _selectedShift;
      final modeLabel = _isAutoCalculate
          ? 'Auto pro-rata per missed class'
          : 'Manual: ${_money(_deduction)} per missed class';
      final generatedAt = DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.now());

      pw.Font? arReg;
      pw.Font? arBold;
      try {
        arReg = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
        arBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
      } catch (_) {}

      const navy = PdfColor.fromInt(0xFF1B3D2F);
      const borderCol = PdfColor.fromInt(0xFFD5D8DD);
      final doc = pw.Document();

      pw.Widget th(String t, {pw.Alignment align = pw.Alignment.center}) => pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            alignment: align,
            child: pw.Text(
              t,
              style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
            ),
          );
      pw.Widget td(String t, {pw.Alignment align = pw.Alignment.center, bool bold = false, PdfColor? color}) =>
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
            alignment: align,
            child: pw.Text(
              t,
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: color ?? PdfColors.black,
              ),
            ),
          );

      final tableRows = <pw.TableRow>[
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: navy),
          children: [
            th('Emp ID'),
            th('Staff Name', align: pw.Alignment.centerLeft),
            th('Shift'),
            th('Basis'),
            th('Exp'),
            th('Att'),
            th('Miss'),
            th('Leave'),
            th('Days'),
            th('Gross', align: pw.Alignment.centerRight),
            th('Ded.', align: pw.Alignment.centerRight),
            th('Net (SAR)', align: pw.Alignment.centerRight),
            th('Status'),
          ],
        ),
        for (int i = 0; i < p.rows.length; i++)
          () {
            final r = p.rows[i];
            final isCheckin = r.basis == 'checkin';
            return pw.TableRow(
              decoration: i.isOdd ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)) : null,
              children: [
                td(r.employeeId.isEmpty ? '-' : r.employeeId),
                td(r.teacherName, align: pw.Alignment.centerLeft, bold: true),
                td(r.shifts.isEmpty ? '-' : r.shifts.join(', ')),
                td(isCheckin ? 'Check-in' : 'Classes'),
                td(isCheckin ? '-' : '${r.expected}'),
                td(isCheckin ? '-' : '${r.attended}'),
                td(isCheckin ? '-' : '${r.missed}',
                    color: (!isCheckin && r.missed > 0) ? const PdfColor.fromInt(0xFFC53030) : null),
                td(isCheckin ? '-' : '${r.onLeave}'),
                td(isCheckin ? '${r.presentDays ?? 0}' : '-'),
                td(_money(r.gross), align: pw.Alignment.centerRight),
                td(_money(r.deduction),
                    align: pw.Alignment.centerRight,
                    color: r.deduction > 0 ? const PdfColor.fromInt(0xFFC53030) : null),
                td(_money(r.net), align: pw.Alignment.centerRight, bold: true),
                td(r.alreadyPaid ? 'Paid' : 'Pending',
                    bold: true,
                    color: r.alreadyPaid ? const PdfColor.fromInt(0xFF2F855A) : const PdfColor.fromInt(0xFFB45309)),
              ],
            );
          }(),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFEDF3EF)),
          children: [
            td('TOTAL', bold: true),
            td('${p.rows.length} Staff', align: pw.Alignment.centerLeft, bold: true),
            td(''),
            td(''),
            td(''),
            td(''),
            td(''),
            td(''),
            td(''),
            td(_money(p.grossTotal), align: pw.Alignment.centerRight, bold: true),
            td(_money(p.deductionTotal), align: pw.Alignment.centerRight, bold: true),
            td(_money(p.netTotal), align: pw.Alignment.centerRight, bold: true),
            td(''),
          ],
        ),
      ];

      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          theme: (arReg != null && arBold != null)
              ? pw.ThemeData.withFont(fontFallback: [arReg, arBold])
              : null,
          margin: const pw.EdgeInsets.all(22),
          header: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: const pw.BoxDecoration(color: navy),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(instituteName,
                            style: pw.TextStyle(color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold)),
                        pw.Text('TEACHER & STAFF PAYROLL STATEMENT',
                            style: pw.TextStyle(color: const PdfColor.fromInt(0xFFD6B64C), fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('$monthLabel · $shiftLabel',
                            style: pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold)),
                        pw.Text('Generated: $generatedAt',
                            style: const pw.TextStyle(color: PdfColors.grey200, fontSize: 8)),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text('Deduction mode: $modeLabel   |   Staff: ${p.rows.length}   |   Total Net Payable: ${_money(p.netTotal)}',
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
              pw.SizedBox(height: 8),
            ],
          ),
          build: (_) => [
            pw.Table(
              border: pw.TableBorder.all(color: borderCol, width: 0.6),
              columnWidths: const {
                0: pw.FixedColumnWidth(52),
                1: pw.FlexColumnWidth(2.4),
                2: pw.FlexColumnWidth(1.3),
                3: pw.FixedColumnWidth(46),
                4: pw.FixedColumnWidth(30),
                5: pw.FixedColumnWidth(30),
                6: pw.FixedColumnWidth(30),
                7: pw.FixedColumnWidth(32),
                8: pw.FixedColumnWidth(34),
                9: pw.FixedColumnWidth(62),
                10: pw.FixedColumnWidth(56),
                11: pw.FixedColumnWidth(66),
                12: pw.FixedColumnWidth(48),
              },
              children: tableRows,
            ),
          ],
        ),
      );

      final bytes = await doc.save();
      final safeShift = _selectedShift == 'All' ? 'all' : _selectedShift.toLowerCase().replaceAll('-', '');
      final fname = 'payroll_${_monthStr}_$safeShift.pdf';

      if (kIsWeb) {
        triggerBrowserDownload(bytes, fname, 'application/pdf');
        messenger.showSnackBar(SnackBar(content: Text('Downloaded $fname')));
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fname');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf', name: fname)],
          text: 'Payroll — $monthLabel ($shiftLabel)',
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed to export PDF: ${friendlyErrorMessage(e)}')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_payrollProvider(_args));

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          _header(context),
          Expanded(
            child: async.when(
              loading: () => const AbmListSkeleton(rows: 6),
              error: (e, _) => AbmError(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(_payrollProvider),
              ),
              data: (p) => _body(context, p),
            ),
          ),
        ],
      ),
    );
  }

  /// Full-width edge-to-edge on desktop (no contentWide cap).
  Widget _constrainWide(Widget child) => child;

  Widget _header(BuildContext context) {
    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Salary is full pay minus a penalty per missed class. Holidays & paid leave are excused.',
            style: AbmType.secondary,
          ),
          const SizedBox(height: AbmTokens.s12),
          _monthDeductionControls(),
          const SizedBox(height: AbmTokens.s12),
          _shiftFilterSelector(),
        ],
      ),
    );
    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AbmTopBar(
            title: 'Payroll',
            actions: [
              if (_exporting)
                const Padding(
                  padding: EdgeInsets.all(AbmTokens.s12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.brand),
                  ),
                )
              else ...[
                AbmIconButton(icon: LucideIcons.fileText, onTap: _exportPdf, tooltip: 'Download PDF'),
                AbmIconButton(icon: LucideIcons.fileSpreadsheet, onTap: _exportExcel, tooltip: 'Download Excel'),
              ],
              AbmIconButton(
                icon: LucideIcons.refreshCw,
                onTap: () => ref.invalidate(_payrollProvider),
                tooltip: 'Refresh',
              ),
            ],
          ),
          context.isDesktop ? _constrainWide(controls) : controls,
          const AbmHairline(),
        ],
      ),
    );
  }

  Widget _shiftFilterSelector() {
    const shifts = ['All', 'Shift-1', 'Shift-2'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final s in shifts) ...[
            AbmChip(
              label: s == 'All' ? 'All Shifts' : (s == 'Shift-1' ? 'Shift 1' : 'Shift 2'),
              selected: _selectedShift == s,
              onTap: () => setState(() => _selectedShift = s),
            ),
            if (s != shifts.last) const SizedBox(width: AbmTokens.s8),
          ],
        ],
      ),
    );
  }

  Future<void> _showEditManualRateDialog() async {
    final controller = TextEditingController(
      text: _deduction > 0 ? _deduction.toString() : '50',
    );

    final newRate = await showDialog<num>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: const BoxDecoration(color: AbmTokens.goldSoft, borderRadius: AbmTokens.br8),
                child: const Icon(LucideIcons.edit3, color: AbmTokens.gold, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text('Manual Deduction Rate', style: AbmType.section),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the penalty amount in SAR to deduct for each missed class:',
                style: AbmType.secondary,
              ),
              const SizedBox(height: AbmTokens.s16),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                style: AbmType.body,
                decoration: InputDecoration(
                  prefixText: 'SAR ',
                  prefixStyle: AbmType.body.copyWith(color: AbmTokens.muted),
                  labelText: 'Deduction per missed class',
                  labelStyle: AbmType.tiny,
                  floatingLabelStyle: AbmType.tiny.copyWith(color: AbmTokens.brand),
                  hintText: 'e.g. 50',
                  hintStyle: AbmType.body.copyWith(color: AbmTokens.muted),
                  filled: true,
                  fillColor: AbmTokens.fill,
                  border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                  enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: AbmTokens.hairSide),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: AbmTokens.br8,
                    borderSide: BorderSide(color: AbmTokens.brand, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: AbmTokens.s12),
              Text('Quick presets:', style: AbmType.tiny),
              const SizedBox(height: AbmTokens.s8),
              Wrap(
                spacing: AbmTokens.s8,
                runSpacing: AbmTokens.s8,
                children: [
                  for (final preset in [25, 50, 75, 100])
                    AbmChip(
                      label: 'SAR $preset',
                      onTap: () => setDialogState(() => controller.text = preset.toString()),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            AbmButton(
              label: 'Cancel',
              kind: AbmButtonKind.text,
              onPressed: () => Navigator.pop(ctx),
            ),
            AbmButton(
              label: 'Apply Rate',
              onPressed: () {
                final val = num.tryParse(controller.text.trim()) ?? 0;
                Navigator.pop(ctx, val);
              },
            ),
          ],
        ),
      ),
    );

    if (newRate != null) {
      setState(() {
        _isAutoCalculate = false;
        _deduction = newRate;
        _deductionCtrl.text = newRate.toString();
      });
    }
  }

  Widget _calculationModeToggle() {
    final manualLabel = !_isAutoCalculate && _deduction > 0
        ? 'Manual: SAR ${_deduction.toStringAsFixed(0)}'
        : 'Manual Rate';
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.brFull),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeOption(
            label: 'Auto Calculate',
            icon: LucideIcons.sparkles,
            isSelected: _isAutoCalculate,
            onTap: () => setState(() => _isAutoCalculate = true),
          ),
          _modeOption(
            label: manualLabel,
            icon: LucideIcons.edit3,
            isSelected: !_isAutoCalculate,
            showEditIcon: !_isAutoCalculate,
            onTap: () {
              if (_isAutoCalculate) {
                setState(() => _isAutoCalculate = false);
                _showEditManualRateDialog();
              } else {
                _showEditManualRateDialog();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _modeOption({
    required String label,
    required IconData icon,
    required bool isSelected,
    bool showEditIcon = false,
    required VoidCallback onTap,
  }) {
    final fg = isSelected ? AbmTokens.onBrand : AbmTokens.muted;
    return AbmPressable(
      onTap: onTap,
      semanticLabel: label,
      borderRadius: AbmTokens.brFull,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: isSelected ? AbmTokens.brand : Colors.transparent,
          borderRadius: AbmTokens.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: AbmTokens.s4),
            Text(
              label,
              style: AbmType.tiny.copyWith(
                color: fg,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            if (showEditIcon) ...[
              const SizedBox(width: AbmTokens.s4),
              Icon(LucideIcons.pencil, size: 12, color: fg),
            ],
          ],
        ),
      ),
    );
  }

  Widget _autoCalculateBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.calculator, color: AbmTokens.brand, size: 14),
          const SizedBox(width: AbmTokens.s8),
          Text(
            'Auto: Pro-rata per missed class',
            style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // Month stepper + calculation mode + per-missed-class deduction field.
  Widget _monthDeductionControls() {
    final leftBtn = AbmIconButton(
      icon: LucideIcons.chevronLeft,
      tooltip: 'Previous month',
      onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
    );
    final rightBtn = AbmIconButton(
      icon: LucideIcons.chevronRight,
      tooltip: 'Next month',
      onTap: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
    );
    final monthLabel = Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.calendar, size: 15, color: AbmTokens.brand),
          const SizedBox(width: AbmTokens.s8),
          Flexible(
            child: Text(
              DateFormat('MMMM yyyy').format(_month),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AbmType.name,
            ),
          ),
        ],
      ),
    );
    Widget deductionField({required bool fullWidth}) => SizedBox(
          width: fullWidth ? double.infinity : 220,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _deductionCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: AbmType.body,
                  onChanged: (val) {
                    final n = num.tryParse(val.trim());
                    if (n != null && n != _deduction) {
                      setState(() => _deduction = n);
                    }
                  },
                  onSubmitted: (_) => _applyDeduction(),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: 'SAR ',
                    prefixStyle: AbmType.body.copyWith(color: AbmTokens.muted),
                    labelText: 'Deduct / missed class',
                    labelStyle: AbmType.tiny,
                    floatingLabelStyle: AbmType.tiny.copyWith(color: AbmTokens.brand),
                    filled: true,
                    fillColor: AbmTokens.fill,
                    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: AbmTokens.hairSide),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: AbmTokens.br8,
                      borderSide: BorderSide(color: AbmTokens.brand, width: 2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AbmTokens.s4),
              AbmIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit Amount',
                color: AbmTokens.brand,
                onTap: _showEditManualRateDialog,
              ),
            ],
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [leftBtn, const SizedBox(width: AbmTokens.s8), Expanded(child: monthLabel), const SizedBox(width: AbmTokens.s8), rightBtn]),
              const SizedBox(height: AbmTokens.s12),
              _calculationModeToggle(),
              const SizedBox(height: AbmTokens.s12),
              if (_isAutoCalculate)
                _autoCalculateBadge()
              else
                deductionField(fullWidth: true),
            ],
          );
        }
        return Row(
          children: [
            leftBtn, const SizedBox(width: AbmTokens.s8), monthLabel, const SizedBox(width: AbmTokens.s8), rightBtn,
            const SizedBox(width: AbmTokens.s16),
            _calculationModeToggle(),
            const Spacer(),
            if (_isAutoCalculate)
              _autoCalculateBadge()
            else
              deductionField(fullWidth: false),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context, PayrollPreview p) {
    if (p.rows.isEmpty) {
      return const AbmEmpty(
        icon: LucideIcons.users,
        title: 'No teachers found',
        message: 'No teachers match this month and shift.',
      );
    }
    final content = Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s12),
            itemCount: p.rows.length,
            itemBuilder: (_, i) => _teacherCard(context, p.rows[i]),
          ),
        ),
        _totalsBar(context, p),
      ],
    );
    // Full-width edge-to-edge on desktop (no contentWide cap).
    return content;
  }

  Widget _teacherCard(BuildContext context, PayrollRow r) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        // Tighten: cluster the card content to a comfortable width so the Pay
        // button and amount don't strand far from the name on wide monitors.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AbmAvatar(name: r.teacherName, radius: 22),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          r.teacherName,
                          style: AbmType.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (r.isDualShift)
                          const AbmStatusPill(label: 'Dual Shift', color: AbmTokens.brand)
                        else if (r.shifts.isNotEmpty)
                          AbmStatusPill(
                            label: r.shifts.first == 'Shift-1' ? 'Shift 1' : 'Shift 2',
                            color: AbmTokens.brand,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      r.basis == 'checkin'
                          ? '${r.presentDays ?? 0} days present · self check-in'
                          : r.expected == 0
                              ? 'No classes this month'
                              : 'Total classes: ${r.attended}/${r.expected}'
                                  '${r.missed > 0 ? ' · ${r.missed} missed' : ''}'
                                  '${r.onLeave > 0 ? ' · ${r.onLeave} leave' : ''}',
                      style: AbmType.secondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_money(r.net), style: AbmType.name.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                  if (r.deduction > 0)
                    Text('−${_money(r.deduction)}', style: AbmType.tiny.copyWith(color: AbmTokens.danger))
                  else if (r.fullyAttended && r.expected > 0)
                    Text('full', style: AbmType.tiny.copyWith(color: AbmTokens.success)),
                ],
              ),
              const SizedBox(width: AbmTokens.s12),
              r.alreadyPaid
                  ? const AbmStatusPill(label: 'Paid', color: AbmTokens.success, icon: LucideIcons.checkCircle2)
                  : AbmButton(label: 'Pay', onPressed: () => _pay(r)),
            ],
          ),
          if (r.isDualShift && r.shiftsBreakdown.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s12),
            Container(
              padding: const EdgeInsets.all(AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.fill,
                borderRadius: AbmTokens.br8,
                border: AbmTokens.hairAll,
              ),
              child: Column(
                children: r.shiftsBreakdown.map((sb) {
                  final sLabel = sb.shift == 'Shift-1' ? 'Shift 1' : (sb.shift == 'Shift-2' ? 'Shift 2' : sb.shift);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: sb.shift == 'Shift-1' ? AbmTokens.brand : AbmTokens.gold,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Text(sLabel, style: AbmType.tiny.copyWith(color: AbmTokens.ink)),
                        const SizedBox(width: AbmTokens.s8),
                        Text('${sb.attended}/${sb.expected} classes', style: AbmType.tiny),
                        if (sb.deduction > 0) ...[
                          const SizedBox(width: AbmTokens.s4),
                          Text('(-${_money(sb.deduction)})', style: AbmType.tiny.copyWith(color: AbmTokens.danger)),
                        ],
                        const Spacer(),
                        Text(
                          _money(sb.net),
                          style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.brand),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
        ),
      ),
    );
  }

  Widget _totalsBar(BuildContext context, PayrollPreview p) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairTop),
      child: Row(
        children: [
          _total('Gross', p.grossTotal, AbmTokens.muted),
          const SizedBox(width: AbmTokens.s24),
          _total('Deductions', p.deductionTotal, AbmTokens.danger),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Net payable', style: AbmType.tiny),
              Text(_money(p.netTotal), style: AbmType.title.copyWith(color: AbmTokens.brand)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _total(String label, num v, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AbmType.tiny),
          Text(_money(v), style: AbmType.name.copyWith(color: color)),
        ],
      );
}
