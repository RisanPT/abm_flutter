import 'dart:async';
import 'dart:typed_data';
import 'package:abm_madrasa/core/error/error_utils.dart';

import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/teachers/data/teacher_repository.dart';
import 'package:abm_madrasa/features/teachers/domain/teacher_model.dart';
import 'package:abm_madrasa/features/teachers/presentation/teacher_controller.dart';
import 'package:abm_madrasa/features/timetable/presentation/timetable_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:intl_phone_field/phone_number.dart';
import 'package:intl_phone_field/countries.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// Token-styled InputDecoration for the form's non-ABMTextField inputs
// (dropdowns, phone fields, the date picker) — flat fill, hairline-free, br8.
InputDecoration _formFieldDecoration(String label, {IconData? icon}) {
  return InputDecoration(
    labelText: label,
    labelStyle: AbmType.secondary,
    filled: true,
    fillColor: AbmTokens.fill,
    isDense: true,
    prefixIcon: icon != null ? Icon(icon, size: 18, color: AbmTokens.muted) : null,
    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    focusedBorder: const OutlineInputBorder(
      borderRadius: AbmTokens.br8,
      borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
    ),
  );
}

// Shift accent + label for a teacher (Shift-1 brand, Shift-2 gold, dual success).
// [longLabel] uses the full "Shift 1 + Shift 2" wording used in the detail header.
(Color, String) _shiftTone(TeacherModel teacher, {bool longLabel = false}) {
  if (teacher.isDualShift) {
    return (AbmTokens.success, longLabel ? 'Shift 1 + Shift 2' : 'Shift 1 + 2');
  }
  if (teacher.hasShift1) return (AbmTokens.brand, 'Shift 1');
  if (teacher.hasShift2) return (AbmTokens.gold, 'Shift 2');
  return (AbmTokens.muted, 'No Shift');
}

class TeacherManagementScreen extends ConsumerStatefulWidget {
  const TeacherManagementScreen({super.key});

  @override
  ConsumerState<TeacherManagementScreen> createState() =>
      _TeacherManagementScreenState();
}

