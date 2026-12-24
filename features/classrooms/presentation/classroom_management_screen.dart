import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/core/utils/class_sort.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';

import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/features/students/presentation/student_controller.dart';
import 'package:abm_madrasa/features/teachers/presentation/teacher_controller.dart';
import 'package:abm_madrasa/features/teachers/domain/teacher_model.dart';
import 'package:dio/dio.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/features/classrooms/presentation/widgets/classroom_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:abm_madrasa/features/classrooms/presentation/widgets/classroom_subjects_dialog.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:abm_madrasa/features/books/presentation/book_controller.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';

/// Token-styled [InputDecoration] for dialog fields (flat fill + hairline border).
InputDecoration _abmFieldDec({String? label, String? hint, String? helper, int? helperMaxLines}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: helperMaxLines,
      labelStyle: AbmType.secondary,
      helperStyle: AbmType.tiny,
      filled: true,
      fillColor: AbmTokens.fill,
      border: OutlineInputBorder(
        borderRadius: AbmTokens.br8,
        borderSide: const BorderSide(color: AbmTokens.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AbmTokens.br8,
        borderSide: const BorderSide(color: AbmTokens.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AbmTokens.br8,
        borderSide: const BorderSide(color: AbmTokens.brand),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
    );

class ClassroomManagementScreen extends ConsumerStatefulWidget {
  const ClassroomManagementScreen({super.key});

  @override
  ConsumerState<ClassroomManagementScreen> createState() => _ClassroomManagementScreenState();
}

class _ClassroomManagementScreenState extends ConsumerState<ClassroomManagementScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _exportClassroomsPdf(List<ClassroomModel> classrooms, List<StudentModel> students) async {
    final pdf = pw.Document();
    pw.Font? arReg;
    pw.Font? arBold;
    try {
      arReg = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
      arBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
    } catch (_) {}
    final sans = pw.Font.helvetica();
    final sansBold = pw.Font.helveticaBold();

    bool hasArabic(String s) => s.runes.any((r) => r >= 0x0600 && r <= 0x06FF);

    pw.Widget cell(String text, {bool bold = false, pw.Alignment align = pw.Alignment.centerLeft}) {
      final isAr = hasArabic(text);
      return pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        alignment: align,
        child: pw.Text(
          text,
          textDirection: isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          style: isAr
              ? pw.TextStyle(font: bold ? arBold : arReg, fontSize: 10, color: PdfColors.black)
              : pw.TextStyle(font: bold ? sansBold : sans, fontSize: 9.5, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal),
        ),
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
        build: (context) => [
          pw.Text('Classroom Occupancy Report', style: pw.TextStyle(font: sansBold, fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Text('Total Classrooms: ${classrooms.length}', style: pw.TextStyle(font: sans, fontSize: 10)),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.4),
              1: pw.FlexColumnWidth(1.0),
              2: pw.FlexColumnWidth(1.8),
              3: pw.FlexColumnWidth(0.9),
              4: pw.FlexColumnWidth(3.0),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1B3D2F)),
                children: [
                  for (final h in ['Class Name', 'Shift', 'Description', 'Students', 'Subjects'])
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                      child: pw.Text(h, style: pw.TextStyle(font: sansBold, fontSize: 9.5, color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
                    ),
                ],
              ),
              for (final c in classrooms)
                pw.TableRow(
                  children: [
                    cell(c.name, bold: true),
                    cell(c.shift),
                    cell(c.description ?? ''),
                    cell('${students.where((s) => s.classroom == c.name).length}', align: pw.Alignment.center),
                    cell(c.subjects.join('  •  ')),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    final classroomsAsync = ref.watch(classroomControllerProvider);
    final studentsAsync = ref.watch(allStudentsProvider);

    final user = ref.watch(authControllerProvider).value;
    final allowedModules = user != null ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role) : <String>{};
    final canEditAdmin = user?.role.canEditAdministration(allowedModules) ?? false;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Classroom Management',
        subtitle: 'Manage student sections and track occupancy across the madrasa.',
        actions: [
          if (classroomsAsync.hasValue && studentsAsync.hasValue)
            AbmIconButton(
              icon: LucideIcons.download,
              tooltip: 'Export PDF',
              onTap: () => _exportClassroomsPdf(classroomsAsync.value!, studentsAsync.value!),
            ),
        ],
      ),
      body: classroomsAsync.when(
        data: (classrooms) => studentsAsync.when(
          data: (students) => _buildGrid(context, ref, classrooms, students, canEditAdmin),
          loading: () => const AbmListSkeleton(),
          error: (e, _) => _errorView(ref, e),
        ),
        loading: () => const AbmListSkeleton(),
        error: (e, _) => _errorView(ref, e),
      ),
      floatingActionButton: canEditAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showAddClassDialog(context, ref),
              label: Text('Add Classroom', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
              icon: const Icon(LucideIcons.plus),
              backgroundColor: AbmTokens.brand,
              foregroundColor: AbmTokens.onBrand,
            )
          : null,
    );
  }

  /// A calm, actionable error state with a Retry — never a raw exception dump.
  Widget _errorView(WidgetRef ref, Object error) {
    return AbmError(
      message: _friendlyError(error),
      onRetry: () {
        ref.invalidate(classroomControllerProvider);
        ref.invalidate(allStudentsProvider);
        ref.invalidate(studentControllerProvider);
      },
    );
  }

  /// Turns a raw error (usually a Dio 4xx/5xx) into a short, human sentence.
  static String _friendlyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final m = data['message'].toString();
        if (m.contains('E11000') || m.toLowerCase().contains('duplicate')) {
          return 'A classroom with that name already exists — try a different name.';
        }
        return m;
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.connectionError:
          return 'Cannot reach the server. Check that the backend is running, then retry.';
        default:
          break;
      }
    }
    return 'Something went wrong. Please try again.';
  }

  Widget _buildGrid(BuildContext context, WidgetRef ref, List<ClassroomModel> classrooms, List<StudentModel> students, bool canEdit) {
    final booksState = ref.watch(bookControllerProvider);
    // Register order: pre-primary (incl. UKG) first, then numbered standards.
    final sorted = sortByClassName<ClassroomModel>(classrooms, (c) => c.name);

    if (sorted.isEmpty) {
      return AbmEmpty(
        icon: LucideIcons.layers,
        title: 'No classrooms yet',
        message: canEdit
            ? 'Tap "Add Classroom" to create your first section.'
            : 'Classrooms will appear here once they are added.',
      );
    }

    // Counts for the summary strip.
    final counts = {for (final c in sorted) c.name: students.where((s) => s.classroom == c.name).length};
    final totalStudents = counts.values.fold<int>(0, (a, b) => a + b);
    final avg = sorted.isEmpty ? 0 : (totalStudents / sorted.length).round();

    // One visible scrollbar over the whole page; compact, fixed-height cards in a
    // responsive grid so the list stays short and scrolls cleanly on web.
    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s4),
              child: _SummaryStrip(
                classrooms: sorted.length,
                students: totalStudents,
                avgPerClass: avg,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, 110),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 360,
                crossAxisSpacing: 20,
                mainAxisSpacing: 20,
                mainAxisExtent: 214,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final classroom = sorted[index];
                  final count = counts[classroom.name] ?? 0;
                  final classBooks = booksState.books.where((b) => b.grade.toLowerCase() == classroom.name.toLowerCase()).toList();
                  final classBooksValue = classBooks.fold<double>(0.0, (s, b) => s + b.price);
                  return ClassroomCard(
                    title: classroom.name,
                    studentCount: count,
                    booksCount: classBooks.length,
                    booksTotalValue: classBooksValue,
                    shift: classroom.shift,
                    classTeacherName: classroom.classTeacherName,
                    internalMarksEnabled: classroom.internalMarksEnabled,
                    onViewStudents: () => context.push(RouteNames.students, extra: classroom.name),
                    onViewBooks: () => context.push('${RouteNames.books}?grade=${Uri.encodeComponent(classroom.name)}'),
                    onEdit: canEdit ? () => _showRenameDialog(context, ref, classroom) : null,
                    onDelete: canEdit ? () => _confirmDelete(context, ref, classroom, count) : null,
                    onManageSubjects: canEdit
                        ? () => showDialog(
                              context: context,
                              builder: (context) => ClassroomSubjectsDialog(classroom: classroom),
                            )
                        : null,
                    onManageTimetable: () => context.push(RouteNames.timetable),
                  );
                },
                childCount: sorted.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showRenameDialog(BuildContext context, WidgetRef ref, ClassroomModel classroom) async {
    final ctrl = TextEditingController(text: classroom.name);
    String? selectedTeacherId = classroom.classTeacherId;
    bool internalEnabled = classroom.internalMarksEnabled;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setLocalState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
          title: Text('Edit Class', style: AbmType.section),
          content: SizedBox(
            width: dCtx.isMobile ? double.maxFinite : 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  style: AbmType.body,
                  decoration: _abmFieldDec(label: 'Class Name'),
                ),
                const SizedBox(height: AbmTokens.s12),
                _ClassTeacherDropdown(
                  value: selectedTeacherId,
                  onChanged: (v) => setLocalState(() => selectedTeacherId = v),
                ),
                const SizedBox(height: AbmTokens.s4),
                _InternalMarksSwitch(
                  value: internalEnabled,
                  onChanged: (v) => setLocalState(() => internalEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            AbmButton(
              label: 'Cancel',
              kind: AbmButtonKind.text,
              onPressed: () => Navigator.pop(dCtx),
            ),
            AbmButton(
              label: 'Save',
              onPressed: () => Navigator.pop(dCtx, true),
            ),
          ],
        ),
      ),
    );
    final newName = ctrl.text.trim();
    if (ok == true && newName.isNotEmpty) {
      try {
        await ref.read(classroomControllerProvider.notifier).renameClassroom(classroom.id, newName, classTeacherId: selectedTeacherId ?? '', internalMarksEnabled: internalEnabled);
        ref.invalidate(allStudentsProvider); // enrolled students were re-pointed
        ref.invalidate(studentControllerProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Class updated.')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
        }
      }
    }
    ctrl.dispose();
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, ClassroomModel classroom, int count) async {
    if (count > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Cannot delete "${classroom.name}" — $count student(s) are still enrolled. Move or remove them first.'),
      ));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
        title: Text('Delete Class', style: AbmType.section),
        content: Text('Delete "${classroom.name}"? This cannot be undone.', style: AbmType.body),
        actions: [
          AbmButton(
            label: 'Cancel',
            kind: AbmButtonKind.text,
            onPressed: () => Navigator.pop(dCtx),
          ),
          AbmButton(
            label: 'Delete',
            danger: true,
            onPressed: () => Navigator.pop(dCtx, true),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(classroomControllerProvider.notifier).deleteClassroom(classroom.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Class deleted.')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_friendlyError(e))));
        }
      }
    }
  }

  Future<void> _showAddClassDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    var selectedShift = 'Shift-1';
    String? selectedTeacherId;
    bool internalEnabled = true;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setLocalState) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
          title: Text('New Classroom Section', style: AbmType.section),
          content: SizedBox(
            width: dialogCtx.isMobile ? double.maxFinite : 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // First column — the section name.
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: nameController,
                        style: AbmType.body,
                        decoration: _abmFieldDec(label: 'Class Name', hint: 'e.g. Grade 1A'),
                        autofocus: true,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s16),
                    // Second column — the shift this section belongs to.
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        initialValue: selectedShift,
                        style: AbmType.body,
                        decoration: _abmFieldDec(label: 'Shift'),
                        items: const [
                          DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1')),
                          DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2')),
                        ],
                        onChanged: (value) => setLocalState(() => selectedShift = value ?? 'Shift-1'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s12),
                _ClassTeacherDropdown(
                  value: selectedTeacherId,
                  onChanged: (v) => setLocalState(() => selectedTeacherId = v),
                ),
                const SizedBox(height: AbmTokens.s4),
                _InternalMarksSwitch(
                  value: internalEnabled,
                  onChanged: (v) => setLocalState(() => internalEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            AbmButton(
              label: 'Cancel',
              kind: AbmButtonKind.text,
              onPressed: () => Navigator.pop(dialogCtx),
            ),
            AbmButton(
              label: 'Create',
              onPressed: () => Navigator.pop(dialogCtx, true),
            ),
          ],
        ),
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      try {
        await ref.read(classroomControllerProvider.notifier).addClassroom(nameController.text.trim(), shift: selectedShift, classTeacherId: selectedTeacherId, internalMarksEnabled: internalEnabled);
      } catch (e) {
        if (context.mounted) {
          String errMsg = friendlyErrorMessage(e);
          if (e is DioException) {
            final responseData = e.response?.data;
            if (responseData is Map && responseData['message'] != null) {
              errMsg = responseData['message'].toString();
            }
          }
          if (errMsg.contains('duplicate key error') || errMsg.contains('E11000')) {
            errMsg = 'Classroom with this name already exists';
          }
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errMsg)));
        }
      }
    }
    nameController.dispose();
  }
}

