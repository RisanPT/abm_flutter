import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart' hide DayPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Multi-row "Add Class" form: choose Date · Shift · Class, then add one or more
/// period rows (Subject · Teacher · Time). Picking a teacher fills in the subject
/// that teacher is assigned to.
Future<void> showAddClassSheet(
  BuildContext context, {
  required String instituteId,
  DateTime? initialDate,
  String initialShift = 'Shift-1',
  required VoidCallback onSaved,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AbmTokens.canvas,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
    builder: (_) => AddClassSheet(
      instituteId: instituteId,
      initialDate: initialDate ?? instituteToday(),
      initialShift: initialShift,
      onSaved: onSaved,
    ),
  );
}

class _ClassRow {
  String? subjectName;
  String? teacherId;
  final start = TextEditingController();
  final end = TextEditingController();
  void dispose() {
    start.dispose();
    end.dispose();
  }
}

class AddClassSheet extends ConsumerStatefulWidget {
  const AddClassSheet({
    super.key,
    required this.instituteId,
    required this.initialDate,
    required this.initialShift,
    required this.onSaved,
  });

  final String instituteId;
  final DateTime initialDate;
  final String initialShift;
  final VoidCallback onSaved;

  @override
  ConsumerState<AddClassSheet> createState() => _AddClassSheetState();
}

class _AddClassSheetState extends ConsumerState<AddClassSheet> {
  late DateTime _date = widget.initialDate;
  late String _shift = widget.initialShift;
  String? _class;
  final List<_ClassRow> _rows = [_ClassRow()];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<ClassroomOption> _classrooms = const [];
  List<TeacherOption> _teachers = const [];

  DateTime get _utcDate => DateTime.utc(_date.year, _date.month, _date.day);
  String _academicYear(DateTime d) => d.month >= 6 ? '${d.year}-${d.year + 1}' : '${d.year - 1}-${d.year}';

