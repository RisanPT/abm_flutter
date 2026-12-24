import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

const _statuses = ['Present', 'Absent', 'Late'];

/// Attendance sheet for one published scheduled class.
Future<void> showClassAttendanceSheet(
  BuildContext context, {
  required String scheduledClassId,
  required String classroomName,
  required String subjectName,
  required int period,
  String shift = '',
  VoidCallback? onSaved,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AbmTokens.canvas,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
    ),
    builder: (_) => ClassAttendanceSheet(
      scheduledClassId: scheduledClassId,
      classroomName: classroomName,
      subjectName: subjectName,
      period: period,
      shift: shift,
      onSaved: onSaved,
    ),
  );
}

class ClassAttendanceSheet extends ConsumerStatefulWidget {
  const ClassAttendanceSheet({
    super.key,
    required this.scheduledClassId,
    required this.classroomName,
    required this.subjectName,
    required this.period,
    this.shift = '',
    this.onSaved,
  });

  final String scheduledClassId;
  final String classroomName;
  final String subjectName;
  final int period;
  final String shift;
  final VoidCallback? onSaved;

  @override
  ConsumerState<ClassAttendanceSheet> createState() => _ClassAttendanceSheetState();
}

class _ClassAttendanceSheetState extends ConsumerState<ClassAttendanceSheet> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<StudentModel> _students = [];
  final Map<String, String> _status = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final instituteId = ref.read(selectedInstituteProvider).id;
      final allStudents = await ref.read(studentRepositoryProvider).getStudents(
            classroom: widget.classroomName,
            instituteId: instituteId,
          );
      // Restrict the roster to this class's shift (a classroom can host a
      // different group of students per shift).
      final students = widget.shift.isEmpty
          ? allStudents
          : allStudents.where((s) => s.shift == widget.shift).toList();
      final existing = await ref.read(plannerRepositoryProvider).getClassAttendance(
            scheduledClassId: widget.scheduledClassId,
            type: 'Student',
            instituteId: instituteId,
          );
      _students = students;
      for (final s in students) {
        _status[s.id] = existing[s.id] ?? 'Present';
      }
    } catch (e) {
      _error = describeApiError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(plannerRepositoryProvider).markClassAttendance(
            scheduledClassId: widget.scheduledClassId,
            type: 'Student',
            records: _students.map((s) => {'studentId': s.id, 'status': _status[s.id] ?? 'Present'}).toList(),
          );
      widget.onSaved?.call();
      if (mounted) {
        // Capture the messenger before popping — after pop this State is
        // unmounted and its context is defunct.
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(const SnackBar(
          content: Text('Attendance saved'),
          backgroundColor: AbmTokens.success,
        ));
      }
    } catch (e) {
      setState(() => _error = describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _markAllPresent() {
    setState(() {
      for (final s in _students) {
        _status[s.id] = 'Present';
      }
    });
  }

  Color _statusColor(String s) => switch (s) {
        'Present' => AbmTokens.success,
        'Late' => AbmTokens.warning,
        _ => AbmTokens.danger,
      };

  @override
  Widget build(BuildContext context) {
    final total = _students.length;
    final present = _status.values.where((v) => v == 'Present').length;
    final late = _status.values.where((v) => v == 'Late').length;
    final absent = _status.values.where((v) => v == 'Absent').length;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Grab handle.
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: AbmTokens.s12, bottom: AbmTokens.s4),
              decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2)),
            ),
            // Header.
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s8, AbmTokens.s8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br12),
                    child: const Icon(LucideIcons.clipboardCheck, color: AbmTokens.brand, size: 20),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.classroomName,
                            style: AbmType.name.copyWith(color: AbmTokens.brand),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text('Period ${widget.period} • ${widget.subjectName}',
                            style: AbmType.secondary,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  AbmIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // Count + bulk action.
            if (!_loading && _students.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s8, AbmTokens.s8),
                child: Row(
                  children: [
                    Text('$total ${total == 1 ? 'student' : 'students'}',
                        style: AbmType.secondary),
                    const Spacer(),
                    AbmButton(
                      label: 'Mark all present',
                      kind: AbmButtonKind.text,
                      icon: LucideIcons.checkCheck,
                      onPressed: _markAllPresent,
                    ),
                  ],
                ),
              ),
            const AbmHairline(),
            // Body.
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AbmTokens.s8),
                child: AbmListSkeleton(rows: 6),
              )
            else if (_students.isEmpty)
              SizedBox(
                height: 220,
                child: AbmEmpty(
                  icon: LucideIcons.userX,
                  title: 'No students',
                  message: 'No students in ${widget.classroomName}.',
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: AbmTokens.s8),
                  itemCount: _students.length,
                  separatorBuilder: (_, _) => const AbmHairline(indent: 64),
                  itemBuilder: (_, i) {
                    final s = _students[i];
                    final current = _status[s.id] ?? 'Present';
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
                      child: Row(
                        children: [
                          AbmAvatar(name: s.fullName, radius: 20),
                          const SizedBox(width: AbmTokens.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.fullName,
                                    style: AbmType.name,
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                if (s.admissionNumber.isNotEmpty)
                                  Text('Adm: ${s.admissionNumber}',
                                      style: AbmType.tiny,
                                      maxLines: 1, overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ),
                          const SizedBox(width: AbmTokens.s8),
                          _StatusSelector(
                            current: current,
                            colorOf: _statusColor,
                            onChanged: (st) => setState(() => _status[s.id] = st),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, 0),
                child: Text(_error!, style: AbmType.secondary.copyWith(color: AbmTokens.danger)),
              ),
            // Footer: tally + save.
            Container(
              padding: EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s12 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: AbmTokens.canvas,
                border: AbmTokens.hairTop,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_loading && _students.isNotEmpty) ...[
                    Row(
                      children: [
                        _Tally(color: AbmTokens.success, label: 'Present', value: present),
                        const SizedBox(width: AbmTokens.s12),
                        _Tally(color: AbmTokens.warning, label: 'Late', value: late),
                        const SizedBox(width: AbmTokens.s12),
                        _Tally(color: AbmTokens.danger, label: 'Absent', value: absent),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s12),
                  ],
                  AbmButton(
                    label: _saving ? 'Saving…' : 'Save Attendance',
                    icon: _saving ? null : LucideIcons.save,
                    expand: true,
                    onPressed: _saving || _students.isEmpty ? null : _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact, touch-friendly Present / Absent / Late segmented control.
class _StatusSelector extends StatelessWidget {
  const _StatusSelector({required this.current, required this.colorOf, required this.onChanged});
  final String current;
  final Color Function(String) colorOf;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _statuses.map((st) {
          final selected = current == st;
          final color = colorOf(st);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(st),
            child: AnimatedContainer(
              duration: AbmTokens.fast,
              width: 36,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? color : Colors.transparent,
                borderRadius: AbmTokens.br8,
              ),
              child: Text(
                st[0],
                style: AbmType.name.copyWith(
                  color: selected ? AbmTokens.onBrand : color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _Tally extends StatelessWidget {
  const _Tally({required this.color, required this.label, required this.value});
  final Color color;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: AbmTokens.s4),
        Text('$value $label',
            style: AbmType.tiny.copyWith(color: AbmTokens.muted, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