class _TeacherManagementScreenState extends ConsumerState<TeacherManagementScreen> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _query = '';
  String? _selectedTeacherId;
  String _selectedShiftFilter = 'All';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _exportTeachersPdf(List<TeacherModel> teachers) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Teacher Directory Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Total Teachers: ${teachers.length}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['Employee ID', 'Full Name', 'Title', 'Specialty', 'Email', 'Monthly Salary'],
            data: teachers.map((t) => [
              t.employeeId,
              t.fullName,
              t.title,
              t.specialty,
              t.email,
              'SAR ${t.monthlySalary.toStringAsFixed(2)}',
            ]).toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  List<TeacherModel> _filteredTeachers(List<TeacherModel> allItems) {
    return allItems.where((t) {
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final match = t.fullName.toLowerCase().contains(q) ||
            t.employeeId.toLowerCase().contains(q) ||
            t.email.toLowerCase().contains(q) ||
            t.specialty.toLowerCase().contains(q);
        if (!match) return false;
      }
      if (_selectedShiftFilter == 'Shift 1') {
        return !t.isNonTeachingStaff && t.hasShift1 && !t.isDualShift;
      } else if (_selectedShiftFilter == 'Shift 2') {
        return !t.isNonTeachingStaff && t.hasShift2 && !t.isDualShift;
      } else if (_selectedShiftFilter == 'Shift 1 + Shift 2') {
        return !t.isNonTeachingStaff && t.isDualShift;
      } else if (_selectedShiftFilter == 'Non-Teaching') {
        return t.isNonTeachingStaff;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    // Paginated directory (infinite scroll) for the current search query.
    final teachersAsync = ref.watch(teacherDirectoryProvider(_query));
    // Unfiltered full list drives the summary stats so the "Total Teachers"
    // count / payroll stay accurate even while the directory is filtered.
    final allTeachers = ref.watch(teacherListProvider('')).value;

    final dir = teachersAsync.value;
    final allItems = allTeachers ?? dir?.items ?? const <TeacherModel>[];
    final displayedTeachers = _filteredTeachers(allItems);

    final hPad = context.isMobile ? AbmTokens.s16 : AbmTokens.s24;

    Widget buildBody() {
      if (allTeachers == null && teachersAsync.isLoading) {
        return const AbmListSkeleton();
      }
      if (allTeachers == null && teachersAsync.hasError) {
        return AbmError(
          message: 'Unable to load teachers.\n${friendlyErrorMessage(teachersAsync.error!)}',
          onRetry: () {
            ref.invalidate(teacherListProvider(''));
            ref.invalidate(teacherDirectoryProvider(_query));
          },
        );
      }
      if (allItems.isEmpty) {
        return _TeacherEmptyState(onAdd: () => _showTeacherForm(context));
      }

      final countAll = allItems.length;
      final countShift1 = allItems.where((t) => !t.isNonTeachingStaff && t.hasShift1 && !t.isDualShift).length;
      final countShift2 = allItems.where((t) => !t.isNonTeachingStaff && t.hasShift2 && !t.isDualShift).length;
      final countDual = allItems.where((t) => !t.isNonTeachingStaff && t.isDualShift).length;
      final countNonTeaching = allItems.where((t) => t.isNonTeachingStaff).length;

      final selectedTeacher = _resolveSelectedTeacher(displayedTeachers);
      final statsSource = allItems;
      void goToPage(int p) =>
          ref.read(teacherDirectoryProvider(_query).notifier).goToPage(p);

      final shiftCounts = {
        'All': countAll,
        'Shift 1': countShift1,
        'Shift 2': countShift2,
        'Shift 1 + Shift 2': countDual,
        'Non-Teaching': countNonTeaching,
      };

      final pageNum = dir?.page ?? 1;
      final totalPages = dir?.totalPages ?? 1;
      final pageLoading = dir?.pageLoading ?? false;

      return LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 860) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TeacherStatsBar(teachers: statsSource),
                const SizedBox(height: AbmTokens.s16),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 100),
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 260, maxHeight: 400),
                        child: _TeacherDirectory(
                          teachers: displayedTeachers,
                          totalCount: displayedTeachers.length,
                          isSearching: _query.isNotEmpty || _selectedShiftFilter != 'All',
                          page: pageNum,
                          totalPages: totalPages,
                          pageLoading: pageLoading,
                          onPage: goToPage,
                          selectedTeacherId: _selectedTeacherId,
                          selectedShift: _selectedShiftFilter,
                          onShiftChanged: (shift) =>
                              setState(() => _selectedShiftFilter = shift),
                          shiftCounts: shiftCounts,
                          onSelect: (teacher) =>
                              setState(() => _selectedTeacherId = teacher.id),
                          onEdit: (teacher) => _showTeacherForm(context, teacher),
                          onDelete: (teacher) => _deleteTeacher(context, teacher),
                        ),
                      ),
                      const SizedBox(height: AbmTokens.s16),
                      if (selectedTeacher != null)
                        _TeacherDetailsCard(
                          teacher: selectedTeacher,
                          onEdit: () => _showTeacherForm(context, selectedTeacher),
                          onDelete: () => _deleteTeacher(context, selectedTeacher),
                        ),
                    ],
                  ),
                ),
              ],
            );
          }

          final dirWidth = constraints.maxWidth < 1020 ? 310.0 : 360.0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TeacherStatsBar(teachers: statsSource),
              const SizedBox(height: AbmTokens.s24),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: dirWidth,
                      child: _TeacherDirectory(
                        teachers: displayedTeachers,
                        totalCount: displayedTeachers.length,
                        isSearching: _query.isNotEmpty || _selectedShiftFilter != 'All',
                        page: pageNum,
                        totalPages: totalPages,
                        pageLoading: pageLoading,
                        onPage: goToPage,
                        selectedTeacherId: _selectedTeacherId,
                        selectedShift: _selectedShiftFilter,
                        onShiftChanged: (shift) =>
                            setState(() => _selectedShiftFilter = shift),
                        shiftCounts: shiftCounts,
                        onSelect: (teacher) =>
                            setState(() => _selectedTeacherId = teacher.id),
                        onEdit: (teacher) => _showTeacherForm(context, teacher),
                        onDelete: (teacher) => _deleteTeacher(context, teacher),
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s24),
                    Expanded(
                      child: selectedTeacher == null
                      ? const SizedBox.shrink()
                      : _TeacherDetailsCard(
                          teacher: selectedTeacher,
                          onEdit: () =>
                              _showTeacherForm(context, selectedTeacher),
                        onDelete: () =>
                            _deleteTeacher(context, selectedTeacher),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      // Keep the top bar & search TextField mounted outside async data loading
      // so typing or pressing Enter never drops input focus.
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: 'Teacher Management',
              subtitle: 'Manage teacher profiles, images, and class schedules.',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'Add teacher',
                  onTap: () => _showTeacherForm(context),
                ),
                if (displayedTeachers.isNotEmpty)
                  AbmIconButton(
                    icon: LucideIcons.download,
                    tooltip: 'Export PDF',
                    onTap: () => _exportTeachersPdf(displayedTeachers),
                  ),
              ],
            ),
          ),
          const AbmHairline(),
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, AbmTokens.s12, hPad, AbmTokens.s12),
            child: _TeacherSearchBar(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: _onSearchChanged,
              onSubmitted: _onSearchSubmitted,
              onClear: () {
                _searchDebounce?.cancel();
                _searchController.clear();
                setState(() => _query = '');
                _searchFocusNode.requestFocus();
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  TeacherModel? _resolveSelectedTeacher(List<TeacherModel> teachers) {
    if (teachers.isEmpty) {
      return null;
    }
    final selected = teachers.where((item) => item.id == _selectedTeacherId);
    if (selected.isNotEmpty) {
      return selected.first;
    }
    return teachers.first;
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _onSearchSubmitted(String value) {
    _searchDebounce?.cancel();
    if (mounted) {
      setState(() => _query = value.trim());
      _searchFocusNode.requestFocus();
    }
  }

  Future<void> _showTeacherForm(
    BuildContext context, [
    TeacherModel? teacher,
  ]) async {
    // Resolve the correct institute to scope this teacher to.
    // IT Admin can freely choose; all other roles are locked to their own institute.
    final user = ref.read(authControllerProvider).value;
    final isAdmin = user?.role == AppRoles.itAdmin || user?.role == AppRoles.superAdmin;
    final selectedInstitute = ref.read(selectedInstituteProvider);
    final instituteId = isAdmin
        ? selectedInstitute.id
        : (user?.instituteId ?? selectedInstitute.id);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _TeacherFormDialog(
        existingTeacher: teacher,
        instituteId: instituteId,
        isAdmin: isAdmin,
      ),
    );
    ref.invalidate(teacherListProvider(''));
    ref.invalidate(teacherDirectoryProvider(_query));
    ref.invalidate(teacherDirectoryProvider(''));
    ref.invalidate(timetableDataProvider);
  }

  Future<void> _deleteTeacher(BuildContext context, TeacherModel teacher) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Teacher'),
        content: Text('Delete ${teacher.fullName} and remove their class assignments?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AbmTokens.danger,
              foregroundColor: AbmTokens.onBrand,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(teacherRepositoryProvider).deleteTeacher(teacher.id);
      if (!context.mounted) return;
      ref.invalidate(teacherListProvider(''));
      ref.invalidate(teacherDirectoryProvider(_query));
      ref.invalidate(teacherDirectoryProvider(''));
      ref.invalidate(timetableDataProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teacher deleted successfully')),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyErrorMessage(e))),
      );
    }
  }
}

