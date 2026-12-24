import 'dart:io';

import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';
import 'package:abm_madrasa/core/utils/web_download.dart';
import 'package:abm_madrasa/features/attendance/domain/attendance_model.dart';
import 'package:abm_madrasa/features/attendance/presentation/attendance_controller.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

class AttendanceMarkScreen extends ConsumerStatefulWidget {
  const AttendanceMarkScreen({super.key});

  @override
  ConsumerState<AttendanceMarkScreen> createState() =>
      _AttendanceMarkScreenState();
}

class _AttendanceMarkScreenState extends ConsumerState<AttendanceMarkScreen> {
  DateTime _selectedDate = instituteToday();
  String? _selectedClassroom;
  final String _academicYear = '2026-2027';
  String _searchQuery = '';
  String _selectedType = 'Student';
  String _selectedShift = 'Shift-1';
  String _selectedStatusFilter = 'All'; // 'All' | 'Present' | 'Late' | 'Absent'
  bool _saving = false;

  Future<void> _saveRecords({
    required String markedBy,
    String? classroomName,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final successColor = context.colors.green;
    try {
      await ref
          .read(
            attendanceControllerProvider(
              date: _selectedDate,
              classroom: _selectedType == 'Teacher' ? null : _selectedClassroom,
              type: _selectedType,
              shift: _selectedShift,
              academicYear: _academicYear,
            ).notifier,
          )
          .saveAttendance(markedBy, classroomName: classroomName);
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 20),
              const Gap(10),
              Expanded(
                child: Text(
                  _selectedType == 'Teacher'
                      ? 'Teacher attendance saved successfully'
                      : 'Student attendance saved successfully',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(friendlyErrorMessage(e)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _exportAttendanceSheetPdf(List<AttendanceModel> records) async {
    if (records.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No attendance records to export.')),
      );
      return;
    }

    final isStudent = _selectedType == 'Student';
    final dateStr = DateFormat('EEE, dd MMM yyyy').format(_selectedDate);
    final dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final targetName =
        isStudent ? (_selectedClassroom ?? 'Classroom') : 'Teachers';
    final presentCount =
        records.where((r) => r.status == AttendanceStatus.present).length;
    final absentCount =
        records.where((r) => r.status == AttendanceStatus.absent).length;
    final lateCount =
        records.where((r) => r.status == AttendanceStatus.late).length;

    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);

    final pdf = pw.Document();
    pw.Font? arReg;
    pw.Font? arBold;
    try {
      arReg = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
      arBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
    } catch (_) {}
    final sans = pw.Font.helvetica();
    final sansBold = pw.Font.helveticaBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
        margin: const pw.EdgeInsets.all(24),
        build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Attendance Sheet — $targetName',
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    isStudent
                        ? 'Date: $dateStr  |  Shift: $_selectedShift'
                        : 'Date: $dateStr',
                    style: const pw.TextStyle(
                      fontSize: 11,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey400),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Text(
                  'Total: ${records.length}  |  P: $presentCount  |  A: $absentCount  |  L: $lateCount',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: isStudent
                ? [
                    '#',
                    'Roll / Adm No',
                    'Student Name',
                    'Status',
                    'Remarks / Signature',
                  ]
                : [
                    '#',
                    'Emp ID',
                    'Teacher Name',
                    'Status',
                    'Remarks / Signature',
                  ],
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
            ),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 6,
              vertical: 5,
            ),
            data: List.generate(records.length, (i) {
              final r = records[i];
              final id = isStudent
                  ? (r.admissionNumber ?? '')
                  : (r.employeeId ?? '');
              final name =
                  isStudent ? (r.studentName ?? '') : (r.teacherName ?? '');
              final statusStr =
                  r.status.name[0].toUpperCase() + r.status.name.substring(1);
              return [
                '${i + 1}',
                id,
                name,
                statusStr,
                r.remarks ?? '',
              ];
            }),
          ),
        ],
      ),
    );

    try {
      final bytes = await pdf.save();
      final fname = 'attendance_${targetName}_$dateKey.pdf';
      if (kIsWeb) {
        await Printing.layoutPdf(onLayout: (_) => bytes, name: fname);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: fname, bounds: origin);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _exportAttendanceSheetExcel(List<AttendanceModel> records) async {
    if (records.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No attendance records to export.')),
      );
      return;
    }

    final isStudent = _selectedType == 'Student';
    final dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final targetName = isStudent ? (_selectedClassroom ?? 'Class') : 'Teachers';
    final fname = 'attendance_${targetName}_$dateKey.xlsx';
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);

    final excel = Excel.createExcel();
    final sheet = excel[excel.getDefaultSheet() ?? 'Sheet1'];

    if (isStudent) {
      sheet.appendRow([
        TextCellValue('#'),
        TextCellValue('Admission No'),
        TextCellValue('Student Name'),
        TextCellValue('Classroom'),
        TextCellValue('Shift'),
        TextCellValue('Date'),
        TextCellValue('Status'),
        TextCellValue('Remarks'),
      ]);
      for (int i = 0; i < records.length; i++) {
        final r = records[i];
        final statusStr =
            r.status.name[0].toUpperCase() + r.status.name.substring(1);
        sheet.appendRow([
          IntCellValue(i + 1),
          TextCellValue(r.admissionNumber ?? ''),
          TextCellValue(r.studentName ?? ''),
          TextCellValue(_selectedClassroom ?? ''),
          TextCellValue(_selectedShift),
          TextCellValue(dateKey),
          TextCellValue(statusStr),
          TextCellValue(r.remarks ?? ''),
        ]);
      }
    } else {
      sheet.appendRow([
        TextCellValue('#'),
        TextCellValue('Employee ID'),
        TextCellValue('Teacher Name'),
        TextCellValue('Date'),
        TextCellValue('Status'),
        TextCellValue('Remarks'),
      ]);
      for (int i = 0; i < records.length; i++) {
        final r = records[i];
        final statusStr =
            r.status.name[0].toUpperCase() + r.status.name.substring(1);
        sheet.appendRow([
          IntCellValue(i + 1),
          TextCellValue(r.employeeId ?? ''),
          TextCellValue(r.teacherName ?? ''),
          TextCellValue(dateKey),
          TextCellValue(statusStr),
          TextCellValue(r.remarks ?? ''),
        ]);
      }
    }

    final bytes = excel.encode();
    if (bytes == null) return;

    if (kIsWeb) {
      triggerBrowserDownload(
        bytes,
        fname,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Downloaded $fname')),
        );
      }
      return;
    }

    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fname');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              name: fname,
            ),
          ],
          text: 'Attendance sheet — $targetName ($dateKey)',
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    }
  }

  void _showDownloadOptions(
    BuildContext context,
    List<AttendanceModel> records,
  ) {
    final colors = context.colors;
    final typography = context.typography;
    final isStudent = _selectedType == 'Student';
    final targetName =
        isStudent ? (_selectedClassroom ?? 'Classroom') : 'Teachers';
    final dateStr = DateFormat('EEE, dd MMM yyyy').format(_selectedDate);

    showModalBottomSheet(
      context: context,
      backgroundColor: colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Gap(16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      LucideIcons.downloadCloud,
                      color: colors.primary,
                      size: 22,
                    ),
                  ),
                  const Gap(12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Export Attendance Sheet', style: typography.h4),
                        Text(
                          '$targetName  •  $dateStr',
                          style: typography.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(20),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _exportAttendanceSheetPdf(records);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            LucideIcons.fileText,
                            color: Colors.red,
                            size: 22,
                          ),
                        ),
                        const Gap(14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Printable PDF Roster',
                                style: typography.bodyMediumSemiBold,
                              ),
                              const Gap(2),
                              Text(
                                'Ready to print or save for offline attendance records',
                                style: typography.caption.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Gap(12),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _exportAttendanceSheetExcel(records);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAFAFA),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            LucideIcons.table,
                            color: Colors.green,
                            size: 22,
                          ),
                        ),
                        const Gap(14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Excel Spreadsheet (.xlsx)',
                                style: typography.bodyMediumSemiBold,
                              ),
                              const Gap(2),
                              Text(
                                'Formatted spreadsheet with statuses and remarks',
                                style: typography.caption.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          LucideIcons.chevronRight,
                          size: 18,
                          color: Colors.grey,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showClassroomPickerSheet(
    BuildContext context,
    List<String> classrooms,
    String? current,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final filtered = classrooms
                .where((c) => c.toLowerCase().contains(query.toLowerCase()))
                .toList();

            return SafeArea(
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.65,
                ),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Gap(16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: context.colors.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            LucideIcons.graduationCap,
                            color: context.colors.primary,
                            size: 20,
                          ),
                        ),
                        const Gap(12),
                        Text('Select Class / Section', style: context.typography.h4),
                      ],
                    ),
                    const Gap(14),
                    TextField(
                      onChanged: (val) => setSheetState(() => query = val),
                      decoration: InputDecoration(
                        hintText: 'Search classroom...',
                        prefixIcon: const Icon(LucideIcons.search, size: 18),
                        filled: true,
                        fillColor: const Color(0xFFF3F4F6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                    const Gap(12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final cls = filtered[index];
                          final isSelected = cls == current;
                          return InkWell(
                            onTap: () {
                              setState(() => _selectedClassroom = cls);
                              Navigator.of(ctx).pop();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? context.colors.primary.withValues(alpha: 0.08)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? context.colors.primary.withValues(alpha: 0.3)
                                      : Colors.transparent,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    cls,
                                    style: context.typography.bodyMediumSemiBold
                                        .copyWith(
                                      color: isSelected
                                          ? context.colors.primary
                                          : const Color(0xFF163D32),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (isSelected)
                                    Icon(
                                      LucideIcons.check,
                                      size: 18,
                                      color: context.colors.primary,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  ({IconData icon, String message}) _emptyState(
    List<String> scheduled,
    String? classroom,
  ) {
    if (_searchQuery.trim().isNotEmpty) {
      return (
        icon: LucideIcons.search,
        message: 'No students match "$_searchQuery"',
      );
    }
    if (_selectedStatusFilter != 'All') {
      return (
        icon: LucideIcons.filter,
        message: 'No students marked as $_selectedStatusFilter in this class.',
      );
    }
    if (_selectedType == 'Teacher') {
      return (
        icon: LucideIcons.calendarOff,
        message: 'No teachers found for $_selectedShift on this date.',
      );
    }
    final cls = classroom ?? '';
    if (cls.isNotEmpty && scheduled.contains(cls)) {
      return (
        icon: LucideIcons.userX,
        message:
            'No $_selectedShift students enrolled in $cls.\nAdd students to this class to mark attendance.',
      );
    }
    return (
      icon: LucideIcons.calendarOff,
      message: 'No class scheduled${cls.isEmpty ? '' : ' for $cls'} on this date.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).value;
    final allowedModules = user != null
        ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role)
        : <String>{};
    final canManageTeachers =
        user?.role.canAccess(AppModule.teachers, allowedModules) ?? false;
    final canBackfill = user?.role.canBackfillAttendance ?? false;
    if (!canBackfill && _selectedDate != instituteToday()) {
      _selectedDate = instituteToday();
    }
    final classroomsAsync = ref.watch(attendanceClassroomsProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: classroomsAsync.when(
        data: (classrooms) {
          if (classrooms.isNotEmpty) {
            _selectedClassroom ??= classrooms.first;
          }

          if (classrooms.isEmpty && _selectedType == 'Student') {
            return Column(
              children: [
                _AttendanceCompactHeader(
                  selectedDate: _selectedDate,
                  selectedClassroom: null,
                  classrooms: const [],
                  user: user,
                  allowedModules: allowedModules,
                  selectedType: _selectedType,
                  selectedShift: _selectedShift,
                  onTypeChanged: (val) => setState(() => _selectedType = val),
                  onShiftChanged: (val) => setState(() => _selectedShift = val),
                  onOpenClassroomPicker: () {},
                  onMarkAllPresent: () {},
                  onSelectDate: () {},
                  dateLocked: !canBackfill,
                ),
                Expanded(
                  child: AbmEmpty(
                    icon: LucideIcons.school,
                    title: 'No classrooms found',
                    message:
                        'Add classrooms to this institute to start marking attendance.',
                    actionLabel: canManageTeachers ? 'Manage classrooms' : null,
                    onAction: canManageTeachers
                        ? () => context.go(RouteNames.classrooms)
                        : null,
                  ),
                ),
              ],
            );
          }

          final scheduledClassrooms = classrooms;
          if (scheduledClassrooms.isNotEmpty &&
              (_selectedClassroom == null ||
                  !scheduledClassrooms.contains(_selectedClassroom))) {
            _selectedClassroom = scheduledClassrooms.first;
          }

          final effectiveClassroom = _selectedType == 'Teacher'
              ? null
              : (_selectedClassroom ??
                  (scheduledClassrooms.isNotEmpty
                      ? scheduledClassrooms.first
                      : null));

          final attendanceAsync = ref.watch(
            attendanceControllerProvider(
              date: _selectedDate,
              classroom: effectiveClassroom,
              type: _selectedType,
              shift: _selectedShift,
              academicYear: _academicYear,
            ),
          );

          Future<void> handleMarkAllPresent() async {
            final ok = await confirmActionDialog(
              context,
              title: 'Mark All Present',
              message:
                  'Set every listed person to Present? You can still adjust individuals before saving.',
              confirmLabel: 'Mark All',
              destructive: false,
              icon: LucideIcons.checkCheck,
            );
            if (!ok) return;
            ref
                .read(
                  attendanceControllerProvider(
                    date: _selectedDate,
                    classroom: _selectedType == 'Teacher'
                        ? null
                        : effectiveClassroom,
                    type: _selectedType,
                    shift: _selectedShift,
                    academicYear: _academicYear,
                  ).notifier,
                )
                .markAll(AttendanceStatus.present);
            HapticFeedback.lightImpact();
          }

          return Column(
            children: [
              _AttendanceCompactHeader(
                selectedDate: _selectedDate,
                selectedClassroom: effectiveClassroom ?? '',
                classrooms: scheduledClassrooms,
                user: user,
                allowedModules: allowedModules,
                selectedType: _selectedType,
                selectedShift: _selectedShift,
                onTypeChanged: (val) => setState(() {
                  _selectedType = val;
                  _selectedStatusFilter = 'All';
                }),
                onShiftChanged: (val) => setState(() {
                  _selectedShift = val;
                  _selectedDate = instituteToday();
                }),
                onOpenClassroomPicker: () => _showClassroomPickerSheet(
                  context,
                  scheduledClassrooms,
                  effectiveClassroom,
                ),
                onMarkAllPresent: handleMarkAllPresent,
                onSelectDate: () async {
                  final today = instituteToday();
                  if (!canBackfill) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Attendance can be marked only for today.'),
                      ),
                    );
                    return;
                  }
                  final initial =
                      _selectedDate.isAfter(today) ? today : _selectedDate;
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime.utc(2020, 1, 1),
                    lastDate: today,
                  );
                  if (picked != null) {
                    setState(
                      () => _selectedDate = DateTime.utc(
                        picked.year,
                        picked.month,
                        picked.day,
                      ),
                    );
                  }
                },
                dateLocked: !canBackfill,
                onDownload: () => _showDownloadOptions(
                  context,
                  attendanceAsync.value ?? const [],
                ),
              ),
              Expanded(
                child: attendanceAsync.when(
                  data: (records) {
                    final query = _searchQuery.trim().toLowerCase();
                    final searchedRecords = records.where((record) {
                      if (query.isEmpty) return true;
                      final name = (record.studentName ??
                              record.teacherName ??
                              '')
                          .toLowerCase();
                      final id = (record.studentId ??
                              record.teacherId ??
                              record.admissionNumber ??
                              record.employeeId ??
                              '')
                          .toLowerCase();
                      return name.contains(query) || id.contains(query);
                    }).toList();

                    final presentCount = records
                        .where((r) => r.status == AttendanceStatus.present)
                        .length;
                    final lateCount = records
                        .where((r) => r.status == AttendanceStatus.late)
                        .length;
                    final absentCount = records
                        .where((r) => r.status == AttendanceStatus.absent)
                        .length;
                    final totalCount = records.length;

                    final filteredRecords = searchedRecords.where((record) {
                      if (_selectedStatusFilter == 'Present') {
                        return record.status == AttendanceStatus.present;
                      }
                      if (_selectedStatusFilter == 'Late') {
                        return record.status == AttendanceStatus.late;
                      }
                      if (_selectedStatusFilter == 'Absent') {
                        return record.status == AttendanceStatus.absent;
                      }
                      return true;
                    }).toList();

                    final empty =
                        _emptyState(scheduledClassrooms, effectiveClassroom);

                    return Column(
                      children: [
                        // Live Filter & Search Control Row
                        _AttendanceControlBar(
                          isTeacher: _selectedType == 'Teacher',
                          searchQuery: _searchQuery,
                          onSearchChanged: (val) =>
                              setState(() => _searchQuery = val),
                          totalCount: totalCount,
                          presentCount: presentCount,
                          lateCount: lateCount,
                          absentCount: absentCount,
                          selectedFilter: _selectedStatusFilter,
                          onFilterSelected: (filter) =>
                              setState(() => _selectedStatusFilter = filter),
                          onMarkAllPresent: handleMarkAllPresent,
                        ),

                        // Student List
                        Expanded(
                          child: filteredRecords.isEmpty
                              ? AbmEmpty(
                                  icon: empty.icon,
                                  title: empty.message,
                                  actionLabel: (_searchQuery.isNotEmpty ||
                                          _selectedStatusFilter != 'All')
                                      ? 'Clear filters'
                                      : null,
                                  onAction: (_searchQuery.isNotEmpty ||
                                          _selectedStatusFilter != 'All')
                                      ? () => setState(() {
                                            _searchQuery = '';
                                            _selectedStatusFilter = 'All';
                                          })
                                      : null,
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.only(
                                    bottom: AbmTokens.s16,
                                  ),
                                  itemCount: filteredRecords.length,
                                  itemBuilder: (context, index) {
                                    final record = filteredRecords[index];
                                    return _AttendanceCard(
                                      key: ValueKey(
                                        record.studentId ??
                                            record.teacherId ??
                                            '$index',
                                      ),
                                      record: record,
                                      classroom: _selectedClassroom,
                                      date: _selectedDate,
                                      shift: _selectedShift,
                                      academicYear: _academicYear,
                                    );
                                  },
                                ),
                        ),

                        // Floating Bottom Action Bar
                        _AttendanceBottomBar(
                          presentCount: presentCount,
                          lateCount: lateCount,
                          absentCount: absentCount,
                          totalCount: totalCount,
                          saving: _saving,
                          onDownload: () => _showDownloadOptions(
                            context,
                            filteredRecords,
                          ),
                          onSave: () => _saveRecords(
                            markedBy: user?.username ?? 'Admin',
                            classroomName: _selectedType == 'Student'
                                ? effectiveClassroom
                                : null,
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const AbmListSkeleton(rows: 7),
                  error: (err, _) =>
                      AbmError(message: friendlyErrorMessage(err)),
                ),
              ),
            ],
          );
        },
        loading: () => const AbmListSkeleton(rows: 7),
        error: (err, _) => AbmError(message: friendlyErrorMessage(err)),
      ),
    );
  }
}

/// Compact, ultra-clean header for Attendance
class _AttendanceCompactHeader extends StatelessWidget {
  const _AttendanceCompactHeader({
    required this.selectedDate,
    required this.selectedClassroom,
    required this.classrooms,
    required this.user,
    required this.allowedModules,
    required this.selectedType,
    required this.selectedShift,
    required this.onTypeChanged,
    required this.onShiftChanged,
    required this.onOpenClassroomPicker,
    required this.onMarkAllPresent,
    required this.onSelectDate,
    required this.dateLocked,
    this.onDownload,
  });

  final DateTime selectedDate;
  final String? selectedClassroom;
  final List<String> classrooms;
  final UserModel? user;
  final Set<String> allowedModules;
  final String selectedType;
  final String selectedShift;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<String> onShiftChanged;
  final VoidCallback onOpenClassroomPicker;
  final VoidCallback onMarkAllPresent;
  final VoidCallback onSelectDate;
  final bool dateLocked;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final canManageTeachers =
        user?.role.canAccess(AppModule.teachers, allowedModules) ?? false;
    final isMobile = context.isMobile;
    final dateFormatted = DateFormat(isMobile ? 'd MMM' : 'EEE, d MMM')
        .format(selectedDate);
    final isStudent = selectedType == 'Student';

    return Container(
      color: AbmTokens.canvas,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AbmTopBar(
              title: 'Attendance',
              subtitle: isStudent
                  ? 'Roster · $selectedShift'
                  : 'Teachers · $selectedShift · $dateFormatted',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.barChart3,
                  tooltip: 'View reports',
                  onTap: () => context.push(
                    isStudent
                        ? RouteNames.studentAttendanceReport
                        : RouteNames.teacherAttendanceReport,
                  ),
                ),
                if (onDownload != null)
                  AbmIconButton(
                    icon: LucideIcons.download,
                    tooltip: 'Export',
                    onTap: onDownload!,
                  ),
              ],
            ),

            // Mode toggle (Students / Teachers)
            if (canManageTeachers)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentPill(
                        title: 'Students',
                        icon: LucideIcons.graduationCap,
                        isSelected: isStudent,
                        onTap: () => onTypeChanged('Student'),
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: _SegmentPill(
                        title: 'Teachers',
                        icon: LucideIcons.briefcase,
                        isSelected: !isStudent,
                        onTap: () => onTypeChanged('Teacher'),
                      ),
                    ),
                  ],
                ),
              ),

            // Class / shift / date selectors
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
              child: Row(
                children: [
                  if (isStudent) ...[
                    Expanded(
                      flex: 11,
                      child: _HeaderFilterChip(
                        icon: LucideIcons.school,
                        label: selectedClassroom?.isNotEmpty == true
                            ? selectedClassroom!
                            : 'Select class',
                        tooltip: 'Change classroom',
                        onTap: onOpenClassroomPicker,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                  ],
                  Expanded(
                    flex: 9,
                    child: _HeaderFilterChip(
                      icon: LucideIcons.clock,
                      label: selectedShift,
                      tooltip: 'Switch shift',
                      onTap: () => onShiftChanged(
                          selectedShift == 'Shift-1' ? 'Shift-2' : 'Shift-1'),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    flex: 12,
                    child: _HeaderFilterChip(
                      icon: LucideIcons.calendar,
                      label: dateFormatted,
                      trailingIcon: dateLocked
                          ? LucideIcons.lock
                          : LucideIcons.chevronDown,
                      tooltip: dateLocked ? 'Locked to today' : 'Select date',
                      highlight: true,
                      onTap: onSelectDate,
                    ),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
          ],
        ),
      ),
    );
  }
}

/// Segment pill tab for Students / Teachers mode
class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = isSelected ? AbmTokens.onBrand : AbmTokens.muted;
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: title,
      borderRadius: AbmTokens.brFull,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AbmTokens.brand : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: AbmTokens.s8),
            Text(
              title,
              style: AbmType.name.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact header filter chip
class _HeaderFilterChip extends StatelessWidget {
  const _HeaderFilterChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailingIcon = LucideIcons.chevronDown,
    this.tooltip,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final IconData? trailingIcon;
  final String? tooltip;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final fg = highlight ? AbmTokens.brand : AbmTokens.ink;
    final chip = AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: tooltip ?? label,
      borderRadius: AbmTokens.br8,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
        decoration: BoxDecoration(
          color: highlight ? AbmTokens.brandSoft : AbmTokens.fill,
          borderRadius: AbmTokens.br8,
          border: highlight ? Border.all(color: AbmTokens.brand.withValues(alpha: 0.4)) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: AbmTokens.s4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w600),
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: AbmTokens.s4),
              Icon(trailingIcon, size: 13, color: AbmTokens.muted),
            ],
          ],
        ),
      ),
    );

    return tooltip != null ? Tooltip(message: tooltip!, child: chip) : chip;
  }
}

