import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/core/utils/file_export_helper.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/students/data/student_portal_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/features/students/presentation/student_controller.dart';
import 'package:abm_madrasa/features/students/presentation/widgets/student_list_widgets.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart' show AbmPaginationBar;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class StudentListScreen extends ConsumerStatefulWidget {
  final String? initialClass;
  const StudentListScreen({super.key, this.initialClass});

  @override
  ConsumerState<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends ConsumerState<StudentListScreen> {
  String? selectedClass;
  String? selectedShift;
  String selectedStatus = 'active'; // 'active' | 'inactive' | 'all'
  final _scrollController = ScrollController();

  bool _isAdminRole(String? role) =>
      role == AppRoles.headMaster ||
      role == AppRoles.principal ||
      role == AppRoles.itAdmin ||
      role == AppRoles.superAdmin;

  @override
  void initState() {
    super.initState();
    if (widget.initialClass != null) {
      selectedClass = widget.initialClass;
      Future.microtask(() {
        ref.read(studentControllerProvider.notifier).filter(selectedClass, selectedShift);
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  // Jump to a page and scroll back to the top of the grid.
  void _goToPage(int page) {
    ref.read(studentControllerProvider.notifier).goToPage(page);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  String _activeFilterSummary() {
    final parts = <String>[
      selectedClass ?? 'All Classes',
      ?selectedShift,
      selectedStatus == 'active'
          ? 'Active'
          : (selectedStatus == 'inactive' ? 'Inactive' : 'All Statuses'),
    ];
    final q = ref.read(studentControllerProvider.notifier).query;
    if (q != null && q.isNotEmpty) parts.add('Search: "$q"');
    return parts.join(' · ');
  }

  // Export all students matching the active class/shift/status/search filters.
  Future<void> _handleExportDirectory({required bool asExcel}) async {
    try {
      final students = await ref.read(studentControllerProvider.notifier).fetchAllFiltered();
      if (!mounted) return;
      if (students.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No students match the current filter to export.')),
        );
        return;
      }
      final filterLabel = _activeFilterSummary();
      if (asExcel) {
        await _exportStudentsExcel(students, filterLabel: filterLabel);
      } else {
        await _exportStudentsPdf(students, filterLabel: filterLabel);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  Future<void> _exportStudentsExcel(List<StudentModel> students, {required String filterLabel}) async {
    final workbook = Excel.createExcel();
    final sheet = workbook['Students'];
    workbook.setDefaultSheet('Students');
    for (final k in workbook.sheets.keys.toList()) {
      if (k != 'Students') workbook.delete(k);
    }

    sheet.appendRow([TextCellValue('Student Directory Report'), TextCellValue(filterLabel)]);
    sheet.appendRow([TextCellValue('Total Students'), IntCellValue(students.length)]);
    sheet.appendRow([TextCellValue('')]);
    sheet.appendRow([
      TextCellValue('#'),
      TextCellValue('Student ID'),
      TextCellValue('Full Name'),
      TextCellValue('Gender'),
      TextCellValue('Class'),
      TextCellValue('Shift'),
      TextCellValue('Guardian Name'),
      TextCellValue('Parent Contact'),
      TextCellValue('Father WhatsApp'),
      TextCellValue('Mother WhatsApp'),
      TextCellValue('Guardian Iqama ID'),
      TextCellValue('Address'),
    ]);

    for (var i = 0; i < students.length; i++) {
      final s = students[i];
      sheet.appendRow([
        IntCellValue(i + 1),
        TextCellValue(s.admissionNumber),
        TextCellValue(s.fullName),
        TextCellValue(s.gender.name),
        TextCellValue(s.classroom),
        TextCellValue(s.shift ?? '—'),
        TextCellValue(s.guardianName),
        TextCellValue(s.guardianContact),
        TextCellValue(s.fatherWhatsapp ?? ''),
        TextCellValue(s.motherWhatsapp ?? ''),
        TextCellValue(s.parentIqamaId ?? ''),
        TextCellValue(s.address),
      ]);
    }

    final bytes = workbook.encode();
    if (bytes == null || !mounted) return;
    final tag = '${selectedClass ?? 'All_Classes'}_${selectedShift ?? 'All_Shifts'}_$selectedStatus'
        .replaceAll(RegExp(r'[^\w\-]+'), '_');
    await exportFileBytes(
      context: context,
      bytes: bytes,
      filename: 'Students_$tag.xlsx',
      mimeType: kExcelMimeType,
      shareText: 'Student Directory ($filterLabel)',
    );
  }

  Future<void> _handleEditWindowDialog() async {
    final repo = ref.read(studentPortalRepositoryProvider);
    try {
      final win = await repo.getProfileEditWindow();
      if (!mounted) return;
      final res = await showDialog<({bool enabled, int? days})?>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Student Self-Edit Window'),
          content: Text(
            win.enabled
                ? 'Currently OPEN${win.until != null ? ' until ${win.until!.toLocal().toString().substring(0, 10)}' : ''}. Students can correct their own name spelling, DOB, phone numbers, address & photo.'
                : 'Currently CLOSED. Students cannot edit their profile details.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (win.enabled)
              TextButton(
                onPressed: () => Navigator.pop(ctx, (enabled: false, days: null)),
                child: Text('Turn Off Now', style: AbmType.body.copyWith(color: AbmTokens.danger)),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, (enabled: true, days: 14)),
              child: Text(win.enabled ? 'Reset 14 Days' : 'Open for 14 Days'),
            ),
          ],
        ),
      );
      if (res != null) {
        final next = await repo.setProfileEditWindow(enabled: res.enabled, days: res.days);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.enabled ? 'Student profile editing opened for 14 days.' : 'Student profile editing closed.'),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  Future<void> _exportStudentsPdf(List<StudentModel> students, {required String filterLabel}) async {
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
        pageFormat: PdfPageFormat.a4.landscape,
        theme: pw.ThemeData.withFont(base: sans, bold: sansBold, fontFallback: [?arReg, ?arBold]),
        margin: const pw.EdgeInsets.all(20),
        build: (context) => [
          pw.Text('Student Directory Report', style: pw.TextStyle(font: sansBold, fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          pw.Text('$filterLabel  ·  Total Students: ${students.length}', style: pw.TextStyle(font: sans, fontSize: 10)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1B3D2F)),
            headerStyle: pw.TextStyle(font: sansBold, fontSize: 9.5, color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            cellStyle: pw.TextStyle(font: sans, fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            headers: ['Student ID', 'Full Name', 'Gender', 'Class', 'Shift', 'Parent Contact', 'Address'],
            data: students.map((s) => [
              s.admissionNumber,
              s.fullName,
              s.gender.name,
              s.classroom,
              s.shift ?? '—',
              s.guardianContact,
              s.address,
            ]).toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentControllerProvider);
    final subtitle = studentsAsync.maybeWhen(
      data: (s) => selectedStatus == 'active'
          ? '${s.total} active students'
          : selectedStatus == 'inactive'
              ? '${s.total} inactive students'
              : '${s.total} students',
      orElse: () => 'Manage all enrolled students',
    );

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Student Directory',
        subtitle: subtitle,
        actions: [
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh',
            onTap: () => ref.read(studentControllerProvider.notifier).refresh(),
          ),
          AbmIconButton(
            icon: LucideIcons.moreVertical,
            tooltip: 'More actions',
            onTap: () => _openMoreActions(context),
          ),
        ],
      ),
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 0),
              child: StudentSearchField(
                onChanged: (val) => ref.read(studentControllerProvider.notifier).search(val),
              ),
            ),
          ),
          _buildFilters(context),
          _buildStudentContent(context, studentsAsync),
        ],
      ),
      bottomNavigationBar: _buildPaginationFooter(context, studentsAsync),
      floatingActionButton: context.isMobile
          ? FloatingActionButton(
              heroTag: 'addStudentFab',
              onPressed: () => context.push(RouteNames.addStudent),
              backgroundColor: AbmTokens.brand,
              child: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
            )
          : FloatingActionButton.extended(
              heroTag: 'addStudentFab',
              onPressed: () => context.push(RouteNames.addStudent),
              backgroundColor: AbmTokens.brand,
              icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
              label: Text('Add Student', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
            ),
    );
  }

  // All directory-level actions in one flat sheet, keeping every feature reachable.
  void _openMoreActions(BuildContext context) {
    final isAdmin = _isAdminRole(ref.read(authControllerProvider).value?.role);
    showAbmSheet(
      context,
      title: 'Student Directory',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AbmListRow(
            leading: const Icon(LucideIcons.table, size: 22, color: AbmTokens.ink),
            title: 'Bulk Import CSV',
            onTap: () {
              Navigator.pop(context);
              context.push(RouteNames.bulkAddStudents);
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.arrowUpCircle, size: 22, color: AbmTokens.ink),
            title: 'Promote Students',
            onTap: () {
              Navigator.pop(context);
              _handlePromoteStudents(context);
            },
          ),
          if (isAdmin) ...[
            const AbmHairline(indent: 52),
            AbmListRow(
              leading: const Icon(LucideIcons.userCheck, size: 22, color: AbmTokens.ink),
              title: 'Student Self-Edit Window',
              onTap: () {
                Navigator.pop(context);
                _handleEditWindowDialog();
              },
            ),
          ],
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.fileText, size: 22, color: AbmTokens.ink),
            title: 'Export PDF (Filtered)',
            onTap: () {
              Navigator.pop(context);
              _handleExportDirectory(asExcel: false);
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.fileSpreadsheet, size: 22, color: AbmTokens.success),
            title: 'Export Excel (Filtered)',
            onTap: () {
              Navigator.pop(context);
              _handleExportDirectory(asExcel: true);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _handlePromoteStudents(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Promotion'),
        content: const Text('Are you sure you want to promote all students who have "Passed" their evaluation? This will increment their grade level.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Promote')),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final messenger = ScaffoldMessenger.of(context);
      try {
        final count = await ref.read(studentRepositoryProvider).promoteStudents();
        if (mounted) {
          messenger.showSnackBar(SnackBar(content: Text('Successfully promoted $count students.')));
          ref.read(studentControllerProvider.notifier).refresh();
        }
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
        }
      }
    }
  }

  Widget _buildFilters(BuildContext context) {
    final classroomsAsync = ref.watch(classroomControllerProvider);

    return SliverToBoxAdapter(
      child: classroomsAsync.when(
        data: (classes) {
          final filterOptions = ['All', ...classes.map((c) => c.name)];
          final shiftOptions = ['All', 'Shift-1', 'Shift-2'];

          return Padding(
            padding: const EdgeInsets.fromLTRB(0, AbmTokens.s16, 0, AbmTokens.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Show EVERY class at once (wrapping to new rows) so none get
                // cut off / hidden off-screen the way a horizontal scroll did.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
                  child: Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: filterOptions.map((c) {
                      final isSelected = (selectedClass ?? 'All') == c;
                      return AbmChip(
                        label: c,
                        selected: isSelected,
                        onTap: () {
                          setState(() => selectedClass = c == 'All' ? null : c);
                          ref.read(studentControllerProvider.notifier).filter(selectedClass, selectedShift);
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AbmTokens.s8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
                  child: Row(
                    children: shiftOptions.map((s) {
                      final isSelected = (selectedShift ?? 'All') == s;
                      return Padding(
                        padding: const EdgeInsets.only(right: AbmTokens.s8),
                        child: AbmChip(
                          label: s,
                          selected: isSelected,
                          onTap: () {
                            setState(() => selectedShift = s == 'All' ? null : s);
                            ref.read(studentControllerProvider.notifier).filter(selectedClass, selectedShift);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AbmTokens.s8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
                  child: Row(
                    children: const [('active', 'Active'), ('inactive', 'Inactive'), ('all', 'All')].map((opt) {
                      final isSelected = selectedStatus == opt.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: AbmTokens.s8),
                        child: AbmChip(
                          label: opt.$2,
                          selected: isSelected,
                          onTap: () {
                            setState(() => selectedStatus = opt.$1);
                            ref.read(studentControllerProvider.notifier).setStatus(opt.$1);
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Padding(
          padding: EdgeInsets.all(AbmTokens.s16),
          child: Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
        ),
        error: (err, _) => Padding(
          padding: AbmTokens.screenPad,
          child: Text(friendlyErrorMessage(err), style: AbmType.secondary),
        ),
      ),
    );
  }

  Widget _buildStudentContent(BuildContext context, AsyncValue<StudentListState> studentsAsync) {
    return studentsAsync.when(
      data: (s) {
        final students = s.items;
        if (students.isEmpty) {
          final filtering = selectedClass != null || selectedShift != null || selectedStatus != 'active';
          return SliverFillRemaining(
            hasScrollBody: false,
            child: filtering
                ? AbmEmpty(
                    icon: LucideIcons.filterX,
                    title: 'No students match these filters',
                    message: 'Try clearing the class, shift or status filters.',
                    actionLabel: 'Clear filters',
                    onAction: () {
                      setState(() {
                        selectedClass = null;
                        selectedShift = null;
                        selectedStatus = 'active';
                      });
                      ref.read(studentControllerProvider.notifier).filter(null, null);
                      ref.read(studentControllerProvider.notifier).setStatus('active');
                    },
                  )
                : AbmEmpty(
                    icon: LucideIcons.users,
                    title: 'No students yet',
                    message: 'Tap "Add Student" to enroll your first student.',
                    actionLabel: 'Add Student',
                    onAction: () => context.push(RouteNames.addStudent),
                  ),
          );
        }
        return SliverMainAxisGroup(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 420,
                  mainAxisSpacing: AbmTokens.s12,
                  crossAxisSpacing: AbmTokens.s12,
                  mainAxisExtent: 86,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => StudentCard(student: students[index]),
                  childCount: students.length,
                ),
              ),
            ),
            // Space so the last row clears the sticky footer + FAB.
            SliverToBoxAdapter(child: SizedBox(height: context.isMobile ? 88 : AbmTokens.s24)),
          ],
        );
      },
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: AbmTokens.s8),
          child: AbmListSkeleton(rows: 8),
        ),
      ),
      error: (err, _) => SliverFillRemaining(
        child: AbmError(
          message: friendlyErrorMessage(err),
          onRetry: () => ref.read(studentControllerProvider.notifier).refresh(),
        ),
      ),
    );
  }

  /// Pagination pinned at the bottom of the screen — always visible, so you can
  /// change page without scrolling to the end of the list.
  Widget _buildPaginationFooter(BuildContext context, AsyncValue<StudentListState> studentsAsync) {
    final s = studentsAsync.value;
    if (s == null || s.items.isEmpty || s.totalPages <= 1) return const SizedBox.shrink();
    return Container(
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairTop),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: AbmPaginationBar(
                    page: s.page,
                    totalPages: s.totalPages,
                    total: s.total,
                    loading: s.pageLoading,
                    onPage: _goToPage,
                  ),
                ),
              ),
              const SizedBox(height: AbmTokens.s4),
              Text('${s.total} students · 25 per page', style: AbmType.tiny),
            ],
          ),
        ),
      ),
    );
  }
}