  @override
  void initState() {
    super.initState();
    _loadLookups();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLookups() async {
    setState(() => _loading = true);
    try {
      final data = await ref.read(plannerRepositoryProvider).getDayTimetable(
            date: _utcDate, instituteId: widget.instituteId, academicYear: _academicYear(_date), shift: _shift,
          );
      _classrooms = data.classrooms;
      _teachers = data.teachers;
      _class ??= _classrooms.isNotEmpty ? _classrooms.first.name : null;
    } catch (e) {
      _error = describeApiError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _subjects {
    final c = _classrooms.firstWhere((c) => c.name == _class, orElse: () => const ClassroomOption());
    return c.subjects;
  }

  // Subject options for a row = the classroom's subjects PLUS the selected
  // teacher's subject (so the teacher's subject is always available/selectable).
  List<String> _subjectsFor(_ClassRow row) {
    final set = <String>{..._subjects};
    final t = _teacherById(row.teacherId);
    if (t != null && t.primarySubject.isNotEmpty) set.add(t.primarySubject);
    return set.toList();
  }

  TeacherOption? _teacherById(String? id) {
    for (final t in _teachers) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<void> _save() async {
    final rows = _rows.where((r) => r.subjectName != null && r.teacherId != null).toList();
    if (_class == null || rows.isEmpty) {
      setState(() => _error = 'Add at least one row with a subject and a teacher.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final repo = ref.read(plannerRepositoryProvider);
    int added = 0;
    String? failMsg;
    // Add rows one by one (each auto-gets the next period number).
    for (final r in rows) {
      try {
        await repo.addClass(
          date: _utcDate,
          shift: _shift,
          classroomName: _class!,
          subjectName: r.subjectName!,
          teacherId: r.teacherId!,
          startTime: r.start.text.trim(),
          endTime: r.end.text.trim(),
          academicYear: _academicYear(_date),
          instituteId: widget.instituteId,
        );
        added += 1;
      } catch (e) {
        failMsg = describeApiError(e);
        break;
      }
    }

    if (added > 0) widget.onSaved();
    if (!mounted) return;
    if (failMsg == null) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('Added $added class(es) to $_shift'), backgroundColor: AbmTokens.success));
    } else {
      setState(() {
        _saving = false;
        _error = added > 0 ? 'Added $added, then failed: $failMsg' : failMsg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AbmTokens.s12),
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s8, AbmTokens.s12),
              child: Row(
                children: [
                  const Icon(LucideIcons.plusCircle, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(child: Text('Add Classes', style: AbmType.section.copyWith(color: AbmTokens.brand))),
                  AbmIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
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

  Widget _body() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AbmTokens.s16),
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
          // Date · Shift
          Row(
            children: [
              Expanded(
                child: AbmButton(
                  label: DateFormat('dd MMM yyyy').format(_date),
                  kind: AbmButtonKind.secondary,
                  icon: LucideIcons.calendar,
                  expand: true,
                  onPressed: () async {
                    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (d != null) setState(() => _date = d);
                  },
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Container(
                decoration: BoxDecoration(border: Border.all(color: AbmTokens.hairline), borderRadius: AbmTokens.br8),
                clipBehavior: Clip.antiAlias,
                child: Row(mainAxisSize: MainAxisSize.min, children: [_shiftTab('Shift-1'), _shiftTab('Shift-2')]),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          _label('Class'),
          DropdownButtonFormField<String>(
            initialValue: _classrooms.any((c) => c.name == _class) ? _class : null,
            isExpanded: true,
            decoration: _dec(),
            items: _classrooms.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
            onChanged: (v) => setState(() {
              _class = v;
              for (final r in _rows) {
                r.subjectName = null; // subjects depend on class
              }
            }),
          ),
          const SizedBox(height: AbmTokens.s16),
          Text('Periods', style: AbmType.name.copyWith(color: AbmTokens.brand)),
          const SizedBox(height: AbmTokens.s8),
          for (int i = 0; i < _rows.length; i++) _rowCard(i),
          const SizedBox(height: AbmTokens.s4),
          AbmButton(
            label: 'Add another period',
            kind: AbmButtonKind.text,
            icon: LucideIcons.plus,
            onPressed: () => setState(() => _rows.add(_ClassRow())),
          ),
        ],
      ),
    );
  }

  Widget _rowCard(int i) {
    final row = _rows[i];
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(radius: 13, backgroundColor: AbmTokens.brandSoft, child: Text('${i + 1}', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700))),
              const SizedBox(width: AbmTokens.s8),
              Text('Period ${i + 1}', style: AbmType.name.copyWith(color: AbmTokens.brand)),
              const Spacer(),
              if (_rows.length > 1)
                AbmIconButton(
                  icon: LucideIcons.trash2,
                  tooltip: 'Remove period',
                  color: AbmTokens.danger,
                  onTap: () => setState(() {
                    _rows[i].dispose();
                    _rows.removeAt(i);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 6),
          // Teacher first — choosing a teacher fills in their subject.
          DropdownButtonFormField<String>(
            key: ValueKey('teacher-$_class-$i'),
            initialValue: _teachers.any((t) => t.id == row.teacherId) ? row.teacherId : null,
            isExpanded: true,
            decoration: _dec(hint: 'Teacher'),
            items: _teachers.map((t) {
              final subj = t.primarySubject;
              return DropdownMenuItem(value: t.id, child: Text(subj.isNotEmpty ? '${t.fullName}  —  $subj' : t.fullName, overflow: TextOverflow.ellipsis));
            }).toList(),
            onChanged: (v) => setState(() {
              row.teacherId = v;
              // Auto-fill the subject with the teacher's own subject (Specialty).
              final t = _teacherById(v);
              if (t != null && t.primarySubject.isNotEmpty) row.subjectName = t.primarySubject;
            }),
          ),
          const SizedBox(height: AbmTokens.s8),
          Builder(builder: (_) {
            final subjectItems = _subjectsFor(row);
            return DropdownButtonFormField<String>(
              key: ValueKey('subject-$_class-$i-${row.teacherId}-${row.subjectName}'),
              initialValue: subjectItems.contains(row.subjectName) ? row.subjectName : null,
              isExpanded: true,
              decoration: _dec(hint: 'Subject'),
              items: subjectItems.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) => setState(() => row.subjectName = v),
            );
          }),
          const SizedBox(height: AbmTokens.s8),
          Row(
            children: [
              Expanded(child: _timeField(row.start, 'Start')),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: _timeField(row.end, 'End')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    final count = _rows.where((r) => r.subjectName != null && r.teacherId != null).length;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: const BoxDecoration(border: AbmTokens.hairTop),
      child: SizedBox(
        width: double.infinity,
        child: AbmButton(
          label: _saving
              ? 'Saving…'
              : (count == 0 ? 'Add to $_shift' : 'Add $count class(es) to $_shift'),
          icon: _saving ? null : LucideIcons.check,
          expand: true,
          onPressed: _saving || count == 0 ? null : _save,
        ),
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

  Widget _label(String text) =>
      Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(text, style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600)));

  InputDecoration _dec({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: AbmType.secondary,
        isDense: true,
        filled: true,
        fillColor: AbmTokens.fill,
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
        border: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.brand)),
      );

  Widget _shiftTab(String shift) {
    final selected = _shift == shift;
    return InkWell(
      onTap: () => setState(() => _shift = shift),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: AbmTokens.s12),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brandSoft : Colors.transparent,
          border: shift == 'Shift-1' ? const Border(right: AbmTokens.hairSide) : null,
        ),
        child: Text(shift, style: AbmType.tiny.copyWith(color: selected ? AbmTokens.brand : AbmTokens.muted, fontWeight: FontWeight.w600)),
      ),
    );
  }
}