/// A compact at-a-glance strip above the classroom grid.
class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.classrooms, required this.students, required this.avgPerClass});
  final int classrooms;
  final int students;
  final int avgPerClass;

  @override
  Widget build(BuildContext context) {
    Widget cell(IconData icon, String value, String label, Color tint) => Expanded(
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tint.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
                child: Icon(icon, size: 19, color: tint),
              ),
              const SizedBox(width: AbmTokens.s8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(value, style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(label, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          cell(LucideIcons.layers, '$classrooms', 'Classrooms', AbmTokens.brand),
          _divider(),
          cell(LucideIcons.users, '$students', 'Students', AbmTokens.gold),
          _divider(),
          cell(LucideIcons.gauge, '$avgPerClass', 'Avg / class', AbmTokens.success),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 34, margin: const EdgeInsets.symmetric(horizontal: AbmTokens.s12), color: AbmTokens.hairline);
}

// Master switch for a class's internal (class + subject teacher) exam marks.
// Off = every exam of this class is external-only in mark entry and report cards
// (e.g. UKG). Matches Classroom.internalMarksEnabled on the backend.
class _InternalMarksSwitch extends StatelessWidget {
  const _InternalMarksSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text('Internal marks', style: AbmType.name),
      subtitle: Text(
        value
            ? 'Class & subject-teacher internals count on this class’s exams.'
            : 'External marks only (e.g. UKG) — internals hidden on exams & reports.',
        style: AbmType.secondary,
      ),
      activeThumbColor: AbmTokens.brand,
    );
  }
}

// Active-teacher dropdown for choosing a class's class teacher (null = None).
class _ClassTeacherDropdown extends ConsumerWidget {
  const _ClassTeacherDropdown({required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teachers = ref.watch(teacherListProvider('')).maybeWhen(
          data: (t) => t.where((x) => x.isActive).toList(),
          orElse: () => <TeacherModel>[],
        );
    final ids = teachers.map((t) => t.id).toSet();
    final safeValue = (value != null && ids.contains(value)) ? value : null;
    return DropdownButtonFormField<String>(
      initialValue: safeValue,
      isExpanded: true,
      style: AbmType.body,
      decoration: _abmFieldDec(
        label: 'Class Teacher',
        helper: 'Lets this teacher enter internal marks and approve the class results',
        helperMaxLines: 2,
      ),
      items: [
        const DropdownMenuItem<String>(value: null, child: Text('None')),
        ...teachers.map((t) => DropdownMenuItem<String>(
              value: t.id,
              child: Text(t.fullName, overflow: TextOverflow.ellipsis),
            )),
      ],
      onChanged: onChanged,
    );
  }
}
