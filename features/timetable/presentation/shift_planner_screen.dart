import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_controller.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_status.dart';
import 'package:abm_madrasa/features/timetable/presentation/widgets/day_timetable_editor.dart';
import 'package:abm_madrasa/features/timetable/presentation/widgets/day_timetable_view.dart';
import 'package:abm_madrasa/features/timetable/presentation/widgets/add_class_sheet.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:go_router/go_router.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';

class ShiftPlannerScreen extends ConsumerStatefulWidget {
  const ShiftPlannerScreen({super.key});

  @override
  ConsumerState<ShiftPlannerScreen> createState() => _ShiftPlannerScreenState();
}

class _ShiftPlannerScreenState extends ConsumerState<ShiftPlannerScreen> {
  String _shift = 'Shift-1';
  String _academicYear = '2026-2027';
  DateTime _focusedDay = instituteToday();

  String get _instituteId => ref.read(selectedInstituteProvider).id;

  PlannerCalendarProvider get _calProvider =>
      plannerCalendarProvider(_academicYear, _shift, _focusedDay.year, _focusedDay.month);

  PlannerSummaryProvider get _sumProvider =>
      plannerSummaryProvider(_academicYear, _shift, _focusedDay.year, _focusedDay.month);

  PlannerOverviewProvider get _overviewProvider =>
      plannerOverviewProvider(_academicYear, _focusedDay.year, _focusedDay.month);

  void _refresh() {
    ref.invalidate(_calProvider);
    ref.invalidate(_sumProvider);
    ref.invalidate(_overviewProvider);
  }

  DateTime _utc(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  String _key(DateTime d) => _utc(d).toIso8601String();

  // ── Day tap (acts on the active shift tab) ──────────────────────────────────
  Future<void> _onDayTapped(DateTime day, Map<String, OverviewCell> cells) async {
    final status = cells[_key(day)]?.shifts[_shift]?.displayStatus ?? 'Empty';
    final date = _utc(day);

    if (status == 'Empty') {
      final yes = await _confirmIsClassDay(date);
      if (yes != true) return;
      try {
        await ref.read(plannerRepositoryProvider).planDay(
              date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift,
            );
        _refresh();
        if (mounted) _openEditor(date);
      } catch (e) {
        _toast(_err(e), error: true);
      }
    } else if (status == 'Holiday') {
      _showHolidayInfo(date);
    } else {
      _openView(date);
    }
  }

  // Back that can never trip go_router's "popped the last page" assertion:
  // pop only when there is genuinely something to pop, else go to the dashboard.
  void _goBack() {
    try {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(RouteNames.dashboard);
      }
    } catch (_) {
      context.go(RouteNames.dashboard);
    }
  }

  void _openEditor(DateTime date, {String? initialClassroom}) {
    showDayTimetableEditor(
      context,
      date: date,
      shift: _shift,
      academicYear: _academicYear,
      instituteId: _instituteId,
      onChanged: _refresh,
      onMarkHoliday: () => _markHoliday(date),
      onCancelDay: () => _cancelDay(date),
      initialClassroom: initialClassroom,
    );
  }

  /// Read-only whole-day grid (all classes at once, like the printed timetable).
  /// Admins get Edit (whole day, or tap a class column to edit that class).
  void _openView(DateTime date) {
    final canEdit = ref.read(authControllerProvider).value?.role.canManageTimetable ?? false;
    showDayTimetableView(
      context,
      date: date,
      shift: _shift,
      academicYear: _academicYear,
      instituteId: _instituteId,
      canEdit: canEdit,
      onEditDay: () => _openEditor(date),
      onEditClass: (cls) => _openEditor(date, initialClassroom: cls),
    );
  }

