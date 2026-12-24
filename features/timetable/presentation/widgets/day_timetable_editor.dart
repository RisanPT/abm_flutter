import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_status.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart' hide DayPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Opens the day timetable editor as a modal sheet.
Future<void> showDayTimetableEditor(
  BuildContext context, {
  required DateTime date,
  required String shift,
  required String academicYear,
  required String instituteId,
  required VoidCallback onChanged,
  required Future<void> Function() onMarkHoliday,
  required Future<void> Function() onCancelDay,
  String? initialClassroom,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AbmTokens.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
    ),
    builder: (_) => DayTimetableEditor(
      date: date,
      shift: shift,
      academicYear: academicYear,
      instituteId: instituteId,
      onChanged: onChanged,
      onMarkHoliday: onMarkHoliday,
      onCancelDay: onCancelDay,
      initialClassroom: initialClassroom,
    ),
  );
}

class _PeriodRow {
  _PeriodRow({
    required this.period,
    this.subjectName,
    this.teacherId,
    this.existed = false,
    String startTime = '',
    String endTime = '',
    String room = '',
  })  : start = TextEditingController(text: startTime),
        end = TextEditingController(text: endTime),
        room = TextEditingController(text: room);

  int period;
  String? subjectName;
  String? teacherId;
  bool existed; // true = already saved on the backend (can be deleted/cancelled)
  final TextEditingController start;
  final TextEditingController end;
  final TextEditingController room;

  void dispose() {
    start.dispose();
    end.dispose();
    room.dispose();
  }
}

class DayTimetableEditor extends ConsumerStatefulWidget {
  const DayTimetableEditor({
    super.key,
    required this.date,
    required this.shift,
    required this.academicYear,
    required this.instituteId,
    required this.onChanged,
    required this.onMarkHoliday,
    required this.onCancelDay,
    this.initialClassroom,
  });

  final DateTime date;
  final String shift;
  final String academicYear;
  final String instituteId;
  final VoidCallback onChanged;
  final Future<void> Function() onMarkHoliday;
  final Future<void> Function() onCancelDay;
  final String? initialClassroom;

  @override
  ConsumerState<DayTimetableEditor> createState() => _DayTimetableEditorState();
}

