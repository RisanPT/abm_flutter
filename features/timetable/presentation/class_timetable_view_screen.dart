import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_status.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart' hide DayPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Read-only viewer: pick Shift + Class + Date → instantly see that class's
/// timetable for the date, reflecting the shift allocation.
class ClassTimetableViewScreen extends ConsumerStatefulWidget {
  const ClassTimetableViewScreen({super.key});

  @override
  ConsumerState<ClassTimetableViewScreen> createState() => _ClassTimetableViewScreenState();
}

class _ClassTimetableViewScreenState extends ConsumerState<ClassTimetableViewScreen> {
  String _shift = 'Shift-1';
  String? _class;
  DateTime _date = instituteToday();

  bool _loading = true;
  String? _error;
  DayTimetable? _data;
  List<ClassroomOption> _classrooms = const [];

  DateTime get _utcDate => DateTime.utc(_date.year, _date.month, _date.day);
  String get _instituteId => ref.read(selectedInstituteProvider).id;
  String _academicYear(DateTime d) => d.month >= 6 ? '${d.year}-${d.year + 1}' : '${d.year - 1}-${d.year}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(plannerRepositoryProvider).getDayTimetable(
            date: _utcDate,
            instituteId: _instituteId,
            academicYear: _academicYear(_date),
            shift: _shift,
            classroom: _class,
          );
      _data = data;
      if (_classrooms.isEmpty) _classrooms = data.classrooms;
      _class ??= _classrooms.isNotEmpty ? _classrooms.first.name : null;
    } catch (e) {
      _error = describeApiError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<DayPeriod> get _periods {
    final all = _data?.periods ?? const [];
    final filtered = _class == null ? all : all.where((p) => p.classroomName == _class).toList();
    return [...filtered]..sort((a, b) => a.period.compareTo(b.period));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AbmTopBar(title: 'Class Timetable', showBack: true),
                _filterBar(),
                const AbmHairline(),
              ],
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _filterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
      child: Column(
        children: [
          Row(
            children: [
              // Shift toggle
              _shiftChip('Shift-1'),
              const SizedBox(width: AbmTokens.s8),
              _shiftChip('Shift-2'),
              const SizedBox(width: AbmTokens.s12),
              // Class dropdown
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _classrooms.any((c) => c.name == _class) ? _class : null,
                  isExpanded: true,
                  icon: const Icon(LucideIcons.chevronDown, size: 18, color: AbmTokens.muted),
                  style: AbmType.body,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: AbmTokens.fill,
                    hintText: 'Class',
                    hintStyle: AbmType.secondary,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                    border: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                  ),
                  items: _classrooms
                      .map((c) => DropdownMenuItem(value: c.name, child: Text(c.name, style: AbmType.body)))
                      .toList(),
                  onChanged: (v) {
                    setState(() => _class = v);
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          // Date navigation
          Row(
            children: [
              AbmIconButton(
                icon: LucideIcons.chevronLeft,
                tooltip: 'Previous day',
                onTap: () {
                  setState(() => _date = _date.subtract(const Duration(days: 1)));
                  _load();
                },
              ),
              Expanded(
                child: AbmPressable(
                  haptic: true,
                  semanticLabel: 'Select date',
                  borderRadius: AbmTokens.br8,
                  onTap: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (d != null) {
                      setState(() => _date = d);
                      _load();
                    }
                  },
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.calendar, size: 16, color: AbmTokens.brand),
                        const SizedBox(width: AbmTokens.s8),
                        Flexible(
                          child: Text(
                            DateFormat('EEEE, dd MMMM yyyy').format(_date),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AbmType.name.copyWith(color: AbmTokens.brand),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AbmIconButton(
                icon: LucideIcons.chevronRight,
                tooltip: 'Next day',
                onTap: () {
                  setState(() => _date = _date.add(const Duration(days: 1)));
                  _load();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _shiftChip(String shift) {
    return AbmChip(
      label: shift,
      selected: _shift == shift,
      onTap: () {
        if (_shift == shift) return;
        // Reset the classroom list + selection so _load() repopulates the
        // dropdown with THIS shift's classrooms (the old guard kept it stuck
        // on the first shift's list, hiding the other shift's classes).
        setState(() {
          _shift = shift;
          _classrooms = const [];
          _class = null;
        });
        _load();
      },
    );
  }

  Widget _body() {
    if (_loading) return const AbmListSkeleton();
    if (_error != null) return AbmError(message: _error!, onRetry: _load);

    final data = _data;
    // Day-level states first.
    if (data == null || !data.isPlanned) {
      return AbmEmpty(icon: LucideIcons.calendarX, title: 'Not a class day', message: 'This date is not planned for $_shift.');
    }
    if (data.isHoliday) {
      return const AbmEmpty(icon: LucideIcons.ban, title: 'Holiday', message: 'No classes scheduled on this date.');
    }

    final periods = _periods;
    if (_class == null) {
      return const AbmEmpty(icon: LucideIcons.school, title: 'Select a class', message: 'Choose a class to view its timetable.');
    }
    if (periods.isEmpty) {
      return AbmEmpty(icon: LucideIcons.coffee, title: 'No classes', message: 'No periods for $_class on this date.');
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AbmTokens.s16),
      itemCount: periods.length,
      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
      itemBuilder: (_, i) => _periodTile(periods[i]),
    );
  }

  Widget _periodTile(DayPeriod p) {
    final style = plannerStatusStyle(p.status);
    final subtitle = [
      if (p.teacherName != null && p.teacherName!.isNotEmpty) p.teacherName!,
      if (p.room.isNotEmpty) 'Room ${p.room}',
    ].join('  •  ');
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(p.startTime.isEmpty ? '—' : p.startTime, style: AbmType.name.copyWith(color: AbmTokens.brand)),
              if (p.endTime.isNotEmpty) Text(p.endTime, style: AbmType.tiny),
            ],
          ),
          const SizedBox(width: AbmTokens.s12),
          Container(width: 1, height: 40, color: AbmTokens.hairline),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Period ${p.period} • ${p.subjectName}', style: AbmType.name),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: AbmType.secondary),
                ],
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmStatusPill(label: style.label, color: style.color),
        ],
      ),
    );
  }
}
