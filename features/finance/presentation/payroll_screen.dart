import 'dart:io';

import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/utils/web_download.dart';
import 'package:abm_madrasa/features/finance/data/finance_repository.dart';
import 'package:abm_madrasa/features/finance/domain/payroll_models.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

const _green = Color(0xFF1B3D2F); // brand primary
const _gold = Color(0xFFD6B64C);
const _present = Color(0xFF2F855A);
const _absent = Color(0xFFC53030);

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
        title: const Text('Confirm salary'),
        content: Text(
          'Pay ${_money(row.net)} to ${row.teacherName} for ${DateFormat('MMMM yyyy').format(_month)}?'
          '${row.missed > 0 ? '\n\n(${row.attended}/${row.expected} total classes attended · ${_money(row.deduction)} deducted for ${row.missed} missed${_isAutoCalculate ? ' [Auto Pro-rata]' : ''}.)' : '\n\nFull attendance — full salary.'}'
          '$shiftInfo',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _green, foregroundColor: Colors.white),
            child: const Text('Pay & post to accounts'),
          ),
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
        backgroundColor: _present,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(friendlyErrorMessage(e)),
        backgroundColor: _absent,
      ));
    }
  }

  // ── Excel export ────────────────────────────────────────────────────────────
  // Exports the payroll exactly as shown (selected month + shift filter + the
  // same deduction mode), one row per teacher plus a totals row, so the office
  // can archive or cross-verify each month's salary run.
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

      final excel = Excel.createExcel();
      final sheetName = excel.getDefaultSheet() ?? 'Sheet1';
      final sheet = excel[sheetName];

      final titleStyle = CellStyle(
        bold: true,
        fontSize: 14,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final subTitleStyle = CellStyle(
        bold: true,
        fontSize: 11,
        fontColorHex: ExcelColor.fromHexString('#1F2937'),
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );
      final bannerStyle = CellStyle(
        fontSize: 10,
        fontColorHex: ExcelColor.fromHexString('#4B5563'),
        horizontalAlign: HorizontalAlign.Center,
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
      final moneyStyle = CellStyle(horizontalAlign: HorizontalAlign.Right, verticalAlign: VerticalAlign.Center);
      final totalStyle = CellStyle(
        bold: true,
        fontColorHex: ExcelColor.fromHexString('#1B3D2F'),
        backgroundColorHex: ExcelColor.fromHexString('#EDF3EF'),
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );

      const headers = [
        'Employee ID', 'Teacher Name', 'Shift', 'Basis', 'Expected', 'Attended',
        'Missed', 'On Leave', 'Present Days', 'Gross (SAR)', 'Deduction (SAR)',
        'Net (SAR)', 'Status',
      ];
      const lastCol = 12;
      final widths = [16.0, 30.0, 18.0, 12.0, 11.0, 11.0, 10.0, 11.0, 13.0, 15.0, 16.0, 15.0, 12.0];
      for (var c = 0; c < widths.length; c++) {
        sheet.setColumnWidth(c, widths[c]);
      }

      CellIndex at(int c, int r) => CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);

      sheet.merge(at(0, 0), at(lastCol, 0), customValue: TextCellValue(instituteName));
      sheet.cell(at(0, 0)).cellStyle = titleStyle;
      sheet.merge(at(0, 1), at(lastCol, 1), customValue: TextCellValue('PAYROLL STATEMENT'));
      sheet.cell(at(0, 1)).cellStyle = subTitleStyle;
      sheet.merge(at(0, 2), at(lastCol, 2),
          customValue: TextCellValue('Month: $monthLabel   |   Shift: $shiftLabel   |   Mode: $modeLabel   |   Generated: $generatedAt'));
      sheet.cell(at(0, 2)).cellStyle = bannerStyle;

      const headerRow = 4;
      for (var c = 0; c < headers.length; c++) {
        final cell = sheet.cell(at(c, headerRow));
        cell.value = TextCellValue(headers[c]);
        cell.cellStyle = headerStyle;
      }

      var row = headerRow + 1;
      for (final r in p.rows) {
        final isCheckin = r.basis == 'checkin';
        void put(int c, CellValue v, CellStyle style) {
          final cell = sheet.cell(at(c, row));
          cell.value = v;
          cell.cellStyle = style;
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
        put(9, DoubleCellValue(r.gross.toDouble()), moneyStyle);
        put(10, DoubleCellValue(r.deduction.toDouble()), moneyStyle);
        put(11, DoubleCellValue(r.net.toDouble()), moneyStyle);
        put(12, TextCellValue(r.alreadyPaid ? 'Paid' : 'Pending'), centerStyle);
        row++;
      }

      // Totals row
      row++;
      sheet.merge(at(0, row), at(8, row), customValue: TextCellValue('TOTALS'));
      sheet.cell(at(0, row)).cellStyle = totalStyle;
      sheet.cell(at(9, row))
        ..value = DoubleCellValue(p.grossTotal.toDouble())
        ..cellStyle = totalStyle;
      sheet.cell(at(10, row))
        ..value = DoubleCellValue(p.deductionTotal.toDouble())
        ..cellStyle = totalStyle;
      sheet.cell(at(11, row))
        ..value = DoubleCellValue(p.netTotal.toDouble())
        ..cellStyle = totalStyle;
      sheet.cell(at(12, row))
        ..value = TextCellValue('')
        ..cellStyle = totalStyle;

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
    final colors = context.colors;
    final async = ref.watch(_payrollProvider(_args));

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          _header(context),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator(color: _green)),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(friendlyErrorMessage(e),
                      textAlign: TextAlign.center, style: TextStyle(color: colors.textSecondary)),
                ),
              ),
              data: (p) => _body(context, p),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final typography = context.typography;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: _green,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 14, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.wallet, color: _gold, size: 22),
              const Gap(10),
              Text('Payroll', style: typography.h3.copyWith(color: Colors.white)),
              const Spacer(),
              IconButton(
                onPressed: _exporting ? null : _exportPdf,
                icon: const Icon(LucideIcons.fileText, color: _gold, size: 20),
                tooltip: 'Download PDF',
              ),
              IconButton(
                onPressed: _exporting ? null : _exportExcel,
                icon: _exporting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                      )
                    : const Icon(LucideIcons.fileSpreadsheet, color: _gold, size: 20),
                tooltip: 'Download Excel',
              ),
              IconButton(
                onPressed: () => ref.invalidate(_payrollProvider),
                icon: const Icon(LucideIcons.refreshCw, color: Colors.white70, size: 20),
                tooltip: 'Refresh',
              ),
            ],
          ),
          Text('Salary is full pay minus a penalty per missed class. Holidays & paid leave are excused.',
              style: typography.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.8))),
          const Gap(14),
          _monthDeductionControls(),
          const Gap(12),
          _shiftFilterSelector(),
        ],
      ),
    );
  }

  Widget _shiftFilterSelector() {
    final shifts = ['All', 'Shift-1', 'Shift-2'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: shifts.map((s) {
          final isSelected = _selectedShift == s;
          final label = s == 'All' ? 'All Shifts' : (s == 'Shift-1' ? 'Shift 1' : 'Shift 2');
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: isSelected ? _gold : Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () => setState(() => _selectedShift = s),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected ? _gold : Colors.white.withValues(alpha: 0.45),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected) ...[
                        const Icon(LucideIcons.check, size: 14, color: _green),
                        const Gap(6),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          color: isSelected ? _green : Colors.white,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Future<void> _showEditManualRateDialog() async {
    final controller = TextEditingController(
      text: _deduction > 0 ? _deduction.toString() : '50',
    );
    final typography = context.typography;
    final colors = context.colors;

    final newRate = await showDialog<num>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(LucideIcons.edit3, color: _gold, size: 20),
              ),
              const Gap(12),
              const Text('Manual Deduction Rate'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter the penalty amount in SAR to deduct for each missed class:',
                style: typography.bodySmall.copyWith(color: colors.textSecondary),
              ),
              const Gap(16),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: InputDecoration(
                  prefixText: 'SAR ',
                  labelText: 'Deduction per missed class',
                  hintText: 'e.g. 50',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const Gap(14),
              Text(
                'Quick presets:',
                style: typography.caption.copyWith(color: colors.textSecondary),
              ),
              const Gap(8),
              Wrap(
                spacing: 8,
                children: [25, 50, 75, 100].map((preset) {
                  return ActionChip(
                    label: Text('SAR $preset'),
                    onPressed: () {
                      setDialogState(() {
                        controller.text = preset.toString();
                      });
                    },
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final val = num.tryParse(controller.text.trim()) ?? 0;
                Navigator.pop(ctx, val);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Apply Rate'),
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
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeOption(
            label: 'Auto Calculate',
            icon: LucideIcons.sparkles,
            isSelected: _isAutoCalculate,
            onTap: () => setState(() => _isAutoCalculate = true),
          ),
          const Gap(4),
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
    return Material(
      color: isSelected ? _gold : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: isSelected ? _green : Colors.white),
              const Gap(5),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? _green : Colors.white,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 11.5,
                ),
              ),
              if (showEditIcon) ...[
                const Gap(5),
                Icon(LucideIcons.pencil, size: 11, color: isSelected ? _green : Colors.white70),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _autoCalculateBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _gold.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.calculator, color: _gold, size: 14),
          const Gap(6),
          Text(
            'Auto: Pro-rata per missed class',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.95),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // Month stepper + calculation mode + per-missed-class deduction field.
  Widget _monthDeductionControls() {
    final typography = context.typography;
    final leftBtn = _pillButton(
        icon: LucideIcons.chevronLeft,
        onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1)));
    final rightBtn = _pillButton(
        icon: LucideIcons.chevronRight,
        onTap: () => setState(() => _month = DateTime(_month.year, _month.month + 1)));
    final monthLabel = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(DateFormat('MMMM yyyy').format(_month),
          maxLines: 1, overflow: TextOverflow.ellipsis,
          style: typography.bodyMediumSemiBold.copyWith(color: Colors.white)),
    );
    Widget deductionField({required bool fullWidth}) => SizedBox(
          width: fullWidth ? double.infinity : 200,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _deductionCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: const TextStyle(color: Colors.white),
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
                    prefixStyle: const TextStyle(color: Colors.white70),
                    labelText: 'Deduct / missed class',
                    labelStyle: const TextStyle(color: Colors.white70, fontSize: 11),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const Gap(6),
              IconButton(
                icon: const Icon(LucideIcons.pencil, color: _gold, size: 18),
                tooltip: 'Edit Amount',
                onPressed: _showEditManualRateDialog,
              ),
            ],
          ),
        );

    if (context.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [leftBtn, const Gap(8), Expanded(child: monthLabel), const Gap(8), rightBtn]),
          const Gap(10),
          _calculationModeToggle(),
          const Gap(10),
          if (_isAutoCalculate)
            _autoCalculateBadge()
          else
            deductionField(fullWidth: true),
        ],
      );
    }
    return Row(
      children: [
        leftBtn, const Gap(8), monthLabel, const Gap(8), rightBtn,
        const Gap(14),
        _calculationModeToggle(),
        const Spacer(),
        if (_isAutoCalculate)
          _autoCalculateBadge()
        else
          deductionField(fullWidth: false),
      ],
    );
  }

  Widget _pillButton({required IconData icon, required VoidCallback onTap}) => Material(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(padding: const EdgeInsets.all(9), child: Icon(icon, color: Colors.white, size: 18)),
        ),
      );

  Widget _body(BuildContext context, PayrollPreview p) {
    if (p.rows.isEmpty) {
      return Center(child: Text('No teachers found.', style: TextStyle(color: context.colors.textSecondary)));
    }
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            itemCount: p.rows.length,
            itemBuilder: (_, i) => _teacherCard(context, p.rows[i]),
          ),
        ),
        _totalsBar(context, p),
      ],
    );
  }

  Widget _teacherCard(BuildContext context, PayrollRow r) {
    final colors = context.colors;
    final typography = context.typography;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: _green.withValues(alpha: 0.1),
                child: Text(r.teacherName.isNotEmpty ? r.teacherName[0].toUpperCase() : '?',
                    style: typography.bodyMediumSemiBold.copyWith(color: _green)),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(r.teacherName,
                              style: typography.bodyMediumSemiBold,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                        const Gap(6),
                        if (r.isDualShift)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF6366F1).withValues(alpha: 0.3)),
                            ),
                            child: const Text('Dual Shift',
                                style: TextStyle(color: Color(0xFF6366F1), fontSize: 10, fontWeight: FontWeight.w600)),
                          )
                        else if (r.shifts.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              r.shifts.first == 'Shift-1' ? 'Shift 1' : 'Shift 2',
                              style: TextStyle(color: _green, fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                    const Gap(3),
                    Text(
                      r.basis == 'checkin'
                          ? '${r.presentDays ?? 0} days present · self check-in'
                          : r.expected == 0
                              ? 'No classes this month'
                              : 'Total classes: ${r.attended}/${r.expected}'
                                  '${r.missed > 0 ? ' · ${r.missed} missed' : ''}'
                                  '${r.onLeave > 0 ? ' · ${r.onLeave} leave' : ''}',
                      style: typography.bodySmall.copyWith(color: colors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Gap(10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_money(r.net), style: typography.bodyLargeSemiBold.copyWith(color: _green)),
                  if (r.deduction > 0)
                    Text('−${_money(r.deduction)}', style: typography.caption.copyWith(color: _absent))
                  else if (r.fullyAttended && r.expected > 0)
                    Text('full', style: typography.caption.copyWith(color: _present)),
                ],
              ),
              const Gap(12),
              r.alreadyPaid
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: _present.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(LucideIcons.checkCircle2, size: 14, color: _present),
                        const Gap(4),
                        Text('Paid', style: typography.caption.copyWith(color: _present, fontWeight: FontWeight.w600)),
                      ]),
                    )
                  : SizedBox(
                      height: 38,
                      child: ElevatedButton(
                        onPressed: () => _pay(r),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _green,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Pay'),
                      ),
                    ),
            ],
          ),
          if (r.isDualShift && r.shiftsBreakdown.isNotEmpty) ...[
            const Gap(10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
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
                            color: sb.shift == 'Shift-1' ? const Color(0xFF3B82F6) : const Color(0xFF8B5CF6),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const Gap(8),
                        Text(sLabel, style: typography.caption.copyWith(fontWeight: FontWeight.w600)),
                        const Gap(8),
                        Text(
                          '${sb.attended}/${sb.expected} classes',
                          style: typography.caption.copyWith(color: colors.textSecondary),
                        ),
                        if (sb.deduction > 0) ...[
                          const Gap(6),
                          Text('(-${_money(sb.deduction)})', style: typography.caption.copyWith(color: _absent)),
                        ],
                        const Spacer(),
                        Text(
                          _money(sb.net),
                          style: typography.caption.copyWith(fontWeight: FontWeight.w700, color: _green),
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
    );
  }

  Widget _totalsBar(BuildContext context, PayrollPreview p) {
    final typography = context.typography;
    return Container(
      padding: EdgeInsets.fromLTRB(18, 12, 18, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: context.colors.border))),
      child: Row(
        children: [
          _total('Gross', p.grossTotal, context.colors.textSecondary),
          const Gap(18),
          _total('Deductions', p.deductionTotal, _absent),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Net payable', style: typography.caption.copyWith(color: context.colors.textSecondary)),
              Text(_money(p.netTotal), style: typography.h4.copyWith(color: _green)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _total(String label, num v, Color color) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.typography.caption.copyWith(color: context.colors.textSecondary)),
          Text(_money(v), style: context.typography.bodyMediumSemiBold.copyWith(color: color)),
        ],
      );
}