/// The screen's persistent search field (kept mounted so focus never drops).
class _TeacherSearchBar extends StatelessWidget {
  const _TeacherSearchBar({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        key: const ValueKey('teacher_search_textfield'),
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: AbmType.body,
        decoration: InputDecoration(
          hintText: 'Search teachers…',
          hintStyle: AbmType.secondary,
          prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(LucideIcons.x, size: 18, color: AbmTokens.muted),
                  tooltip: 'Clear search',
                  onPressed: onClear,
                ),
          isDense: true,
          filled: true,
          fillColor: AbmTokens.fill,
          contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
          border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
          enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
          focusedBorder: const OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
          ),
        ),
      ),
    );
  }
}

/// Summary strip across the top of the Teachers screen — the total teacher
/// count plus active, payroll and subjects-covered at a glance.
class _TeacherStatsBar extends StatelessWidget {
  const _TeacherStatsBar({required this.teachers});

  final List<TeacherModel> teachers;

  @override
  Widget build(BuildContext context) {
    final total = teachers.length;
    final active = teachers.where((t) => t.isActive).length;
    final payroll = teachers.fold<double>(0, (sum, t) => sum + t.monthlySalary);
    final subjects = <String>{
      for (final t in teachers) ...t.subjects.where((s) => s.trim().isNotEmpty),
    }.length;

    final stats = <AbmStat>[
      AbmStat(value: '$total', label: 'Total Teachers'),
      AbmStat(value: '$active', label: 'Active'),
      AbmStat(value: 'SAR ${payroll.toStringAsFixed(0)}', label: 'Monthly Payroll'),
      AbmStat(value: '$subjects', label: 'Subjects Covered'),
    ];

    if (context.isMobile) {
      return Column(
        children: [
          AbmStatRow(stats: stats.sublist(0, 2)),
          const SizedBox(height: AbmTokens.s16),
          AbmStatRow(stats: stats.sublist(2, 4)),
        ],
      );
    }

    return AbmStatRow(stats: stats);
  }
}

class _TeacherDirectory extends StatelessWidget {
  const _TeacherDirectory({
    required this.teachers,
    required this.totalCount,
    required this.isSearching,
    required this.page,
    required this.totalPages,
    required this.pageLoading,
    required this.onPage,
    required this.selectedTeacherId,
    required this.selectedShift,
    required this.onShiftChanged,
    required this.shiftCounts,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final List<TeacherModel> teachers;
  final int totalCount;
  final bool isSearching;
  final int page;
  final int totalPages;
  final bool pageLoading;
  final ValueChanged<int> onPage;
  final String? selectedTeacherId;
  final String selectedShift;
  final ValueChanged<String> onShiftChanged;
  final Map<String, int> shiftCounts;
  final ValueChanged<TeacherModel> onSelect;
  final ValueChanged<TeacherModel> onEdit;
  final ValueChanged<TeacherModel> onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Directory header with the live count.
          Padding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s4, 2, AbmTokens.s4, AbmTokens.s8),
            child: Row(
              children: [
                const Icon(LucideIcons.users, size: 18, color: AbmTokens.muted),
                const SizedBox(width: AbmTokens.s8),
                Text('Directory', style: AbmType.section),
                const SizedBox(width: AbmTokens.s8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.brFull,
                  ),
                  child: Text(
                    isSearching ? '${teachers.length} of $totalCount' : '$totalCount',
                    style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          // Shift filter selector chips (All, Shift 1, Shift 2, Shift 1 + Shift 2)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(0, 0, 0, AbmTokens.s12),
            child: Row(
              children: [
                _ShiftFilterPill(
                  label: 'All',
                  count: shiftCounts['All'] ?? totalCount,
                  isSelected: selectedShift == 'All',
                  onTap: () => onShiftChanged('All'),
                ),
                const SizedBox(width: AbmTokens.s8),
                _ShiftFilterPill(
                  label: 'Shift 1',
                  count: shiftCounts['Shift 1'] ?? 0,
                  isSelected: selectedShift == 'Shift 1',
                  onTap: () => onShiftChanged('Shift 1'),
                ),
                const SizedBox(width: AbmTokens.s8),
                _ShiftFilterPill(
                  label: 'Shift 2',
                  count: shiftCounts['Shift 2'] ?? 0,
                  isSelected: selectedShift == 'Shift 2',
                  onTap: () => onShiftChanged('Shift 2'),
                ),
                const SizedBox(width: AbmTokens.s8),
                _ShiftFilterPill(
                  label: 'S1+S2',
                  count: shiftCounts['Shift 1 + Shift 2'] ?? 0,
                  isSelected: selectedShift == 'Shift 1 + Shift 2',
                  onTap: () => onShiftChanged('Shift 1 + Shift 2'),
                ),
                const SizedBox(width: AbmTokens.s8),
                _ShiftFilterPill(
                  label: 'Non-Teaching',
                  count: shiftCounts['Non-Teaching'] ?? 0,
                  isSelected: selectedShift == 'Non-Teaching',
                  onTap: () => onShiftChanged('Non-Teaching'),
                ),
              ],
            ),
          ),
          Expanded(
            child: teachers.isEmpty
                ? AbmEmpty(
                    icon: LucideIcons.userX,
                    title: isSearching ? 'No matches' : 'No teachers',
                    message: isSearching
                        ? 'No teachers match your search or shift filter.'
                        : 'No teachers found in this shift.',
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: teachers.length,
                    separatorBuilder: (_, index) => const SizedBox(height: AbmTokens.s8),
                    itemBuilder: (context, index) {
                      final teacher = teachers[index];
                      final selected = teacher.id == selectedTeacherId;
                      return _TeacherTile(
                        teacher: teacher,
                        selected: selected,
                        onSelect: () => onSelect(teacher),
                        onEdit: () => onEdit(teacher),
                        onDelete: () => onDelete(teacher),
                      );
                    },
                  ),
          ),
          if (totalPages > 1) ...[
            const SizedBox(height: AbmTokens.s8),
            _TokenPaginationBar(
              page: page,
              totalPages: totalPages,
              total: totalCount,
              loading: pageLoading,
              onPage: onPage,
            ),
          ],
        ],
      ),
    );
  }
}

