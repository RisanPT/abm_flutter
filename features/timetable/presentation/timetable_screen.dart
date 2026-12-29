import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/timetable/domain/timetable_model.dart';
import 'package:abm_madrasa/features/timetable/presentation/timetable_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:abm_madrasa/features/classrooms/presentation/widgets/classroom_subjects_dialog.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';

class TimetableScreen extends ConsumerStatefulWidget {
  const TimetableScreen({super.key});

  @override
  ConsumerState<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends ConsumerState<TimetableScreen> {
  String _selectedClass = 'All Classes';
  String _selectedTeacherId = 'all';
  String _selectedShift = 'Shift-1';
  DateTime _focusedMonth = DateTime.now();

  String get _academicYear =>
      deriveAcademicYear(_focusedMonth.year, _focusedMonth.month);
  int get _year => _focusedMonth.year;
  int get _month => _focusedMonth.month;

  ({String shift, int year, int month, String academicYear}) get _args => (
    shift: _selectedShift,
    year: _year,
    month: _month,
    academicYear: _academicYear,
  );

  @override
  Widget build(BuildContext context) {
    final timetableAsync = ref.watch(timetableDataProvider(_args));
    final scheduledDatesAsync = ref.watch(scheduledDatesProvider(_args));
    final userRole = ref.watch(authControllerProvider).asData?.value?.role;
    final allowedModules = userRole != null
        ? ref
              .read(permissionControllerProvider.notifier)
              .getPermissionsForRole(userRole)
        : <String>{};
    final canEdit = userRole?.canEditTimetable(allowedModules) ?? false;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: timetableAsync.when(
        loading: () => const AbmListSkeleton(rows: 7),
        error: (error, _) => AbmError(
          message: 'Failed to load timetable. ${friendlyErrorMessage(error)}',
          onRetry: () => ref.invalidate(timetableDataProvider(_args)),
        ),
        data: (data) {
          final filteredEntries = data.schedule.where((entry) {
            final classMatches =
                _selectedClass == 'All Classes' ||
                entry.className == _selectedClass;
            final teacherMatches =
                _selectedTeacherId == 'all' ||
                entry.teacherId == _selectedTeacherId;
            return classMatches && teacherMatches;
          }).toList();

          return Column(
            children: [
              SafeArea(
                bottom: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AbmTopBar(
                      title: 'Timetable',
                      subtitle:
                          'Academic Year: $_academicYear  •  $_selectedShift',
                    ),
                    _buildActionToolbar(context, data, canEdit),
                    _buildShiftTabs(),
                    _buildMonthNav(scheduledDatesAsync),
                    _buildFilters(context, data),
                    const AbmHairline(),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      AbmTokens.s16,
                      AbmTokens.s16,
                      AbmTokens.s16,
                      constraints.maxWidth < 600 ? 100 : AbmTokens.s24,
                    ),
                    child: constraints.maxWidth >= 900
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 3,
                                child: _ScheduleBoard(
                                  entries: filteredEntries,
                                  scheduledDatesAsync: scheduledDatesAsync,
                                ),
                              ),
                              const SizedBox(width: AbmTokens.s24),
                              Expanded(
                                child: _TimetableSummary(
                                  data: data,
                                  visibleEntries: filteredEntries,
                                  scheduledDatesAsync: scheduledDatesAsync,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            children: [
                              _TimetableSummary(
                                data: data,
                                visibleEntries: filteredEntries,
                              scheduledDatesAsync: scheduledDatesAsync,
                            ),
                            const SizedBox(height: AbmTokens.s16),
                            _ScheduleBoard(
                              entries: filteredEntries,
                              scheduledDatesAsync: scheduledDatesAsync,
                            ),
                          ],
                        ),
                ),
              ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActionToolbar(
      BuildContext context, TimetableData data, bool canEdit) {
    final actions = <Widget>[
      AbmButton(
        label: 'View by Date',
        kind: AbmButtonKind.secondary,
        icon: LucideIcons.search,
        onPressed: () => context.push(RouteNames.classTimetableView),
      ),
      if (canEdit)
        AbmButton(
          label: 'Shift Planner',
          kind: AbmButtonKind.secondary,
          icon: LucideIcons.calendarCheck,
          onPressed: () => context.push(RouteNames.shiftPlanner),
        ),
      if (canEdit)
        AbmButton(
          label: 'Define Subjects',
          kind: AbmButtonKind.secondary,
          icon: LucideIcons.listTodo,
          onPressed: () => _openDefineSubjectsPicker(context, data),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
      // AbmButton centres its content with no intrinsic width, so inside a Wrap
      // it would stretch to the full width and stack one-per-row (pushing the
      // calendar below the fold on desktop). IntrinsicWidth sizes each button to
      // its label, so the actions form a compact horizontal row that wraps to a
      // second line only when the width is tight. The full-width SizedBox keeps
      // the row left-aligned (the parent Column centres its children).
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: AbmTokens.s8,
          runSpacing: AbmTokens.s8,
          children: [for (final a in actions) IntrinsicWidth(child: a)],
        ),
      ),
    );
  }

  Widget _buildShiftTabs() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
      child: Row(
        children: [
          Expanded(child: _shiftTab('Shift-1')),
          const SizedBox(width: AbmTokens.s8),
          Expanded(child: _shiftTab('Shift-2')),
        ],
      ),
    );
  }

  Widget _shiftTab(String shift) {
    final isSelected = _selectedShift == shift;
    return AbmPressable(
      onTap: () {
        if (_selectedShift != shift) {
          setState(() => _selectedShift = shift);
        }
      },
      haptic: true,
      semanticLabel: shift,
      borderRadius: AbmTokens.br8,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? AbmTokens.brand : AbmTokens.fill,
          borderRadius: AbmTokens.br8,
        ),
        child: Text(
          shift,
          style: AbmType.name.copyWith(
            color: isSelected ? AbmTokens.onBrand : AbmTokens.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildMonthNav(AsyncValue<List<DateTime>> scheduledDatesAsync) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
      child: Column(
        children: [
          Row(
            children: [
              AbmIconButton(
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous month',
                onTap: () {
                  setState(() {
                    _focusedMonth = DateTime(
                      _focusedMonth.year,
                      _focusedMonth.month - 1,
                    );
                  });
                },
              ),
              Expanded(
                child: Center(
                  child: Text(
                    DateFormat('MMMM yyyy').format(_focusedMonth),
                    style: AbmType.section,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              AbmIconButton(
                icon: LucideIcons.chevronRight,
                tooltip: 'Next month',
                onTap: () {
                  setState(() {
                    _focusedMonth = DateTime(
                      _focusedMonth.year,
                      _focusedMonth.month + 1,
                    );
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Row(
            children: [
              _pillAction(
                LucideIcons.calendarCheck,
                'This Month',
                () => setState(() => _focusedMonth = DateTime.now()),
              ),
              const Spacer(),
              scheduledDatesAsync.when(
                data: (dates) => _pill(
                  LucideIcons.calendarDays,
                  '${dates.length} date${dates.length == 1 ? '' : 's'} scheduled',
                ),
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pillAction(IconData icon, String label, VoidCallback onTap) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br8,
      child: _pill(icon, label),
    );
  }

  Widget _pill(IconData icon, String label) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AbmTokens.muted),
          const SizedBox(width: AbmTokens.s4),
          Text(label, style: AbmType.tiny),
        ],
      ),
    );
  }

  Widget _buildFilters(BuildContext context, TimetableData data) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
      child: context.isMobile
          ? Column(
              children: [
                _buildClassSelector(context, data),
                const SizedBox(height: AbmTokens.s12),
                _buildTeacherSelector(context, data),
              ],
            )
          : Row(
              children: [
                Expanded(child: _buildClassSelector(context, data)),
                const SizedBox(width: AbmTokens.s16),
                Expanded(child: _buildTeacherSelector(context, data)),
              ],
            ),
    );
  }

  void _openDefineSubjectsPicker(BuildContext context, TimetableData data) {
    if (data.allClassrooms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No classrooms found for this institute.')),
      );
      return;
    }

    if (_selectedClass != 'All Classes') {
      final classroom = data.allClassrooms.firstWhere(
        (c) => c.name == _selectedClass,
        orElse: () => data.allClassrooms.first,
      );
      _openSubjectsForClassroom(context, classroom);
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        title: Text('Define Subjects - Select Class', style: AbmType.section),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: data.allClassrooms.length,
            separatorBuilder: (context, index) => const AbmHairline(),
            itemBuilder: (ctx, index) {
              final c = data.allClassrooms[index];
              return ListTile(
                leading: const Icon(LucideIcons.bookOpen, size: 20, color: AbmTokens.brand),
                title: Text(c.name, style: AbmType.name),
                subtitle: Text('${c.subjects.length} subjects defined', style: AbmType.secondary),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _selectedClass = c.name);
                  _openSubjectsForClassroom(context, c);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: AbmType.name.copyWith(color: AbmTokens.brand)),
          ),
        ],
      ),
    );
  }

  void _openSubjectsForClassroom(BuildContext context, ClassroomModel classroom) {
    showDialog(
      context: context,
      builder: (context) => ClassroomSubjectsDialog(classroom: classroom),
    ).then((_) {
      ref.invalidate(classroomControllerProvider);
      ref.invalidate(timetableDataProvider(_args));
    });
  }

  Widget _buildClassSelector(BuildContext context, TimetableData data) {
    final items = ['All Classes', ...data.classes];
    if (!items.contains(_selectedClass)) {
      _selectedClass = 'All Classes';
    }

    return _dropdownShell(
      child: DropdownButton<String>(
        value: _selectedClass,
        dropdownColor: AbmTokens.canvas,
        isExpanded: true,
        iconEnabledColor: AbmTokens.muted,
        style: AbmType.body,
        items: items
            .map(
              (item) => DropdownMenuItem(
                value: item,
                child: Text(item, style: AbmType.body),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) {
            setState(() => _selectedClass = value);
          }
        },
      ),
    );
  }

  Widget _buildTeacherSelector(BuildContext context, TimetableData data) {
    final teacherIds = {'all', ...data.teachers.map((teacher) => teacher.id)};
    if (!teacherIds.contains(_selectedTeacherId)) {
      _selectedTeacherId = 'all';
    }

    return _dropdownShell(
      child: DropdownButton<String>(
        value: _selectedTeacherId,
        dropdownColor: AbmTokens.canvas,
        isExpanded: true,
        iconEnabledColor: AbmTokens.muted,
        style: AbmType.body,
        items: [
          DropdownMenuItem(
            value: 'all',
            child: Text('All Teachers', style: AbmType.body),
          ),
          ...data.teachers.map(
            (teacher) => DropdownMenuItem(
              value: teacher.id,
              child: Text(teacher.fullName, style: AbmType.body),
            ),
          ),
        ],
        onChanged: (value) {
          if (value != null) {
            setState(() => _selectedTeacherId = value);
          }
        },
      ),
    );
  }

  Widget _dropdownShell({required Widget child}) {
    return Container(
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s4),
      child: DropdownButtonHideUnderline(child: child),
    );
  }
}

// ─── Schedule Board ──────────────────────────────────────────────────────────

class _ScheduleBoard extends StatelessWidget {
  const _ScheduleBoard({
    required this.entries,
    required this.scheduledDatesAsync,
  });

  final List<TimetableEntry> entries;
  final AsyncValue<List<DateTime>> scheduledDatesAsync;

  @override
  Widget build(BuildContext context) {
    // Extract unique dates from entries and sort
    final uniqueDates = entries
        .map((e) => DateTime(e.date.year, e.date.month, e.date.day))
        .toSet()
        .toList();
    uniqueDates.sort();

    final grouped = <DateTime, List<TimetableEntry>>{
      for (final date in uniqueDates)
        date: entries
            .where(
              (entry) =>
                  entry.date.year == date.year &&
                  entry.date.month == date.month &&
                  entry.date.day == date.day,
            )
            .toList(),
    };

    // Show shift-plan dates that have no timetable yet
    final shiftPlanDates = scheduledDatesAsync.asData?.value ?? [];

    if (uniqueDates.isEmpty) {
      return AbmEmpty(
        icon: LucideIcons.calendarX,
        title: 'No Timetable Entries',
        message: shiftPlanDates.isEmpty
            ? 'No Shift Plan dates found for this month. Create a Shift Plan first.'
            : 'Shift Plan has ${shiftPlanDates.length} dates. Use "Plan Timetable" to assign subjects and teachers.',
      );
    }

    return Column(
      children: uniqueDates.map((date) {
        final dayEntries = grouped[date] ?? const [];
        final dateString = DateFormat('EEEE, MMM d, yyyy').format(date);

        return Container(
          margin: const EdgeInsets.only(bottom: AbmTokens.s16),
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: AbmTokens.hairAll,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.calendarDays, size: 16, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(child: Text(dateString, style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: AbmTokens.s8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.brFull),
                    child: Text(
                      '${dayEntries.length} period${dayEntries.length == 1 ? '' : 's'}',
                      style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              ...dayEntries.map((entry) => _ScheduleCard(entry: entry)),
            ],
          ),
        );
      }).toList(),
    );
  }
}

// ─── Timetable Summary ───────────────────────────────────────────────────────

class _TimetableSummary extends StatelessWidget {
  const _TimetableSummary({
    required this.data,
    required this.visibleEntries,
    required this.scheduledDatesAsync,
  });

  final TimetableData data;
  final List<TimetableEntry> visibleEntries;
  final AsyncValue<List<DateTime>> scheduledDatesAsync;

  @override
  Widget build(BuildContext context) {
    final scheduledDateCount = scheduledDatesAsync.asData?.value.length ?? 0;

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
          Text('Schedule Summary', style: AbmType.section),
          const SizedBox(height: AbmTokens.s16),
          _MetricTile(
            label: 'Planned Dates',
            value: scheduledDateCount.toString(),
            icon: LucideIcons.calendarCheck,
          ),
          const SizedBox(height: AbmTokens.s12),
          _MetricTile(
            label: 'Teachers',
            value: data.teachers.length.toString(),
            icon: LucideIcons.userCheck,
          ),
          const SizedBox(height: AbmTokens.s12),
          _MetricTile(
            label: 'Classes',
            value: data.classes.length.toString(),
            icon: LucideIcons.school,
          ),
          const SizedBox(height: AbmTokens.s12),
          _MetricTile(
            label: 'Visible Periods',
            value: visibleEntries.length.toString(),
            icon: LucideIcons.clock,
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AbmTokens.brand),
          const SizedBox(width: AbmTokens.s8),
          Expanded(child: Text(label, style: AbmType.secondary)),
          Text(value, style: AbmType.name),
        ],
      ),
    );
  }
}

// ─── Schedule Card ───────────────────────────────────────────────────────────

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.entry});

  final TimetableEntry entry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
            decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (entry.period != null) ...[
                  Text(
                    'P${entry.period}',
                    style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: AbmTokens.s4),
                ],
                Text(
                  '${entry.startTime}\n${entry.endTime}',
                  textAlign: TextAlign.center,
                  style: AbmType.tiny.copyWith(color: AbmTokens.onBrand),
                ),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.subject, style: AbmType.name),
                const SizedBox(height: AbmTokens.s4),
                Row(
                  children: [
                    const Icon(LucideIcons.users, size: 14, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s4),
                    Text(entry.className, style: AbmType.secondary),
                    const SizedBox(width: AbmTokens.s12),
                    const Icon(LucideIcons.userCheck, size: 14, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s4),
                    Expanded(
                      child: Text(
                        entry.teacherName,
                        style: AbmType.secondary,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