  // ── Dialogs ──────────────────────────────────────────────────────────────
  Future<bool?> _confirmIsClassDay(DateTime date) {
    return showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: const Icon(LucideIcons.calendarPlus, color: AbmTokens.brand, size: 32),
        title: Text('Is ${DateFormat('dd MMMM').format(date)} a class day?'),
        content: const Text('Marking it as a class day lets you build its timetable. Non-class days stay disabled everywhere.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx, false), child: const Text('No')),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
            child: const Text('Yes, plan it'),
          ),
        ],
      ),
    );
  }

  Future<void> _markHoliday(DateTime date) async {
    final reason = await _askReason(date);
    if (reason == null) return; // cancelled
    final repo = ref.read(plannerRepositoryProvider);
    try {
      final res = await repo.markHoliday(
        date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift, reason: reason, reschedule: null,
      );
      if (res.needsDecision) {
        await _resolveHolidayWithClasses(date, reason, res.classCount);
      }
      _refresh();
      if (mounted) _toast('Marked ${DateFormat('dd MMM').format(date)} as holiday');
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  Future<void> _resolveHolidayWithClasses(DateTime date, String reason, int classCount) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: const Icon(LucideIcons.alertTriangle, color: AbmTokens.warning, size: 30),
        title: const Text('This day has classes'),
        content: Text('$classCount scheduled class(es) exist on this day. What should happen to them?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx, 'back'), child: const Text('Back')),
          TextButton(onPressed: () => Navigator.pop(dialogCtx, 'cancel'), child: const Text('Cancel them')),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, 'reschedule'),
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
            child: const Text('Reschedule'),
          ),
        ],
      ),
    );
    final repo = ref.read(plannerRepositoryProvider);
    if (choice == 'cancel') {
      await repo.markHoliday(date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift, reason: reason, reschedule: false);
    } else if (choice == 'reschedule') {
      final target = await _pickTargetDate(date);
      if (target != null) {
        await repo.markHoliday(
          date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift,
          reason: reason, reschedule: true, targetDate: target,
        );
        if (mounted) _toast('Classes moved to ${DateFormat('dd MMM').format(target)}');
      }
    }
  }

  Future<String?> _askReason(DateTime date) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Mark ${DateFormat('dd MMM').format(date)} as Holiday'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Reason (optional)', hintText: 'e.g. Eid, Public holiday'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, controller.text.trim()),
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: AbmTokens.onBrand),
            child: const Text('Mark Holiday'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<DateTime?> _pickTargetDate(DateTime source) async {
    final cells = await ref.read(_calProvider.future);
    final candidates = cells
        .where((c) => c.displayStatus != 'Holiday' && c.displayStatus != 'Cancelled' && _key(c.date) != _key(source))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (candidates.isEmpty) {
      _toast('No other class day available this month to reschedule to.', error: true);
      return null;
    }
    DateTime? selected = candidates.first.date;
    return showDialog<DateTime>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Reschedule classes to'),
          content: DropdownButton<DateTime>(
            value: selected,
            isExpanded: true,
            items: candidates
                .map((c) => DropdownMenuItem(
                      value: c.date,
                      child: Text('${DateFormat('dd MMM (EEE)').format(c.date)}  •  ${c.displayStatus}'),
                    ))
                .toList(),
            onChanged: (v) => setLocal(() => selected = v),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, selected),
              style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
              child: const Text('Move'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancelDay(DateTime date) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Cancel ${DateFormat('dd MMM').format(date)}?'),
        content: const Text('All classes on this day will be cancelled and attendance disabled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx, false), child: const Text('Back')),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: AbmTokens.onBrand),
            child: const Text('Cancel Day'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(plannerRepositoryProvider).cancelDay(date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift);
      _refresh();
      if (mounted) _toast('Day cancelled');
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  void _showHolidayInfo(DateTime date) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        icon: const Icon(LucideIcons.ban, color: AbmTokens.danger, size: 30),
        title: Text('${DateFormat('dd MMMM').format(date)} — Holiday ($_shift)'),
        content: const Text('This day is marked as a holiday for this shift.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogCtx), child: const Text('Close')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await ref.read(plannerRepositoryProvider).planDay(date: date, instituteId: _instituteId, academicYear: _academicYear, shift: _shift);
              _refresh();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
            child: const Text('Reinstate class day'),
          ),
        ],
      ),
    );
  }

  // ── Bulk plan (weekday pattern → month / year) ──────────────────────────────
  Future<void> _showBulkPlanDialog() async {
    const labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    final selected = <int>{};
    String scope = 'month';

    final apply = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          icon: const Icon(LucideIcons.calendarRange, color: AbmTokens.brand, size: 30),
          title: const Text('Bulk plan class days'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select weekdays', style: AbmType.secondary),
              const SizedBox(height: AbmTokens.s8),
              Wrap(
                spacing: 6,
                children: [
                  for (int i = 0; i < 7; i++)
                    FilterChip(
                      label: Text(labels[i]),
                      selected: selected.contains(i),
                      onSelected: (v) => setLocal(() => v ? selected.add(i) : selected.remove(i)),
                    ),
                ],
              ),
              const SizedBox(height: AbmTokens.s16),
              Text('Apply to', style: AbmType.secondary),
              const SizedBox(height: AbmTokens.s8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('This month (${DateFormat('MMM yyyy').format(_focusedDay)})'),
                    selected: scope == 'month',
                    onSelected: (_) => setLocal(() => scope = 'month'),
                  ),
                  ChoiceChip(
                    label: Text('Whole year ($_academicYear)'),
                    selected: scope == 'year',
                    onSelected: (_) => setLocal(() => scope = 'year'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: selected.isEmpty ? null : () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
              child: const Text('Plan'),
            ),
          ],
        ),
      ),
    );

    if (apply != true || selected.isEmpty) return;
    try {
      final res = await ref.read(plannerRepositoryProvider).bulkPlan(
            weekdays: selected.toList()..sort(),
            scope: scope,
            year: _focusedDay.year,
            month: _focusedDay.month,
            academicYear: _academicYear,
            shift: _shift,
            instituteId: _instituteId,
          );
      _refresh();
      if (mounted) {
        _toast('Planned ${res.planned} day(s)${res.skippedExisting > 0 ? ' • ${res.skippedExisting} already planned' : ''}');
      }
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  // ── Default shift schedule (recurring weekdays per shift) ───────────────────
  static const _weekdayLabels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  Future<void> _showShiftDefaultsDialog() async {
    Map<String, List<int>> defaults;
    try {
      defaults = await ref.read(plannerRepositoryProvider).getShiftDefaults(_instituteId);
    } catch (_) {
      defaults = {};
    }
    final s1 = <int>{...(defaults['Shift-1'] ?? const [])};
    final s2 = <int>{...(defaults['Shift-2'] ?? const [])};
    if (!mounted) return;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Widget shiftRow(String title, Set<int> sel) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AbmType.name),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (int i = 0; i < 7; i++)
                        FilterChip(
                          label: Text(_weekdayLabels[i]),
                          selected: sel.contains(i),
                          onSelected: (v) => setLocal(() => v ? sel.add(i) : sel.remove(i)),
                        ),
                    ],
                  ),
                ],
              );
          return AlertDialog(
            icon: const Icon(LucideIcons.calendarClock, color: AbmTokens.brand, size: 28),
            title: const Text('Default Shift Schedule'),
            content: SizedBox(
              width: MediaQuery.sizeOf(context).width * 0.9 < 380 ? MediaQuery.sizeOf(context).width * 0.9 : 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Set the recurring class weekdays for each shift. You can then auto-fill the whole term for a shift with one tap.',
                      style: AbmType.secondary,
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    shiftRow('Shift-1', s1),
                    const SizedBox(height: AbmTokens.s16),
                    shiftRow('Shift-2', s2),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (saved != true) return;
    try {
      await ref.read(plannerRepositoryProvider).setShiftDefaults(_instituteId, {
        'Shift-1': s1.toList()..sort(),
        'Shift-2': s2.toList()..sort(),
      });
      if (mounted) _toast('Default schedule saved');
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  Future<void> _applyDefaultSchedule() async {
    Map<String, List<int>> defaults;
    try {
      defaults = await ref.read(plannerRepositoryProvider).getShiftDefaults(_instituteId);
    } catch (e) {
      _toast(_err(e), error: true);
      return;
    }
    final weekdays = defaults[_shift] ?? const [];
    if (weekdays.isEmpty) {
      if (mounted) _toast('Set a default schedule for $_shift first (Defaults)', error: true);
      return;
    }
    final names = weekdays.map((w) => _weekdayLabels[w]).join(', ');
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(LucideIcons.zap, color: AbmTokens.brand, size: 28),
        title: Text('Auto-fill $_shift'),
        content: Text('Plan class days on $names for every week of $_academicYear? Existing days are kept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
            child: const Text('Auto-fill Year'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = await ref.read(plannerRepositoryProvider).bulkPlan(
            weekdays: weekdays,
            scope: 'year',
            year: _focusedDay.year,
            month: _focusedDay.month,
            academicYear: _academicYear,
            shift: _shift,
            instituteId: _instituteId,
          );
      _refresh();
      if (mounted) {
        _toast('Auto-filled ${res.planned} class day(s) on $names'
            '${res.skippedExisting > 0 ? ' • ${res.skippedExisting} already planned' : ''}');
      }
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  // ── Teacher leave (reassign to a substitute) ────────────────────────────────
  Future<void> _showTeacherLeaveDialog() async {
    List<TeacherOption> teachers;
    try {
      final data = await ref.read(plannerRepositoryProvider).getDayTimetable(
            date: instituteToday(), instituteId: _instituteId, academicYear: _academicYear, shift: _shift,
          );
      teachers = data.teachers;
    } catch (e) {
      _toast(_err(e), error: true);
      return;
    }
    if (teachers.length < 2) {
      _toast('Need at least two teachers to reassign.', error: true);
      return;
    }

    String? fromId;
    String? toId;
    DateTime fromDate = instituteToday();
    DateTime toDate = instituteToday();

    final apply = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          icon: const Icon(LucideIcons.userMinus, color: AbmTokens.brand, size: 30),
          title: const Text('Teacher leave — reassign classes'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Teacher on leave', style: AbmType.secondary),
                DropdownButton<String>(
                  isExpanded: true,
                  value: fromId,
                  hint: const Text('Select teacher'),
                  items: teachers.map((t) => DropdownMenuItem(value: t.id, child: Text(t.fullName))).toList(),
                  onChanged: (v) => setLocal(() { fromId = v; if (toId == v) toId = null; }),
                ),
                const SizedBox(height: AbmTokens.s12),
                Text('Substitute', style: AbmType.secondary),
                DropdownButton<String>(
                  isExpanded: true,
                  value: toId,
                  hint: const Text('Select substitute'),
                  items: teachers.where((t) => t.id != fromId).map((t) => DropdownMenuItem(value: t.id, child: Text(t.fullName))).toList(),
                  onChanged: (v) => setLocal(() => toId = v),
                ),
                const SizedBox(height: AbmTokens.s16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(context: context, initialDate: fromDate, firstDate: instituteToday(), lastDate: DateTime(2100));
                          if (d != null) setLocal(() { fromDate = _utc(d); if (toDate.isBefore(fromDate)) toDate = fromDate; });
                        },
                        child: Text('From: ${DateFormat('dd MMM').format(fromDate)}'),
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(context: context, initialDate: toDate, firstDate: fromDate, lastDate: DateTime(2100));
                          if (d != null) setLocal(() => toDate = _utc(d));
                        },
                        child: Text('To: ${DateFormat('dd MMM').format(toDate)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: (fromId != null && toId != null) ? () => Navigator.pop(context, true) : null,
              style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
              child: const Text('Reassign'),
            ),
          ],
        ),
      ),
    );

    if (apply != true || fromId == null || toId == null) return;
    try {
      final res = await ref.read(plannerRepositoryProvider).reassignTeacher(
            fromTeacherId: fromId!,
            toTeacherId: toId!,
            fromDate: fromDate,
            toDate: toDate,
            shift: _shift,
            academicYear: _academicYear,
            instituteId: _instituteId,
          );
      _refresh();
      if (mounted) {
        final skipped = res.conflicts.isNotEmpty ? ' • ${res.conflicts.length} skipped (substitute busy)' : '';
        _toast('Reassigned ${res.reassigned} class(es)$skipped', error: res.reassigned == 0 && res.conflicts.isNotEmpty);
      }
    } catch (e) {
      _toast(_err(e), error: true);
    }
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(_overviewProvider);

    final cells = <String, OverviewCell>{
      for (final c in overviewAsync.asData?.value ?? const <OverviewCell>[]) _key(c.date): c,
    };

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          _buildHeader(),
          // Header stays fixed; everything below scrolls so the calendar never
          // overflows on short viewports.
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _buildSummaryBar(),
                  Container(
                    margin: const EdgeInsets.all(AbmTokens.s24),
                    decoration: BoxDecoration(
                      color: AbmTokens.canvas,
                      borderRadius: AbmTokens.br12,
                      border: AbmTokens.hairAll,
                    ),
                    child: ClipRRect(
                      borderRadius: AbmTokens.br12,
                      child: Stack(
                        children: [
                          TableCalendar(
                            firstDay: DateTime(2020),
                            lastDay: DateTime(2100),
                            focusedDay: _focusedDay,
                            currentDay: instituteToday(), // "today" highlight in Saudi time
                            rowHeight: 96,
                            daysOfWeekHeight: 40,
                            headerVisible: false,
                            availableGestures: AvailableGestures.horizontalSwipe,
                            selectedDayPredicate: (_) => false,
                            onDaySelected: (selectedDay, focusedDay) {
                              setState(() => _focusedDay = focusedDay);
                              _onDayTapped(selectedDay, cells);
                            },
                            onPageChanged: (focusedDay) => setState(() => _focusedDay = focusedDay),
                            calendarBuilders: CalendarBuilders(
                              defaultBuilder: (c, day, _) => _cell(day, cells[_key(day)]),
                              selectedBuilder: (c, day, _) => _cell(day, cells[_key(day)]),
                              todayBuilder: (c, day, _) => _cell(day, cells[_key(day)], isToday: true),
                              outsideBuilder: (c, day, _) => _cell(day, cells[_key(day)], isOutside: true),
                            ),
                          ),
                          if (overviewAsync.isLoading)
                            const Positioned(top: 8, right: 8, child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                        ],
                      ),
                    ),
                  ),
                  _buildLegend(),
                  const SizedBox(height: AbmTokens.s16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairBottom),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AbmTopBar(title: 'Shift Planner', showBack: true, onBack: _goBack),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Master academic calendar — plan class days, build timetables, publish.',
                    style: AbmType.secondary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  // Actions — a compact horizontal toolbar. AbmButton (like the
                  // Today pill) centres its content with no intrinsic width, so
                  // inside a Wrap it would otherwise stretch to full width and
                  // stack one-per-row; IntrinsicWidth sizes each to its label so
                  // they flow horizontally (and wrap only if the row is tight).
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 600;
                      void addClass() => showAddClassSheet(context,
                          instituteId: _instituteId, initialDate: _focusedDay, initialShift: _shift, onSaved: _refresh);
                      final secondaryActions = <Widget>[
                        AbmButton(
                          label: 'Defaults',
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.calendarClock,
                          onPressed: _showShiftDefaultsDialog,
                        ),
                        AbmButton(
                          label: 'Auto-fill $_shift',
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.zap,
                          onPressed: _applyDefaultSchedule,
                        ),
                        AbmButton(
                          label: 'Bulk Plan',
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.calendarRange,
                          onPressed: _showBulkPlanDialog,
                        ),
                        AbmButton(
                          label: 'Teacher Leave',
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.userMinus,
                          onPressed: _showTeacherLeaveDialog,
                        ),
                      ];

                      if (!wide) {
                        // Narrow: a prominent full-width primary, then the
                        // secondary actions as a compact wrapped row.
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AbmButton(label: 'Add Class', icon: LucideIcons.plus, expand: true, onPressed: addClass),
                            const SizedBox(height: AbmTokens.s8),
                            Wrap(
                              spacing: AbmTokens.s8,
                              runSpacing: AbmTokens.s8,
                              children: [for (final b in secondaryActions) IntrinsicWidth(child: b)],
                            ),
                          ],
                        );
                      }

                      // Desktop / tablet: one compact horizontal toolbar that
                      // wraps to a second line only when the width is tight.
                      return Wrap(
                        spacing: AbmTokens.s8,
                        runSpacing: AbmTokens.s8,
                        children: [
                          IntrinsicWidth(
                            child: AbmButton(label: 'Add Class', icon: LucideIcons.plus, onPressed: addClass),
                          ),
                          for (final b in secondaryActions) IntrinsicWidth(child: b),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  // Date navigation — month stepper, academic year, shift, and the
                  // jump-to-today control together (Today moved out of the action
                  // stack, where it belongs). IntrinsicWidth keeps the Today pill
                  // from stretching to full width inside the Wrap.
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AbmIconButton(
                            icon: LucideIcons.chevronLeft,
                            tooltip: 'Previous month',
                            onTap: () => setState(() => _focusedDay = DateTime(_focusedDay.year, _focusedDay.month - 1)),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
                            decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                            child: Text(DateFormat('MMMM yyyy').format(_focusedDay),
                                style: AbmType.name.copyWith(color: AbmTokens.brand)),
                          ),
                          AbmIconButton(
                            icon: LucideIcons.chevronRight,
                            tooltip: 'Next month',
                            onTap: () => setState(() => _focusedDay = DateTime(_focusedDay.year, _focusedDay.month + 1)),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s4),
                        decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _academicYear,
                            style: AbmType.name.copyWith(color: AbmTokens.brand),
                            dropdownColor: AbmTokens.canvas,
                            iconEnabledColor: AbmTokens.muted,
                            items: ['2025-2026', '2026-2027', '2027-2028']
                                .map((v) => DropdownMenuItem(value: v, child: Text(v, style: AbmType.body)))
                                .toList(),
                            onChanged: (v) => setState(() => _academicYear = v ?? _academicYear),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _shiftTab('Shift-1'),
                          const SizedBox(width: AbmTokens.s8),
                          _shiftTab('Shift-2'),
                        ],
                      ),
                      _navPill('Today', () => setState(() => _focusedDay = instituteToday())),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navPill(String label, VoidCallback onTap) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br8,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
        decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
        // widthFactor: 1 shrink-wraps horizontally (and still centres vertically)
        // so the pill sizes to its label instead of stretching to full width.
        child: Center(
          widthFactor: 1,
          child: Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _shiftTab(String shift) {
    return AbmChip(
      label: shift,
      selected: _shift == shift,
      onTap: () => setState(() => _shift = shift),
    );
  }

  Widget _buildSummaryBar() {
    final sumAsync = ref.watch(_sumProvider);
    final s = sumAsync.asData?.value;
    final items = <(String, String, IconData, Color)>[
      ('Planned Days', '${s?.plannedDays ?? '—'}', LucideIcons.calendarCheck, AbmTokens.gold),
      ('Holidays', '${s?.holidays ?? '—'}', LucideIcons.ban, AbmTokens.danger),
      ('Draft', '${s?.draftTimetables ?? '—'}', LucideIcons.fileEdit, AbmTokens.warning),
      ('Published', '${s?.publishedTimetables ?? '—'}', LucideIcons.checkCircle2, AbmTokens.success),
      ('Classes', '${s?.scheduledClasses ?? '—'}', LucideIcons.bookOpen, AbmTokens.brand),
      ('Teachers', '${s?.teachersAssigned ?? '—'}', LucideIcons.users, AbmTokens.muted),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final it in items) _summaryCard(it.$1, it.$2, it.$3, it.$4)]),
      ),
    );
  }

  Widget _summaryCard(String label, String value, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: AbmTokens.s12),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      constraints: const BoxConstraints(minWidth: 130),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AbmTokens.br8,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: AbmTokens.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: AbmType.section.copyWith(color: color)),
              Text(label, style: AbmType.tiny),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cell(DateTime day, OverviewCell? cell, {bool isToday = false, bool isOutside = false}) {
    // The cell reflects the ACTIVE shift tab; the other shift is just a small badge.
    final active = cell?.shifts[_shift];
    final otherShift = _shift == 'Shift-1' ? 'Shift-2' : 'Shift-1';
    final other = cell?.shifts[otherShift];
    final activeHas = active != null && active.displayStatus != 'Empty';
    final otherHas = other != null && other.displayStatus != 'Empty';
    final style = plannerStatusStyle(active?.displayStatus ?? 'Empty');

    return Container(
      decoration: BoxDecoration(
        border: const Border(
          top: BorderSide(color: AbmTokens.hairline, width: 0.5),
          right: BorderSide(color: AbmTokens.hairline, width: 0.5),
        ),
        color: isOutside ? AbmTokens.fill.withValues(alpha: 0.4) : AbmTokens.canvas,
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (isToday)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.brFull),
                  child: Text('${day.day}', style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.w600)),
                )
              else
                Text('${day.day}',
                    style: AbmType.name.copyWith(
                      color: isOutside ? AbmTokens.muted.withValues(alpha: 0.5) : AbmTokens.brand,
                    )),
              // Small hint that the OTHER shift also has classes that day.
              if (otherHas)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: plannerStatusStyle(other.displayStatus).color.withValues(alpha: 0.12),
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Text('${otherShift == 'Shift-1' ? 'S1' : 'S2'}·${other.classCount}',
                      style: AbmType.tiny.copyWith(color: plannerStatusStyle(other.displayStatus).color)),
                ),
            ],
          ),
          const Spacer(),
          if (activeHas)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: style.color.withValues(alpha: 0.1),
                border: Border(left: BorderSide(color: style.color, width: 3)),
                borderRadius: AbmTokens.br8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(active.displayStatus, style: AbmType.tiny.copyWith(color: style.color, fontWeight: FontWeight.w600)),
                  if (active.classCount > 0)
                    Text('${active.classCount} class${active.classCount == 1 ? '' : 'es'}',
                        style: AbmType.tiny.copyWith(color: AbmTokens.muted)),
                ],
              ),
            )
          else if (!isOutside)
            Align(
              alignment: Alignment.centerLeft,
              child: Icon(LucideIcons.plus, size: 14, color: AbmTokens.muted.withValues(alpha: 0.35)),
            ),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    const statuses = ['Planned', 'Draft', 'Published', 'Holiday', 'Completed', 'Cancelled'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s24, vertical: AbmTokens.s12),
      child: Wrap(
        spacing: 18,
        runSpacing: AbmTokens.s8,
        children: [
          for (final s in statuses)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: plannerStatusStyle(s).color, borderRadius: AbmTokens.br8)),
                const SizedBox(width: 6),
                Text(s, style: AbmType.secondary),
              ],
            ),
        ],
      ),
    );
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AbmTokens.danger : AbmTokens.success,
    ));
  }

  String _err(Object e) => describeApiError(e);
}
