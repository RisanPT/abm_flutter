import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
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
import 'package:abm_madrasa/shared/widgets/abm_page_header.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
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
                child: const Text('Turn Off Now', style: TextStyle(color: Color(0xFFB91C1C))),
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
    final colors = context.colors;
    final studentsAsync = ref.watch(studentControllerProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: CustomScrollView(
        controller: _scrollController,
        slivers: [
          SliverToBoxAdapter(
            child: ABMPageHeader(
              title: 'Student Directory',
              subtitle: studentsAsync.maybeWhen(
                data: (s) => selectedStatus == 'active'
                    ? '${s.total} active students'
                    : selectedStatus == 'inactive'
                        ? '${s.total} inactive students'
                        : '${s.total} students',
                orElse: () => 'Manage all enrolled students',
              ),
              showBackButton: false,
              actions: context.isMobile
                  ? [
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.refreshCw, color: Colors.white, size: 20),
                          tooltip: 'Refresh',
                          onPressed: () => ref.read(studentControllerProvider.notifier).refresh(),
                        ),
                      ),
                      const Gap(6),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: PopupMenuButton<String>(
                          icon: const Icon(LucideIcons.moreVertical, color: Colors.white, size: 20),
                          tooltip: 'More actions',
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          onSelected: (val) {
                            if (val == 'bulk') context.push(RouteNames.bulkAddStudents);
                            if (val == 'promote') _handlePromoteStudents(context);
                            if (val == 'editWindow') _handleEditWindowDialog();
                            if (val == 'exportPdf') _handleExportDirectory(asExcel: false);
                            if (val == 'exportExcel') _handleExportDirectory(asExcel: true);
                          },
                          itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'bulk',
                                child: Row(children: [
                                  Icon(LucideIcons.table, size: 18, color: Color(0xFF163D32)),
                                  Gap(10),
                                  Text('Bulk Import CSV'),
                                ]),
                              ),
                              const PopupMenuItem(
                                value: 'promote',
                                child: Row(children: [
                                  Icon(LucideIcons.arrowUpCircle, size: 18, color: Color(0xFF163D32)),
                                  Gap(10),
                                  Text('Promote Students'),
                                ]),
                              ),
                              if (_isAdminRole(ref.read(authControllerProvider).value?.role))
                                const PopupMenuItem(
                                  value: 'editWindow',
                                  child: Row(children: [
                                    Icon(LucideIcons.userCheck, size: 18, color: Color(0xFF163D32)),
                                    Gap(10),
                                    Text('Student Self-Edit Window'),
                                  ]),
                                ),
                              const PopupMenuItem(
                                value: 'exportPdf',
                                child: Row(children: [
                                  Icon(LucideIcons.fileText, size: 18, color: Color(0xFF163D32)),
                                  Gap(10),
                                  Text('Export PDF (Filtered)'),
                                ]),
                              ),
                              const PopupMenuItem(
                                value: 'exportExcel',
                                child: Row(children: [
                                  Icon(LucideIcons.fileSpreadsheet, size: 18, color: Color(0xFF15803D)),
                                  Gap(10),
                                  Text('Export Excel (Filtered)'),
                                ]),
                              ),
                            ],
                        ),
                      ),
                    ]
                  : [
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.refreshCw, color: Colors.white, size: 20),
                          tooltip: 'Refresh',
                          onPressed: () => ref.read(studentControllerProvider.notifier).refresh(),
                        ),
                      ),
                      const Gap(8),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.table, color: Colors.white, size: 20),
                          tooltip: 'Bulk Add / Import CSV',
                          onPressed: () => context.push(RouteNames.bulkAddStudents),
                        ),
                      ),
                      const Gap(8),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.arrowUpCircle, color: Colors.white, size: 20),
                          tooltip: 'Promote Eligible Students',
                          onPressed: () => _handlePromoteStudents(context),
                        ),
                      ),
                      if (_isAdminRole(ref.watch(authControllerProvider).value?.role)) ...[
                        const Gap(8),
                        Container(
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                          child: IconButton(
                            icon: const Icon(LucideIcons.userCheck, color: Colors.white, size: 20),
                            onPressed: _handleEditWindowDialog,
                            tooltip: 'Student Self-Edit Window (2-Week Correction)',
                          ),
                        ),
                      ],
                      const Gap(8),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.fileText, color: Colors.white, size: 20),
                          onPressed: () => _handleExportDirectory(asExcel: false),
                          tooltip: 'Export PDF (Filtered)',
                        ),
                      ),
                      const Gap(8),
                      Container(
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), shape: BoxShape.circle),
                        child: IconButton(
                          icon: const Icon(LucideIcons.fileSpreadsheet, color: Colors.white, size: 20),
                          onPressed: () => _handleExportDirectory(asExcel: true),
                          tooltip: 'Export Excel (Filtered)',
                        ),
                      ),
                    ],
              bottomChild: StudentSearchField(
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
              backgroundColor: colors.primary,
              child: const Icon(LucideIcons.plus, color: Colors.white),
            )
          : FloatingActionButton.extended(
              heroTag: 'addStudentFab',
              onPressed: () => context.push(RouteNames.addStudent),
              backgroundColor: colors.primary,
              icon: const Icon(LucideIcons.plus, color: Colors.white),
              label: const Text('Add Student', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
    final colors = context.colors;
    final classroomsAsync = ref.watch(classroomControllerProvider);

    return SliverToBoxAdapter(
      child: classroomsAsync.when(
        data: (classes) {
          final filterOptions = ['All', ...classes.map((c) => c.name)];
          final shiftOptions = ['All', 'Shift-1', 'Shift-2'];
          
          return Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Show EVERY class at once (wrapping to new rows) so none get
                // cut off / hidden off-screen the way a horizontal scroll did.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: filterOptions.map((c) {
                      final isSelected = (selectedClass ?? 'All') == c;
                      return FilterChip(
                        label: Text(c),
                        selected: isSelected,
                        onSelected: (val) {
                          setState(() => selectedClass = c == 'All' ? null : c);
                          ref.read(studentControllerProvider.notifier).filter(selectedClass, selectedShift);
                        },
                        backgroundColor: colors.white,
                        selectedColor: colors.primary.withValues(alpha: 0.1),
                        checkmarkColor: colors.primary,
                        labelStyle: TextStyle(
                          color: isSelected ? const Color(0xFF163D32) : const Color(0xFF3B4C45),
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: isSelected ? colors.primary : colors.border),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const Gap(8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: shiftOptions.map((s) {
                      final isSelected = (selectedShift ?? 'All') == s;
                      return Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: FilterChip(
                          label: Text(s),
                          selected: isSelected,
                          onSelected: (val) {
                            setState(() => selectedShift = s == 'All' ? null : s);
                            ref.read(studentControllerProvider.notifier).filter(selectedClass, selectedShift);
                          },
                          backgroundColor: colors.white,
                          selectedColor: colors.primary.withValues(alpha: 0.1),
                          checkmarkColor: colors.primary,
                          labelStyle: TextStyle(
                            color: isSelected ? const Color(0xFF163D32) : const Color(0xFF3B4C45),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: isSelected ? colors.primary : colors.border),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const Gap(8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: const [('active', 'Active'), ('inactive', 'Inactive'), ('all', 'All')].map((opt) {
                      final isSelected = selectedStatus == opt.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: FilterChip(
                          label: Text(opt.$2),
                          selected: isSelected,
                          onSelected: (val) {
                            setState(() => selectedStatus = opt.$1);
                            ref.read(studentControllerProvider.notifier).setStatus(opt.$1);
                          },
                          backgroundColor: colors.white,
                          selectedColor: colors.primary.withValues(alpha: 0.1),
                          checkmarkColor: colors.primary,
                          labelStyle: TextStyle(
                            color: isSelected ? const Color(0xFF163D32) : const Color(0xFF3B4C45),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: isSelected ? colors.primary : colors.border),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text(friendlyErrorMessage(err))),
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
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(filtering ? LucideIcons.filterX : LucideIcons.users,
                        size: 48, color: context.colors.textSecondary),
                    const Gap(12),
                    Text(
                      filtering ? 'No students match these filters' : 'No students yet',
                      style: context.typography.bodyLargeSemiBold.copyWith(color: context.colors.textPrimary),
                    ),
                    const Gap(6),
                    Text(
                      filtering
                          ? 'Try clearing the class, shift or status filters.'
                          : 'Tap "Add Student" to enroll your first student.',
                      textAlign: TextAlign.center,
                      style: context.typography.bodyMedium.copyWith(color: context.colors.textSecondary),
                    ),
                    const Gap(16),
                    if (filtering)
                      OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            selectedClass = null;
                            selectedShift = null;
                            selectedStatus = 'active';
                          });
                          ref.read(studentControllerProvider.notifier).filter(null, null);
                          ref.read(studentControllerProvider.notifier).setStatus('active');
                        },
                        icon: const Icon(LucideIcons.x, size: 16),
                        label: const Text('Clear filters'),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: () => context.push(RouteNames.addStudent),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Add Student'),
                      ),
                  ],
                ),
              ),
            ),
          );
        }
        return SliverMainAxisGroup(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 420,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 86,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => StudentCard(student: students[index]),
                  childCount: students.length,
                ),
              ),
            ),
            // Space so the last row clears the sticky footer + FAB.
            SliverToBoxAdapter(child: SizedBox(height: context.isMobile ? 88 : 24)),
          ],
        );
      },
      loading: () => const SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
      error: (err, _) => SliverFillRemaining(child: Center(child: Text(friendlyErrorMessage(err)))),
    );
  }

  /// Pagination pinned at the bottom of the screen — always visible, so you can
  /// change page without scrolling to the end of the list.
  Widget _buildPaginationFooter(BuildContext context, AsyncValue<StudentListState> studentsAsync) {
    final s = studentsAsync.value;
    if (s == null || s.items.isEmpty || s.totalPages <= 1) return const SizedBox.shrink();
    final colors = context.colors;
    return Material(
      elevation: 8,
      color: colors.background,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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
              const Gap(4),
              Text('${s.total} students · 25 per page',
                  style: context.typography.bodySmall.copyWith(color: colors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }
}