class _ShiftFilterPill extends StatelessWidget {
  const _ShiftFilterPill({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final int count;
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
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: isSelected ? AbmTokens.brand : AbmTokens.fill,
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
            const SizedBox(width: AbmTokens.s4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected
                    ? AbmTokens.onBrand.withValues(alpha: 0.22)
                    : AbmTokens.brandSoft,
                borderRadius: AbmTokens.brFull,
              ),
              child: Text(
                '$count',
                style: AbmType.tiny.copyWith(
                  color: isSelected ? AbmTokens.onBrand : AbmTokens.brand,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeacherTile extends StatelessWidget {
  const _TeacherTile({
    required this.teacher,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final TeacherModel teacher;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onSelect,
      semanticLabel: teacher.fullName,
      borderRadius: AbmTokens.br12,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.all(AbmTokens.s12),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brandSoft : AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(
            color: selected ? AbmTokens.brand : AbmTokens.hairline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            AbmAvatar(name: teacher.fullName, photoUrl: teacher.photoUrl, radius: 24),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          teacher.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AbmType.name,
                        ),
                      ),
                      if (teacher.isHeadMaster) ...[
                        const SizedBox(width: AbmTokens.s4),
                        const AbmStatusPill(label: 'Head Master', color: AbmTokens.gold),
                      ],
                      if (!teacher.isActive) ...[
                        const SizedBox(width: AbmTokens.s4),
                        const AbmStatusPill(label: 'Inactive', color: AbmTokens.muted),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    teacher.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AbmType.secondary,
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  Wrap(
                    spacing: AbmTokens.s4,
                    runSpacing: AbmTokens.s4,
                    children: [
                      _MetaPill(
                        icon: LucideIcons.hash,
                        text: teacher.employeeId.isEmpty ? '—' : teacher.employeeId,
                      ),
                      _MetaPill(
                        icon: LucideIcons.bookOpen,
                        text: '${teacher.classes.length} cl',
                      ),
                      _ShiftPill(teacher: teacher),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShiftPill extends StatelessWidget {
  const _ShiftPill({required this.teacher});

  final TeacherModel teacher;

  @override
  Widget build(BuildContext context) {
    final (color, label) = _shiftTone(teacher);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AbmTokens.brFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.clock, size: 11, color: color),
          const SizedBox(width: AbmTokens.s4),
          Text(
            label,
            style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// A small icon+text pill used inside a teacher list tile.
class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.brFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AbmTokens.muted),
          const SizedBox(width: AbmTokens.s4),
          Text(text, style: AbmType.tiny),
        ],
      ),
    );
  }
}

class _TeacherDetailsCard extends StatelessWidget {
  const _TeacherDetailsCard({
    required this.teacher,
    required this.onEdit,
    required this.onDelete,
  });

  final TeacherModel teacher;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s24),
            decoration: BoxDecoration(
              color: AbmTokens.canvas,
              borderRadius: AbmTokens.br12,
              border: AbmTokens.hairAll,
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AbmAvatar(name: teacher.fullName, photoUrl: teacher.photoUrl, radius: 40),
                    const SizedBox(width: AbmTokens.s16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            teacher.fullName,
                            style: AbmType.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AbmTokens.s4),
                          Text(
                            '${teacher.title} • ${teacher.specialty.isEmpty ? 'Class Teacher' : teacher.specialty}',
                            style: AbmType.secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AbmTokens.s12),
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: [
                              _Chip(text: teacher.employeeId),
                              _Chip(text: teacher.phone),
                              _Chip(text: teacher.email),
                              _Chip(
                                text:
                                    'Joined ${DateFormat('dd MMM yyyy').format(teacher.joinedDate)}',
                              ),
                              _ShiftHeaderBadge(teacher: teacher),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s12),
                    Column(
                      children: [
                        AbmButton(
                          label: 'Edit',
                          kind: AbmButtonKind.secondary,
                          onPressed: onEdit,
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        AbmButton(
                          label: 'Delete',
                          kind: AbmButtonKind.text,
                          danger: true,
                          onPressed: onDelete,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s24),
                if (context.isMobile)
                  Column(
                    children: [
                      _TeacherInfoCard(
                        title: 'Shift Assignment',
                        child: _TeacherShiftDetailsContent(teacher: teacher),
                      ),
                      const SizedBox(height: AbmTokens.s16),
                      _TeacherInfoCard(
                        title: 'Assigned Classes',
                        child: Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s8,
                          children:
                              teacher.classes.map((item) => _Chip(text: item)).toList(),
                        ),
                      ),
                      const SizedBox(height: AbmTokens.s16),
                      _TeacherInfoCard(
                        title: 'Subjects',
                        child: Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s8,
                          children: teacher.subjects
                              .map((item) => _Chip(text: item))
                              .toList(),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _TeacherInfoCard(
                          title: 'Shift Assignment',
                          child: _TeacherShiftDetailsContent(teacher: teacher),
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s16),
                      Expanded(
                        child: _TeacherInfoCard(
                          title: 'Assigned Classes',
                          child: Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: teacher.classes
                                .map((item) => _Chip(text: item))
                                .toList(),
                          ),
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s16),
                      Expanded(
                        child: _TeacherInfoCard(
                          title: 'Subjects',
                          child: Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: teacher.subjects
                                .map((item) => _Chip(text: item))
                                .toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
          _TeacherInfoCard(
            title: 'Weekly Class Assignments',
            child: teacher.schedule.isEmpty
                ? Text(
                    'No class periods have been assigned yet.',
                    style: AbmType.body.copyWith(color: AbmTokens.muted),
                  )
                : Column(
                    children: teacher.schedule
                        .map((entry) => _ScheduleListTile(entry: entry))
                        .toList(),
                  ),
          ),
          const SizedBox(height: AbmTokens.s16),
          _TeacherInfoCard(
            title: 'Payroll Overview',
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(AbmTokens.s16),
                    decoration: const BoxDecoration(
                      color: AbmTokens.brand,
                      borderRadius: AbmTokens.br12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Monthly Salary',
                          style: AbmType.secondary.copyWith(
                            color: AbmTokens.onBrand.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Text(
                          'SAR ${teacher.monthlySalary.toStringAsFixed(0)}',
                          style: AbmType.title.copyWith(color: AbmTokens.onBrand),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TeacherInfoCard extends StatelessWidget {
  const _TeacherInfoCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AbmType.section),
          const SizedBox(height: AbmTokens.s12),
          child,
        ],
      ),
    );
  }
}

class _ShiftHeaderBadge extends StatelessWidget {
  const _ShiftHeaderBadge({required this.teacher});

  final TeacherModel teacher;

  @override
  Widget build(BuildContext context) {
    final (color, label) = _shiftTone(teacher, longLabel: true);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AbmTokens.brFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.clock, size: 12, color: color),
          const SizedBox(width: AbmTokens.s4),
          Text(
            label,
            style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TeacherShiftDetailsContent extends StatelessWidget {
  const _TeacherShiftDetailsContent({required this.teacher});

  final TeacherModel teacher;

  @override
  Widget build(BuildContext context) {
    final isDual = teacher.isDualShift;
    final hasS1 = teacher.hasShift1;
    final hasS2 = teacher.hasShift2;

    if (!hasS1 && !hasS2 && teacher.shift.isEmpty) {
      return Text(
        'No shift assigned yet.',
        style: AbmType.secondary,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AbmTokens.s8,
          runSpacing: AbmTokens.s8,
          children: [
            if (hasS1)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.sun, size: 13, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s4),
                    Text(
                      'Shift 1 (Morning)',
                      style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            if (hasS2)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AbmTokens.goldSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.gold.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.clock, size: 13, color: AbmTokens.gold),
                    const SizedBox(width: AbmTokens.s4),
                    Text(
                      'Shift 2 (Afternoon)',
                      style: AbmType.tiny.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (isDual) ...[
          const SizedBox(height: AbmTokens.s8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
            decoration: BoxDecoration(
              color: AbmTokens.successSoft,
              borderRadius: AbmTokens.br8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.checkCheck, size: 13, color: AbmTokens.success),
                const SizedBox(width: AbmTokens.s4),
                Flexible(
                  child: Text(
                    'Dual Shift Active (Both Shifts)',
                    style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ScheduleListTile extends StatelessWidget {
  const _ScheduleListTile({required this.entry});

  final TeacherScheduleEntry entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s8),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
      ),
      child: context.isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.day,
                  style: AbmType.name,
                ),
                const SizedBox(height: AbmTokens.s4),
                Text(
                  '${entry.startTime} - ${entry.endTime}',
                  style: AbmType.secondary,
                ),
                const SizedBox(height: AbmTokens.s4),
                Text(
                  '${entry.subject} • ${entry.className}',
                  style: AbmType.body,
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Text(
                    entry.day,
                    style: AbmType.name,
                  ),
                ),
                Expanded(
                  child: Text(
                    '${entry.startTime} - ${entry.endTime}',
                    style: AbmType.secondary,
                  ),
                ),
                Expanded(
                  child: Text(
                    entry.subject,
                    style: AbmType.body,
                  ),
                ),
                Expanded(
                  child: Text(
                    entry.className,
                    style: AbmType.body,
                  ),
                ),
              ],
            ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.brFull,
      ),
      child: Text(
        text,
        style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _TeacherEmptyState extends StatelessWidget {
  const _TeacherEmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return AbmEmpty(
      icon: LucideIcons.users,
      title: 'No teachers found',
      message: 'Add the first teacher profile to start assigning classes.',
      actionLabel: 'Add Teacher',
      onAction: onAdd,
    );
  }
}

class _TeacherFormDialog extends ConsumerStatefulWidget {
  const _TeacherFormDialog({
    this.existingTeacher,
    required this.instituteId,
    required this.isAdmin,
  });

  final TeacherModel? existingTeacher;
  final String instituteId;
  final bool isAdmin;

  @override
  ConsumerState<_TeacherFormDialog> createState() => _TeacherFormDialogState();
}

class _TeacherFormDialogState extends ConsumerState<_TeacherFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _employeeIdController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _titleController = TextEditingController();
  final _emailController = TextEditingController();
  final _specialtyController = TextEditingController();
  final _salaryController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nationalityController = TextEditingController(text: 'India');
  final _motherTongueController = TextEditingController();
  final _qualificationIslamicController = TextEditingController();
  final _qualificationAcademicsController = TextEditingController();
  final _picker = ImagePicker();
  late List<TeacherScheduleEntry> _currentSchedule;

  String _fullPhone = '';
  String _fullWhatsapp = '';

  String _phoneCountryCode = 'SA';
  String _phoneNationalNumber = '';
  String _whatsappCountryCode = 'SA';
  String _whatsappNationalNumber = '';

  DateTime _joinedDate = DateTime.now();
  bool _isActive = true;
  bool _shift1 = false;
  bool _shift2 = false;
  String _teacherType = 'Teacher';
  bool _isSaving = false;
  Uint8List? _pickedImageBytes;
  String? _pickedImageName;
  String? _photoUrl;

  bool get _isEdit => widget.existingTeacher != null;

  @override
  void initState() {
    super.initState();
    final teacher = widget.existingTeacher;
    _currentSchedule = teacher?.schedule ?? [];

    if (teacher != null) {
      _employeeIdController.text = teacher.employeeId;
      _fullNameController.text = teacher.fullName;
      _titleController.text = teacher.title;
      _emailController.text = teacher.email;
      _specialtyController.text = teacher.specialty;
      _salaryController.text = teacher.monthlySalary.toStringAsFixed(0);
      _teacherType = teacher.teacherType;

      _fullPhone = teacher.phone;
      _fullWhatsapp = teacher.whatsappNumber ?? '';

      void parsePhone(String fullPhone, void Function(String, String) onParsed) {
        if (fullPhone.isNotEmpty && fullPhone.startsWith('+')) {
          try {
            final phone = PhoneNumber.fromCompleteNumber(completeNumber: fullPhone);
            onParsed(phone.countryISOCode, phone.number);
          } catch (_) {
            onParsed('SA', fullPhone);
          }
        } else {
          onParsed('SA', fullPhone);
        }
      }

      parsePhone(_fullPhone, (c, n) {
        _phoneCountryCode = c;
        _phoneNationalNumber = n;
      });
      parsePhone(_fullWhatsapp, (c, n) {
        _whatsappCountryCode = c;
        _whatsappNationalNumber = n;
      });

      _nationalityController.text = teacher.nationality;
      _motherTongueController.text = teacher.motherTongue ?? '';
      _qualificationIslamicController.text = teacher.qualificationIslamic ?? '';
      _qualificationAcademicsController.text = teacher.qualificationAcademics ?? '';
      _joinedDate = teacher.joinedDate;
      _isActive = teacher.isActive;
      _shift1 = teacher.shift.contains('Shift-1');
      _shift2 = teacher.shift.contains('Shift-2');
      _photoUrl = teacher.photoUrl;
    }
  }

  @override
  void dispose() {
    _employeeIdController.dispose();
    _fullNameController.dispose();
    _titleController.dispose();
    _emailController.dispose();
    _specialtyController.dispose();
    _salaryController.dispose();
    _passwordController.dispose();
    _nationalityController.dispose();
    _motherTongueController.dispose();
    _qualificationIslamicController.dispose();
    _qualificationAcademicsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AbmTokens.canvas,
      insetPadding: const EdgeInsets.all(AbmTokens.s24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AbmTokens.r20)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 820),
        child: Padding(
          padding: const EdgeInsets.all(AbmTokens.s24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit Teacher' : 'Add Teacher',
                        style: AbmType.section,
                      ),
                    ),
                    AbmIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s8),
                // Institute scope indicator
                _InstituteScopeBadge(
                  instituteId: widget.instituteId,
                  isLocked: !widget.isAdmin,
                ),
                const SizedBox(height: AbmTokens.s16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PhotoPicker(
                          teacherName: _fullNameController.text,
                          photoUrl: _photoUrl,
                          imageBytes: _pickedImageBytes,
                          onPick: _pickImage,
                        ),
                        const SizedBox(height: AbmTokens.s24),
                        _buildFormGrid(context),
                        const SizedBox(height: AbmTokens.s24),
                        SwitchListTile.adaptive(
                          value: _isActive,
                          activeThumbColor: AbmTokens.brand,
                          onChanged: (value) => setState(() => _isActive = value),
                          title: Text('Active teacher', style: AbmType.body),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AbmTokens.s16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AbmButton(
                      label: 'Cancel',
                      kind: AbmButtonKind.text,
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: AbmTokens.s12),
                    AbmButton(
                      label: _isSaving ? 'Saving…' : 'Save Teacher',
                      onPressed: _isSaving ? null : _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormGrid(BuildContext context) {
    final children = <Widget>[
      if (_isEdit)
        ABMTextField(
          label: 'Employee ID',
          hint: 'T001',
          controller: _employeeIdController,
          enabled: false,
        )
      else
        ABMTextField(
          label: 'Employee ID',
          hint: 'Auto-generated',
          controller: _employeeIdController,
          enabled: false,
        ),
      ABMTextField(
        label: 'Full Name',
        hint: 'Enter teacher name',
        controller: _fullNameController,
        validator: (value) =>
            (value == null || value.trim().isEmpty) ? 'Full name is required' : null,
      ),
      ABMTextField(
        label: 'Title',
        hint: 'Senior Quran Teacher',
        controller: _titleController,
        validator: (value) =>
            (value == null || value.trim().isEmpty) ? 'Title is required' : null,
      ),
      DropdownButtonFormField<String>(
        initialValue: ['Teacher', 'Head Master', 'Non-Teaching Staff'].contains(_teacherType) ? _teacherType : 'Teacher',
        style: AbmType.body,
        decoration: _formFieldDecoration('Staff Category / Role', icon: LucideIcons.userCog),
        items: const [
          DropdownMenuItem(value: 'Teacher', child: Text('Teacher (Teaching)')),
          DropdownMenuItem(value: 'Head Master', child: Text('Head Master (Teaching)')),
          DropdownMenuItem(value: 'Non-Teaching Staff', child: Text('Non-Teaching Staff (Admin / Support)')),
        ],
        onChanged: (val) {
          if (val != null) setState(() => _teacherType = val);
        },
      ),
      IntlPhoneField(
        initialCountryCode: _phoneCountryCode,
        initialValue: _phoneNationalNumber,
        style: AbmType.body,
        decoration: _formFieldDecoration('Phone'),
        onChanged: (phone) {
          _fullPhone = phone.number.isEmpty ? '' : phone.completeNumber;
        },
      ),
      IntlPhoneField(
        initialCountryCode: _whatsappCountryCode,
        initialValue: _whatsappNationalNumber,
        style: AbmType.body,
        decoration: _formFieldDecoration('WhatsApp Number'),
        onChanged: (phone) {
          _fullWhatsapp = phone.number.isEmpty ? '' : phone.completeNumber;
        },
      ),
      ABMTextField(
        label: 'Email',
        hint: 'teacher@anasbinmalik.edu',
        controller: _emailController,
        validator: (value) =>
            (value == null || value.trim().isEmpty) ? 'Email is required' : null,
      ),
      Autocomplete<String>(
        initialValue: TextEditingValue(text: _nationalityController.text),
        optionsBuilder: (TextEditingValue textEditingValue) {
          if (textEditingValue.text.isEmpty) {
            return countries.map((c) => c.name);
          }
          return countries.map((c) => c.name).where((name) => name.toLowerCase().contains(textEditingValue.text.toLowerCase()));
        },
        onSelected: (String selection) {
          _nationalityController.text = selection;
        },
        fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
          return ABMTextField(
            label: 'Nationality',
            hint: 'India',
            controller: textEditingController,
            focusNode: focusNode,
            onChanged: (val) => _nationalityController.text = val,
          );
        },
      ),
      ABMTextField(
        label: 'Mother Tongue',
        hint: 'Malayalam',
        controller: _motherTongueController,
      ),
      ABMTextField(
        label: 'Qualification (Islamic)',
        hint: 'Aalim, Hifz, etc.',
        controller: _qualificationIslamicController,
      ),
      ABMTextField(
        label: 'Qualification (Academics)',
        hint: 'BA, MA, B.Ed, etc.',
        controller: _qualificationAcademicsController,
      ),
      ABMTextField(
        label: 'Specialty',
        hint: 'Quran & Tajweed',
        controller: _specialtyController,
      ),
      ABMTextField(
        label: 'Monthly Salary',
        hint: '1200',
        controller: _salaryController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) =>
            (value == null || value.trim().isEmpty) ? 'Salary is required' : null,
      ),
      InkWell(
        onTap: _pickJoinedDate,
        borderRadius: AbmTokens.br8,
        child: InputDecorator(
          decoration: _formFieldDecoration('Joined Date', icon: LucideIcons.calendar),
          child: Text(DateFormat('dd MMM yyyy').format(_joinedDate), style: AbmType.body),
        ),
      ),
      ABMTextField(
        label: _isEdit
            ? 'New Password (leave blank to keep current)'
            : (_teacherType == 'Non-Teaching Staff' ? 'Password (optional — no login if blank)' : 'Password'),
        hint: _isEdit ? '••••••••' : 'Enter login password',
        controller: _passwordController,
        isPassword: true,
        validator: (value) {
          if (!_isEdit && _teacherType != 'Non-Teaching Staff' && (value == null || value.trim().isEmpty)) {
            return 'Password is required for new teachers';
          }
          if (value != null && value.isNotEmpty && value.length < 6) {
            return 'Password must be at least 6 characters';
          }
          return null;
        },
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Shifts', style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: AbmTokens.s8),
          Row(
            children: [
              Checkbox(
                value: _shift1,
                activeColor: AbmTokens.brand,
                onChanged: (val) => setState(() => _shift1 = val ?? false),
              ),
              Text('Shift-1', style: AbmType.body),
              const SizedBox(width: AbmTokens.s16),
              Checkbox(
                value: _shift2,
                activeColor: AbmTokens.brand,
                onChanged: (val) => setState(() => _shift2 = val ?? false),
              ),
              Text('Shift-2', style: AbmType.body),
            ],
          ),
        ],
      ),
    ];

    if (context.isMobile) {
      return Column(
        children: children
            .map((child) => Padding(
                  padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                  child: child,
                ))
            .toList(),
      );
    }

    return Wrap(
      spacing: AbmTokens.s16,
      runSpacing: AbmTokens.s16,
      children: children
          .map(
            (child) => SizedBox(
              width: 420,
              child: child,
            ),
          )
          .toList(),
    );
  }

  Future<void> _pickJoinedDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _joinedDate = picked);
    }
  }

  Future<void> _pickImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1200,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    setState(() {
      _pickedImageBytes = bytes;
      _pickedImageName = file.name;
    });
  }


  String _resolveMimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final schedule = _currentSchedule;

    setState(() => _isSaving = true);

    try {
      String? photoUrl = _photoUrl;
      if (_pickedImageBytes != null && _pickedImageName != null) {
        photoUrl = await ref.read(teacherRepositoryProvider).uploadTeacherImage(
              bytes: _pickedImageBytes!,
              fileName: _pickedImageName!,
              mimeType: _resolveMimeType(_pickedImageName!),
            );
      }

      final subjects = {
        for (final entry in schedule) entry.subject,
      }.toList();
      final classes = {
        for (final entry in schedule) entry.className,
      }.toList();

      final shiftList = <String>[];
      if (_shift1) shiftList.add('Shift-1');
      if (_shift2) shiftList.add('Shift-2');

      final teacher = TeacherModel(
        id: widget.existingTeacher?.id ?? '',
        employeeId: _employeeIdController.text.trim(),
        fullName: _fullNameController.text.trim(),
        title: _titleController.text.trim(),
        phone: _fullPhone,
        email: _emailController.text.trim(),
        specialty: _specialtyController.text.trim(),
        joinedDate: _joinedDate,
        monthlySalary: double.tryParse(_salaryController.text.trim()) ?? 0,
        subjects: subjects,
        classes: classes,
        schedule: schedule,
        photoUrl: photoUrl,
        isActive: _isActive,
        password: _passwordController.text.trim().isEmpty ? null : _passwordController.text.trim(),
        instituteId: widget.instituteId,
        whatsappNumber: _fullWhatsapp,
        nationality: _nationalityController.text.trim().isEmpty ? 'India' : _nationalityController.text.trim(),
        motherTongue: _motherTongueController.text.trim(),
        qualificationIslamic: _qualificationIslamicController.text.trim(),
        qualificationAcademics: _qualificationAcademicsController.text.trim(),
        shift: shiftList,
        teacherType: _teacherType,
      );

      if (_isEdit) {
        await ref.read(teacherRepositoryProvider).updateTeacher(teacher);
      } else {
        await ref.read(teacherRepositoryProvider).addTeacher(teacher);
      }

      ref.invalidate(timetableDataProvider);
      ref.invalidate(teacherListProvider);
      ref.invalidate(teacherDirectoryProvider);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEdit
                ? 'Teacher updated successfully'
                : 'Teacher created successfully',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyErrorMessage(e))),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.teacherName,
    required this.photoUrl,
    required this.imageBytes,
    required this.onPick,
  });

  final String teacherName;
  final String? photoUrl;
  final Uint8List? imageBytes;
  final VoidCallback onPick;

  Widget _avatar() {
    // A freshly-picked image is in-memory bytes (no URL yet), so it can't go
    // through AbmAvatar (network/initials only) — render it directly.
    if (imageBytes != null) {
      return ClipOval(
        child: Image.memory(imageBytes!, width: 80, height: 80, fit: BoxFit.cover),
      );
    }
    return AbmAvatar(name: teacherName, photoUrl: photoUrl, radius: 40);
  }

  @override
  Widget build(BuildContext context) {
    return context.isMobile
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _avatar(),
                  const SizedBox(width: AbmTokens.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Teacher Image', style: AbmType.section),
                        const SizedBox(height: AbmTokens.s4),
                        Text(
                          'Upload a profile image for the teacher record.',
                          style: AbmType.secondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s16),
              AbmButton(
                label: 'Choose Image',
                icon: LucideIcons.image,
                kind: AbmButtonKind.secondary,
                onPressed: onPick,
              ),
            ],
          )
        : Row(
            children: [
              _avatar(),
              const SizedBox(width: AbmTokens.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Teacher Image', style: AbmType.section),
                    const SizedBox(height: AbmTokens.s4),
                    Text(
                      'Upload a profile image for the teacher record.',
                      style: AbmType.secondary,
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    AbmButton(
                      label: 'Choose Image',
                      icon: LucideIcons.image,
                      kind: AbmButtonKind.secondary,
                      onPressed: onPick,
                    ),
                  ],
                ),
              ),
            ],
          );
  }
}

// ─── Institute Scope Badge ─────────────────────────────────────────────────────
/// Shows which institute a record will belong to.
/// Locked (non-admin): read-only padlock chip.
/// Unlocked (IT Admin): editable — but institute choice comes from the sidebar switcher.

class _InstituteScopeBadge extends ConsumerWidget {
  const _InstituteScopeBadge({
    required this.instituteId,
    required this.isLocked,
  });

  final String instituteId;
  final bool isLocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final institutesAsync = ref.watch(instituteListProvider);

    final instituteName = institutesAsync.maybeWhen(
      data: (list) {
        final match = list.where((i) => i.id == instituteId);
        return match.isNotEmpty ? match.first.name : instituteId;
      },
      orElse: () => instituteId,
    );

    final accent = isLocked ? AbmTokens.brand : AbmTokens.gold;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: AbmTokens.br8,
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLocked ? LucideIcons.lock : LucideIcons.building2,
            size: 14,
            color: accent,
          ),
          const SizedBox(width: AbmTokens.s8),
          Flexible(
            child: Text(
              isLocked
                  ? 'Adding to: $instituteName'
                  : 'Institute: $instituteName (via selected institute)',
              style: AbmType.tiny.copyWith(color: accent, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isLocked) ...[
            const SizedBox(width: AbmTokens.s4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: const BoxDecoration(
                color: AbmTokens.brandSoft,
                borderRadius: AbmTokens.br8,
              ),
              child: Text(
                'Auto-assigned',
                style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Token-styled pagination bar (flat, hairline border) — same paging behaviour
/// as the legacy `AbmPaginationBar` (first / prev / next / last).
class _TokenPaginationBar extends StatelessWidget {
  const _TokenPaginationBar({
    required this.page,
    required this.totalPages,
    required this.total,
    required this.onPage,
    this.loading = false,
  });

  final int page;
  final int totalPages;
  final int total;
  final ValueChanged<int> onPage;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final canPrev = page > 1 && !loading;
    final canNext = page < totalPages && !loading;

    Widget btn(IconData icon, bool enabled, int target, String tip) => IconButton(
          icon: Icon(icon, size: 20),
          tooltip: tip,
          color: AbmTokens.brand,
          disabledColor: AbmTokens.muted.withValues(alpha: 0.35),
          onPressed: enabled ? () => onPage(target) : null,
          visualDensity: VisualDensity.compact,
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 6),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          btn(LucideIcons.chevronsLeft, canPrev, 1, 'First page'),
          btn(LucideIcons.chevronLeft, canPrev, page - 1, 'Previous'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: loading
                ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.brand))
                : Text('Page $page of ${totalPages < 1 ? 1 : totalPages}', style: AbmType.name),
          ),
          btn(LucideIcons.chevronRight, canNext, page + 1, 'Next'),
          btn(LucideIcons.chevronsRight, canNext, totalPages, 'Last page'),
        ],
      ),
    );
  }
}