class _DayTimetableEditorState extends ConsumerState<DayTimetableEditor> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  DayTimetable? _data;
  String? _classroom;
  final List<_PeriodRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(plannerRepositoryProvider);
      final data = await repo.getDayTimetable(
        date: widget.date,
        instituteId: widget.instituteId,
        academicYear: widget.academicYear,
        shift: widget.shift,
      );
      _data = data;
      final wanted = widget.initialClassroom;
      _classroom = (wanted != null && data.classrooms.any((c) => c.name == wanted))
          ? wanted
          : (data.classrooms.isNotEmpty ? data.classrooms.first.name : null);
      _rebuildRows();
    } catch (e) {
      _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _rebuildRows() {
    for (final r in _rows) {
      r.dispose();
    }
    _rows.clear();
    final periods = (_data?.periods ?? []).where((p) => p.classroomName == _classroom).toList()
      ..sort((a, b) => a.period.compareTo(b.period));
    for (final p in periods) {
      _rows.add(_PeriodRow(
        period: p.period,
        subjectName: p.subjectName.isEmpty ? null : p.subjectName,
        teacherId: p.teacherId,
        existed: true,
        startTime: p.startTime,
        endTime: p.endTime,
        room: p.room,
      ));
    }
    if (_rows.isEmpty) _addRow();
  }

  void _addRow() {
    final nextPeriod = _rows.isEmpty ? 1 : (_rows.map((r) => r.period).reduce((a, b) => a > b ? a : b) + 1);
    _rows.add(_PeriodRow(period: nextPeriod));
  }

  void _removeRowLocal(int i) {
    setState(() {
      _rows[i].dispose();
      _rows.removeAt(i);
      if (_rows.isEmpty) _addRow();
    });
  }

  // Permanently delete an assigned class (backend hard delete; blocked if
  // attendance exists, in which case the office is told to cancel instead).
  Future<void> _deleteRow(int i) async {
    final row = _rows[i];
    if (!row.existed) { _removeRowLocal(i); return; } // never saved → just drop it

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete this class?', style: AbmType.section),
        content: Text('Period ${row.period} will be permanently removed from this day. This cannot be undone.', style: AbmType.body),
        actions: [
          AbmButton(label: 'Keep', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          AbmButton(label: 'Delete', danger: true, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(plannerRepositoryProvider).deleteClass(
            date: widget.date, instituteId: widget.instituteId, academicYear: widget.academicYear,
            shift: widget.shift, classroomName: _classroom ?? '', period: row.period,
          );
      if (!mounted) return;
      _removeRowLocal(i);
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Class deleted'), backgroundColor: AbmTokens.success),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(e);
      // Delete is blocked once attendance exists — offer to cancel instead.
      if (msg.toLowerCase().contains('cancel')) {
        final doCancel = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Already attended', style: AbmType.section),
            content: Text('$msg\n\nCancel this class instead? It stays on record but is marked cancelled.', style: AbmType.body),
            actions: [
              AbmButton(label: 'Keep', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
              AbmButton(label: 'Cancel class', onPressed: () => Navigator.pop(ctx, true)),
            ],
          ),
        );
        if (doCancel == true) await _cancelRow(i);
      } else {
        setState(() => _error = msg);
      }
    }
  }

  // Soft-cancel an assigned class (keeps the record; attendance disabled).
  Future<void> _cancelRow(int i) async {
    final row = _rows[i];
    if (!row.existed) { _removeRowLocal(i); return; }
    try {
      await ref.read(plannerRepositoryProvider).cancelClass(
            date: widget.date, instituteId: widget.instituteId, academicYear: widget.academicYear,
            shift: widget.shift, classroomName: _classroom ?? '', period: row.period,
          );
      if (!mounted) return;
      _removeRowLocal(i);
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Class cancelled')));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    }
  }

  // Replicate this day's timetable to future class days so it persists across
  // months without rebuilding (the recurring-schedule fix).
  Future<void> _copyForward() async {
    if (_classroom == null) {
      setState(() => _error = 'Select a classroom first.');
      return;
    }
    final weekday = DateFormat('EEEE').format(widget.date);
    bool sameWeekday = true;
    bool publish = true;
    bool overwrite = true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Copy timetable forward', style: AbmType.section),
          content: SizedBox(
            width: MediaQuery.sizeOf(ctx).width * 0.9 < 360 ? MediaQuery.sizeOf(ctx).width * 0.9 : 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Copy $_classroom’s timetable from this day to future class days for the rest of the term.',
                  style: AbmType.secondary,
                ),
                const SizedBox(height: AbmTokens.s8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AbmTokens.brand,
                  title: Text('Only every $weekday'),
                  subtitle: const Text('Off = every class day'),
                  value: sameWeekday,
                  onChanged: (v) => setLocal(() => sameWeekday = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AbmTokens.brand,
                  title: const Text('Publish immediately'),
                  value: publish,
                  onChanged: (v) => setLocal(() => publish = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AbmTokens.brand,
                  title: const Text('Update existing days'),
                  subtitle: Text(overwrite
                      ? 'On: overwrites future weeks with these changes'
                      : 'Off: only fills empty dates'),
                  value: overwrite,
                  onChanged: (v) => setLocal(() => overwrite = v),
                ),
              ],
            ),
          ),
          actions: [
            AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
            AbmButton(label: 'Copy', onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (go != true) return;
    try {
      // Validate configured rows
      for (final r in _rows) {
        if ((r.subjectName != null && r.teacherId == null) || (r.subjectName == null && r.teacherId != null)) {
          setState(() => _error = 'Period ${r.period} needs both teacher and subject.');
          return;
        }
      }
      // Auto-save any configured rows first so the source day has all current edits
      final rows = _rows.where((r) => r.subjectName != null && r.teacherId != null).toList();
      if (rows.isNotEmpty && _classroom != null) {
        final periods = rows
            .map((r) => DayPeriod(
                  period: r.period,
                  subjectName: r.subjectName ?? '',
                  teacherId: r.teacherId,
                  startTime: r.start.text.trim(),
                  endTime: r.end.text.trim(),
                  room: r.room.text.trim(),
                ))
            .toList();
        await ref.read(plannerRepositoryProvider).saveDayDraft(
              date: widget.date,
              instituteId: widget.instituteId,
              academicYear: widget.academicYear,
              shift: widget.shift,
              classroomName: _classroom!,
              periods: periods,
            );
        if (publish) {
          await ref.read(plannerRepositoryProvider).publishDay(
                date: widget.date,
                instituteId: widget.instituteId,
                academicYear: widget.academicYear,
                shift: widget.shift,
                classroomName: _classroom,
              );
        }
      }
      final r = await ref.read(plannerRepositoryProvider).copyDayForward(
            date: widget.date, instituteId: widget.instituteId, academicYear: widget.academicYear,
            shift: widget.shift, classroomName: _classroom, sameWeekday: sameWeekday, publish: publish,
            overwrite: overwrite,
          );
      if (!mounted) return;
      widget.onChanged();
      final String snackText;
      if (r.daysFilled > 0 && r.daysUpdated > 0) {
        snackText = 'Copied to ${r.daysFilled} new day(s) · ${r.daysUpdated} updated · ${r.classesWritten} classes';
      } else if (r.daysUpdated > 0) {
        snackText = 'Updated ${r.daysUpdated} future day(s) · ${r.classesWritten} classes';
      } else if (r.daysFilled > 0) {
        snackText = 'Copied to ${r.daysFilled} future day(s) · ${r.classesWritten} classes';
      } else if (r.skippedDays > 0) {
        snackText = 'No future days needed updates (${r.skippedDays} existing days kept)';
      } else {
        snackText = 'No future days found to copy';
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(snackText),
        backgroundColor: AbmTokens.success,
      ));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    }
  }

  // Bulk-cancel this classroom's classes across future class days (inverse of copy).
  Future<void> _cancelForward() async {
    if (_classroom == null) {
      setState(() => _error = 'Select a classroom first.');
      return;
    }
    final weekday = DateFormat('EEEE').format(widget.date);
    bool sameWeekday = true;
    bool includeThisDay = true;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Cancel classes forward', style: AbmType.section),
          content: SizedBox(
            width: MediaQuery.sizeOf(ctx).width * 0.9 < 360 ? MediaQuery.sizeOf(ctx).width * 0.9 : 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cancel $_classroom’s classes across future class days for the rest of the term. Records are kept and marked cancelled; attendance is disabled. (Holiday & already-cancelled days are untouched.)',
                  style: AbmType.secondary,
                ),
                const SizedBox(height: AbmTokens.s8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AbmTokens.brand,
                  title: Text('Only every $weekday'),
                  subtitle: const Text('Off = every class day'),
                  value: sameWeekday,
                  onChanged: (v) => setLocal(() => sameWeekday = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeThumbColor: AbmTokens.brand,
                  title: const Text('Include this day'),
                  value: includeThisDay,
                  onChanged: (v) => setLocal(() => includeThisDay = v),
                ),
              ],
            ),
          ),
          actions: [
            AbmButton(label: 'Keep', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
            AbmButton(label: 'Cancel classes', danger: true, onPressed: () => Navigator.pop(ctx, true)),
          ],
        ),
      ),
    );
    if (go != true) return;
    try {
      final r = await ref.read(plannerRepositoryProvider).cancelDayForward(
            date: widget.date, instituteId: widget.instituteId, academicYear: widget.academicYear,
            shift: widget.shift, classroomName: _classroom, sameWeekday: sameWeekday, includeThisDay: includeThisDay,
          );
      if (!mounted) return;
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Cancelled ${r.classesCancelled} class(es) across ${r.daysAffected} day(s)'),
      ));
      // If this day's classes were cancelled, refresh the editor to reflect it.
      if (includeThisDay) _load();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    }
  }

  List<String> get _subjects {
    final c = _data?.classrooms.firstWhere(
      (c) => c.name == _classroom,
      orElse: () => const ClassroomOption(),
    );
    return c?.subjects ?? const [];
  }

  Future<void> _save({required bool publish}) async {
    final rows = _rows.where((r) => r.subjectName != null || r.teacherId != null).toList();
    for (final r in rows) {
      if (r.subjectName == null || r.teacherId == null) {
        setState(() => _error = 'Each configured period needs both a subject and a teacher.');
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = ref.read(plannerRepositoryProvider);
      final periods = rows
          .map((r) => DayPeriod(
                period: r.period,
                subjectName: r.subjectName ?? '',
                teacherId: r.teacherId,
                startTime: r.start.text.trim(),
                endTime: r.end.text.trim(),
                room: r.room.text.trim(),
              ))
          .toList();
      await repo.saveDayDraft(
        date: widget.date,
        instituteId: widget.instituteId,
        academicYear: widget.academicYear,
        shift: widget.shift,
        classroomName: _classroom!,
        periods: periods,
      );
      if (publish) {
        await repo.publishDay(
          date: widget.date,
          instituteId: widget.instituteId,
          academicYear: widget.academicYear,
          shift: widget.shift,
          classroomName: _classroom,
        );
      }
      widget.onChanged();

      // After publishing, offer to save this class's periods as the weekly
      // PATTERN for this weekday. Unlike a one-off copy, the pattern fills every
      // future same-weekday day AND is inherited by any month planned later — so
      // the future stays filled without rebuilding week by week. A later hand
      // edit of any specific day overrides the pattern and is never overwritten.
      String successMsg = publish ? 'Timetable published' : 'Draft saved';
      if (publish && mounted && _classroom != null) {
        final weekday = DateFormat('EEEE').format(widget.date);
        final repeat = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.event_repeat, color: AbmTokens.success, size: 28),
            title: Text('Repeat every $weekday?', style: AbmType.section),
            content: Text(
              'Make this the weekly pattern for $_classroom on $weekday. It fills '
              'every $weekday for the rest of ${widget.academicYear} — including '
              'months you plan later — and you can still hand-edit any single day.',
              style: AbmType.body,
            ),
            actions: [
              AbmButton(
                label: 'Just this day',
                kind: AbmButtonKind.text,
                onPressed: () => Navigator.pop(ctx, false),
              ),
              AbmButton(
                label: 'Repeat weekly',
                onPressed: () => Navigator.pop(ctx, true),
              ),
            ],
          ),
        );
        if (repeat == true) {
          final r = await repo.saveWeeklyTemplate(
            date: widget.date,
            instituteId: widget.instituteId,
            academicYear: widget.academicYear,
            shift: widget.shift,
            classroomName: _classroom!,
            periods: periods,
          );
          widget.onChanged();
          successMsg = 'Weekly pattern saved · ${r.daysFilled} $weekday(s) filled';
        }
      }

      if (mounted) {
        // Capture the messenger before popping — after pop this State is
        // unmounted and its context is defunct.
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(
          content: Text(successMsg),
          backgroundColor: AbmTokens.success,
        ));
      }
    } catch (e) {
      setState(() => _error = _extractError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Read-only view of the saved weekly pattern for this class + weekday.
  Future<void> _viewWeeklyPattern() async {
    if (_classroom == null) return;
    final weekday = DateFormat('EEEE').format(widget.date);
    try {
      final periods = await ref.read(plannerRepositoryProvider).getWeeklyTemplate(
            date: widget.date,
            instituteId: widget.instituteId,
            academicYear: widget.academicYear,
            shift: widget.shift,
            classroomName: _classroom!,
          );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('$_classroom · every $weekday', style: AbmType.section),
          content: SizedBox(
            width: 380,
            child: periods.isEmpty
                ? Text(
                    'No weekly pattern saved for $_classroom on $weekday yet. '
                    'Publish a day and tap "Repeat weekly" to create one.',
                    style: AbmType.body,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final p in periods)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(radius: 14, backgroundColor: AbmTokens.brandSoft, child: Text('${p.period}', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700))),
                          title: Text(p.subjectName.isEmpty ? '—' : p.subjectName, style: AbmType.name),
                          subtitle: Text([
                            if ((p.teacherName ?? '').isNotEmpty) p.teacherName!,
                            if (p.startTime.isNotEmpty || p.endTime.isNotEmpty) '${p.startTime}–${p.endTime}',
                            if (p.room.isNotEmpty) 'Room ${p.room}',
                          ].where((s) => s.isNotEmpty).join(' · '), style: AbmType.secondary),
                        ),
                    ],
                  ),
          ),
          actions: [AbmButton(label: 'Close', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx))],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_extractError(e))));
      }
    }
  }

  String _extractError(Object e) => describeApiError(e);

  @override
  Widget build(BuildContext context) {
    final style = plannerStatusStyle(_data?.dayStatus ?? 'Planned');

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(style),
            const AbmHairline(),
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: CircularProgressIndicator())
            else
              Flexible(child: _body()),
            if (!_loading) _footer(),
          ],
        ),
      ),
    );
  }

  Widget _header(PlannerStatusStyle style) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s8, AbmTokens.s12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: BoxDecoration(color: style.color.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
            child: Icon(style.icon, color: style.color, size: 20),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(DateFormat('EEEE, dd MMMM yyyy').format(widget.date),
                    style: AbmType.section.copyWith(color: AbmTokens.brand)),
                Text('${widget.shift}  •  ${style.label}',
                    style: AbmType.secondary),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(LucideIcons.moreVertical, color: AbmTokens.ink),
            onSelected: (v) async {
              if (v == 'holiday') {
                Navigator.of(context).pop();
                await widget.onMarkHoliday();
              } else if (v == 'cancel') {
                Navigator.of(context).pop();
                await widget.onCancelDay();
              } else if (v == 'copy') {
                await _copyForward();
              } else if (v == 'cancelForward') {
                await _cancelForward();
              } else if (v == 'pattern') {
                await _viewWeeklyPattern();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'pattern', child: Text('View weekly pattern')),
              PopupMenuItem(value: 'copy', child: Text('Copy to future weeks…')),
              PopupMenuItem(value: 'cancelForward', child: Text('Cancel future weeks…')),
              PopupMenuItem(value: 'holiday', child: Text('Mark as Holiday')),
              PopupMenuItem(value: 'cancel', child: Text('Cancel Day')),
            ],
          ),
          AbmIconButton(
            icon: LucideIcons.x,
            tooltip: 'Close',
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final classrooms = _data?.classrooms ?? const [];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: AbmTokens.s12),
              padding: const EdgeInsets.all(AbmTokens.s12),
              decoration: const BoxDecoration(color: AbmTokens.dangerSoft, borderRadius: AbmTokens.br8),
              child: Text(_error!, style: AbmType.secondary.copyWith(color: AbmTokens.danger)),
            ),
          Row(
            children: [
              Text('Classroom', style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: classrooms.any((c) => c.name == _classroom) ? _classroom : null,
                  isExpanded: true,
                  decoration: _dec(),
                  items: classrooms
                      .map((c) => DropdownMenuItem(value: c.name, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _classroom = v;
                    _rebuildRows();
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
              border: Border.all(color: AbmTokens.hairline),
            ),
            child: Row(children: [
              const Icon(LucideIcons.info, size: 15, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s8),
              Expanded(
                child: Text(
                  'Edit a period’s subject or teacher below, then Save. Use the trash icon to delete a class; a cancel icon appears once a class is saved (use it if the class was already attended).',
                  style: AbmType.secondary,
                ),
              ),
            ]),
          ),
          const SizedBox(height: AbmTokens.s12),
          for (int i = 0; i < _rows.length; i++) _periodCard(i),
          const SizedBox(height: AbmTokens.s8),
          AbmButton(
            label: 'Add Period',
            kind: AbmButtonKind.text,
            icon: LucideIcons.plus,
            onPressed: () => setState(_addRow),
          ),
        ],
      ),
    );
  }

  Widget _periodCard(int i) {
    final row = _rows[i];
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: AbmTokens.brandSoft,
                child: Text('${row.period}', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: AbmTokens.s8),
              Text('Period ${row.period}', style: AbmType.name.copyWith(color: AbmTokens.brand)),
              const Spacer(),
              if (_rows[i].existed)
                AbmIconButton(
                  icon: LucideIcons.ban,
                  tooltip: 'Cancel this class (keep record)',
                  color: AbmTokens.muted,
                  onTap: () => _cancelRow(i),
                ),
              AbmIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Delete this class',
                color: AbmTokens.danger,
                onTap: () => _deleteRow(i),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  // Key by classroom so the field resets (instead of keeping a
                  // stale value not in the new items) when the classroom changes.
                  key: ValueKey('subject-$_classroom-${row.period}'),
                  initialValue: _subjects.contains(row.subjectName) ? row.subjectName : null,
                  isExpanded: true,
                  decoration: _dec(hint: 'Subject'),
                  items: _subjects.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                  onChanged: (v) => setState(() => row.subjectName = v),
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('teacher-$_classroom-${row.period}'),
                  initialValue: (_data?.teachers ?? []).any((t) => t.id == row.teacherId) ? row.teacherId : null,
                  isExpanded: true,
                  decoration: _dec(hint: 'Teacher'),
                  items: (_data?.teachers ?? [])
                      .map((t) => DropdownMenuItem(value: t.id, child: Text(t.fullName, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => row.teacherId = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Row(
            children: [
              Expanded(child: _timeField(row.start, 'Start')),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: _timeField(row.end, 'End')),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: TextField(controller: row.room, style: AbmType.body, decoration: _dec(hint: 'Room'))),
            ],
          ),
        ],
      ),
    );
  }

  // Tap-to-pick time field (opens a clock) that writes 24h "HH:mm".
  Widget _timeField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      readOnly: true,
      style: AbmType.body,
      decoration: _dec(hint: label).copyWith(
        prefixIcon: const Icon(LucideIcons.clock, size: 16, color: AbmTokens.brand),
      ),
      onTap: () => _pickTime(controller),
    );
  }

  Future<void> _pickTime(TextEditingController controller) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseTime(controller.text) ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      controller.text = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {});
    }
  }

  TimeOfDay? _parseTime(String v) {
    final parts = v.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return null;
    return TimeOfDay(hour: h, minute: m);
  }

  InputDecoration _dec({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: AbmType.secondary,
        isDense: true,
        filled: true,
        fillColor: AbmTokens.fill,
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        border: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.brand)),
      );

  Widget _footer() {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: const BoxDecoration(border: AbmTokens.hairTop),
      child: Row(
        children: [
          Expanded(
            child: AbmButton(
              label: 'Save Draft',
              kind: AbmButtonKind.secondary,
              icon: LucideIcons.save,
              expand: true,
              onPressed: _saving || _classroom == null ? null : () => _save(publish: false),
            ),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: AbmButton(
              label: _saving ? 'Saving…' : 'Publish',
              icon: _saving ? null : LucideIcons.checkCircle2,
              expand: true,
              onPressed: _saving || _classroom == null ? null : () => _save(publish: true),
            ),
          ),
        ],
      ),
    );
  }
}