/// Control bar with Search input, interactive status tabs, and attendance progress
class _AttendanceControlBar extends StatelessWidget {
  const _AttendanceControlBar({
    this.isTeacher = false,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.totalCount,
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
    required this.selectedFilter,
    required this.onFilterSelected,
    this.onMarkAllPresent,
  });

  final bool isTeacher;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final int totalCount;
  final int presentCount;
  final int lateCount;
  final int absentCount;
  final String selectedFilter;
  final ValueChanged<String> onFilterSelected;
  final VoidCallback? onMarkAllPresent;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AbmTokens.canvas,
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s8),
      child: Column(
        children: [
          // Search
          Container(
            height: 44,
            decoration: const BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
            ),
            child: TextField(
              onChanged: onSearchChanged,
              controller: TextEditingController.fromValue(
                TextEditingValue(
                  text: searchQuery,
                  selection: TextSelection.collapsed(offset: searchQuery.length),
                ),
              ),
              style: AbmType.body,
              decoration: InputDecoration(
                isDense: true,
                hintText: isTeacher
                    ? 'Search staff or ID'
                    : 'Search name or roll no.',
                hintStyle: AbmType.secondary,
                prefixIcon:
                    const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                        onPressed: () => onSearchChanged(''),
                        visualDensity: VisualDensity.compact,
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: AbmTokens.s12, vertical: 12),
              ),
            ),
          ),

          const SizedBox(height: AbmTokens.s12),

          // Filter tabs + Mark-all-present
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _StatusFilterTab(
                        label: isTeacher ? 'All staff' : 'All',
                        count: totalCount,
                        color: AbmTokens.brand,
                        isSelected: selectedFilter == 'All',
                        onTap: () => onFilterSelected('All'),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      _StatusFilterTab(
                        label: 'Present',
                        count: presentCount,
                        color: AbmTokens.success,
                        isSelected: selectedFilter == 'Present',
                        onTap: () => onFilterSelected('Present'),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      _StatusFilterTab(
                        label: 'Late',
                        count: lateCount,
                        color: AbmTokens.warning,
                        isSelected: selectedFilter == 'Late',
                        onTap: () => onFilterSelected('Late'),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      _StatusFilterTab(
                        label: 'Absent',
                        count: absentCount,
                        color: AbmTokens.danger,
                        isSelected: selectedFilter == 'Absent',
                        onTap: () => onFilterSelected('Absent'),
                      ),
                    ],
                  ),
                ),
              ),
              if (onMarkAllPresent != null) ...[
                const SizedBox(width: AbmTokens.s8),
                AbmPressable(
                  onTap: onMarkAllPresent,
                  haptic: true,
                  semanticLabel: 'Mark all present',
                  borderRadius: AbmTokens.br8,
                  child: Container(
                    height: 36,
                    padding:
                        const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                    decoration: const BoxDecoration(
                      color: AbmTokens.successSoft,
                      borderRadius: AbmTokens.br8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.checkCheck,
                            size: 15, color: AbmTokens.success),
                        const SizedBox(width: AbmTokens.s4),
                        Text('All present',
                            style: AbmType.tiny.copyWith(
                                color: AbmTokens.success,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),

          // Segmented progress bar
          if (totalCount > 0) ...[
            const SizedBox(height: AbmTokens.s12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 4,
                child: Row(
                  children: [
                    if (presentCount > 0)
                      Expanded(flex: presentCount, child: Container(color: AbmTokens.success)),
                    if (lateCount > 0)
                      Expanded(flex: lateCount, child: Container(color: AbmTokens.warning)),
                    if (absentCount > 0)
                      Expanded(flex: absentCount, child: Container(color: AbmTokens.danger)),
                    if (totalCount - presentCount - lateCount - absentCount > 0)
                      Expanded(
                        flex: totalCount - presentCount - lateCount - absentCount,
                        child: Container(color: AbmTokens.hairline),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Filter tab chip with badge count
class _StatusFilterTab extends StatelessWidget {
  const _StatusFilterTab({
    required this.label,
    required this.count,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.brFull,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
        decoration: BoxDecoration(
          color: isSelected ? color : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AbmType.tiny.copyWith(
                color: isSelected ? AbmTokens.onBrand : AbmTokens.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: AbmTokens.s8),
            Text(
              '$count',
              style: AbmType.tiny.copyWith(
                color: isSelected ? AbmTokens.onBrand : color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Redesigned Student / Teacher attendance card
class _AttendanceCard extends ConsumerWidget {
  const _AttendanceCard({
    super.key,
    required this.record,
    required this.classroom,
    required this.date,
    required this.shift,
    required this.academicYear,
  });

  final AttendanceModel record;
  final String? classroom;
  final DateTime date;
  final String shift;
  final String academicYear;

  Color _getStatusAccentColor(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return AbmTokens.success;
      case AttendanceStatus.late:
        return AbmTokens.warning;
      case AttendanceStatus.absent:
        return AbmTokens.danger;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isMobile = context.isMobile;
    final isTeacher =
        record.teacherId != null && record.teacherId!.isNotEmpty;
    final name = isTeacher
        ? (record.teacherName ?? 'Unknown Teacher')
        : (record.studentName ?? 'Unknown Student');
    final statusColor = _getStatusAccentColor(record.status);

    final statusSwitch = _StatusSwitch(
      status: record.status,
      expand: isMobile,
      onChanged: (newStatus) {
        final targetId = isTeacher ? record.teacherId! : record.studentId!;
        ref
            .read(
              attendanceControllerProvider(
                date: date,
                classroom: isTeacher ? null : classroom,
                type: isTeacher ? 'Teacher' : 'Student',
                shift: shift,
                academicYear: academicYear,
              ).notifier,
            )
            .updateStatus(
              targetId,
              newStatus,
              type: isTeacher ? 'Teacher' : 'Student',
            );
      },
    );

    final info = Row(
      children: [
        // Status-tinted initial avatar
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Text(
            name.isNotEmpty ? name[0].toUpperCase() : '?',
            style: AbmType.name.copyWith(color: statusColor),
          ),
        ),
        const SizedBox(width: AbmTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(name,
                  style: AbmType.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              isTeacher ? _teacherSub() : _studentSub(),
            ],
          ),
        ),
        if (!isMobile) ...[const SizedBox(width: AbmTokens.s12), statusSwitch],
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: const BoxDecoration(border: AbmTokens.hairTop),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          info,
          if (isMobile) ...[
            const SizedBox(height: AbmTokens.s12),
            statusSwitch,
          ],
        ],
      ),
    );
  }

  Widget _studentSub() => Text(
        'Adm: ${record.admissionNumber?.isNotEmpty == true ? record.admissionNumber : record.studentId ?? 'N/A'}',
        style: AbmType.tiny,
      );

  Widget _teacherSub() {
    final emp = record.employeeId?.isNotEmpty == true ? record.employeeId! : '—';
    final ct = record.createdAt;
    final timeStr = ct != null
        ? ' · ${DateFormat('h:mm a').format(ct.add(const Duration(hours: 3)))}'
        : '';
    final notMarked = record.id == null || record.id!.isEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text('ID: $emp$timeStr',
              style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (notMarked) ...[
          const SizedBox(width: AbmTokens.s8),
          const AbmStatusPill(label: 'Pending', color: AbmTokens.warning),
        ],
      ],
    );
  }
}

/// Segmented Present / Late / Absent control. Large and labelled; on mobile it
/// expands full-width (thumb reach), on desktop it sits compact inline.
class _StatusSwitch extends StatelessWidget {
  const _StatusSwitch({
    required this.status,
    required this.onChanged,
    this.expand = false,
  });

  final AttendanceStatus status;
  final ValueChanged<AttendanceStatus> onChanged;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      _StatusButton(
        label: 'Present',
        icon: LucideIcons.check,
        activeColor: AbmTokens.success,
        isSelected: status == AttendanceStatus.present,
        expand: expand,
        onTap: () => onChanged(AttendanceStatus.present),
      ),
      _StatusButton(
        label: 'Late',
        icon: LucideIcons.clock,
        activeColor: AbmTokens.warning,
        isSelected: status == AttendanceStatus.late,
        expand: expand,
        onTap: () => onChanged(AttendanceStatus.late),
      ),
      _StatusButton(
        label: 'Absent',
        icon: LucideIcons.x,
        activeColor: AbmTokens.danger,
        isSelected: status == AttendanceStatus.absent,
        expand: expand,
        onTap: () => onChanged(AttendanceStatus.absent),
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (var i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: AbmTokens.s4),
            expand ? Expanded(child: buttons[i]) : buttons[i],
          ],
        ],
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  const _StatusButton({
    required this.label,
    required this.icon,
    required this.activeColor,
    required this.isSelected,
    required this.onTap,
    this.expand = false,
  });

  final String label;
  final IconData icon;
  final Color activeColor;
  final bool isSelected;
  final VoidCallback onTap;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br8,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        height: 44,
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: AbmTokens.br8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: isSelected ? AbmTokens.onBrand : AbmTokens.muted),
            const SizedBox(width: AbmTokens.s4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AbmType.tiny.copyWith(
                  color: isSelected ? AbmTokens.onBrand : AbmTokens.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating / Docked Bottom Action & Summary Bar
class _AttendanceBottomBar extends StatelessWidget {
  const _AttendanceBottomBar({
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
    required this.totalCount,
    required this.saving,
    required this.onDownload,
    required this.onSave,
  });

  final int presentCount;
  final int lateCount;
  final int absentCount;
  final int totalCount;
  final bool saving;
  final VoidCallback onDownload;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobile;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AbmTokens.s16,
        AbmTokens.s12,
        AbmTokens.s16,
        bottomInset > 0 ? bottomInset + 4 : AbmTokens.s12,
      ),
      decoration: const BoxDecoration(
        color: AbmTokens.canvas,
        border: AbmTokens.hairTop,
      ),
      child: Row(
        children: [
          // Counts summary
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('$totalCount', style: AbmType.name),
                    Text(' listed', style: AbmType.secondary),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const _Dot(AbmTokens.success),
                    const SizedBox(width: AbmTokens.s4),
                    Text('$presentCount',
                        style: AbmType.tiny.copyWith(
                            color: AbmTokens.success, fontWeight: FontWeight.w700)),
                    if (lateCount > 0) ...[
                      const SizedBox(width: AbmTokens.s12),
                      const _Dot(AbmTokens.warning),
                      const SizedBox(width: AbmTokens.s4),
                      Text('$lateCount',
                          style: AbmType.tiny.copyWith(
                              color: AbmTokens.warning,
                              fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(width: AbmTokens.s12),
                    const _Dot(AbmTokens.danger),
                    const SizedBox(width: AbmTokens.s4),
                    Text('$absentCount',
                        style: AbmType.tiny.copyWith(
                            color: AbmTokens.danger, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: AbmTokens.s12),

          AbmIconButton(
            icon: LucideIcons.download,
            tooltip: 'Export',
            onTap: onDownload,
          ),

          const SizedBox(width: AbmTokens.s8),

          SizedBox(
            width: isMobile ? 150 : 185,
            child: AbmButton(
              label: saving ? 'Saving…' : 'Save records',
              icon: saving ? null : LucideIcons.checkCheck,
              expand: true,
              onPressed: saving ? null : onSave,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small status dot for the save-bar counts.
class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}
