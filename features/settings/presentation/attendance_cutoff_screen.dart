import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Admin / principal screen to set the auto-absent cut-off time per shift + weekday.
/// If a scheduled teacher isn't marked present by this time, the teacher report
/// auto-marks them Absent. A weekday with no time set has no cut-off.
class AttendanceCutoffScreen extends ConsumerStatefulWidget {
  const AttendanceCutoffScreen({super.key});

  @override
  ConsumerState<AttendanceCutoffScreen> createState() => _AttendanceCutoffScreenState();
}

class _AttendanceCutoffScreenState extends ConsumerState<AttendanceCutoffScreen> {
  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  static const _shifts = ['Shift-1', 'Shift-2'];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  // shift -> weekday(0-6) -> 'HH:mm'
  final Map<String, Map<int, String>> _cutoffs = {'Shift-1': {}, 'Shift-2': {}};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final list = await ref.read(plannerRepositoryProvider).getAttendanceCutoffs(id);
      for (final e in list) {
        final shift = e['shift']?.toString();
        final weekday = (e['weekday'] as num?)?.toInt();
        final time = e['time']?.toString();
        if (shift != null && weekday != null && time != null && time.isNotEmpty && _cutoffs.containsKey(shift)) {
          _cutoffs[shift]![weekday] = time;
        }
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = friendlyErrorMessage(e); });
    }
  }

  TimeOfDay? _parse(String? hhmm) {
    if (hhmm == null) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    return TimeOfDay(hour: int.parse(m.group(1)!), minute: int.parse(m.group(2)!));
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime(String shift, int weekday) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parse(_cutoffs[shift]?[weekday]) ?? const TimeOfDay(hour: 8, minute: 0),
    );
    if (picked != null) setState(() => _cutoffs[shift]![weekday] = _fmt(picked));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final payload = <Map<String, dynamic>>[];
      for (final shift in _shifts) {
        _cutoffs[shift]!.forEach((weekday, time) {
          payload.add({'shift': shift, 'weekday': weekday, 'time': time});
        });
      }
      await ref.read(plannerRepositoryProvider).setAttendanceCutoffs(id, payload);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cut-off times saved'), backgroundColor: AbmTokens.success),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(title: 'Attendance Cut-off Times', showBack: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AbmTokens.brand))
          : _error != null
              ? AbmError(
                  message: _error!,
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _load();
                  },
                )
              : ListView(
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  children: [
                    Text(
                      'Set the time by which a scheduled teacher must be marked present. After this time, teachers still not marked are automatically shown as Absent in the report. Leave a day blank for no cut-off.',
                      style: AbmType.secondary,
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    for (final shift in _shifts) _shiftSection(shift),
                    const SizedBox(height: AbmTokens.s24),
                    AbmButton(
                      label: _saving ? 'Saving…' : 'Save',
                      expand: true,
                      onPressed: _saving ? null : _save,
                    ),
                    const SizedBox(height: AbmTokens.s24),
                  ],
                ),
    );
  }

  Widget _shiftSection(String shift) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s16),
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(shift, style: AbmType.section),
          const SizedBox(height: AbmTokens.s8),
          for (int wd = 0; wd < 7; wd++) _weekdayRow(shift, wd),
        ],
      ),
    );
  }

  Widget _weekdayRow(String shift, int weekday) {
    final time = _cutoffs[shift]?[weekday];
    final tod = _parse(time);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
      child: Row(
        children: [
          SizedBox(width: 44, child: Text(_weekdays[weekday], style: AbmType.body)),
          const Spacer(),
          if (tod != null) ...[
            AbmPressable(
              onTap: () => _pickTime(shift, weekday),
              borderRadius: AbmTokens.br8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.25)),
                ),
                child: Text(tod.format(context), style: AbmType.name.copyWith(color: AbmTokens.brand)),
              ),
            ),
            IconButton(
              icon: const Icon(LucideIcons.x, size: 18, color: AbmTokens.muted),
              tooltip: 'Remove cut-off',
              onPressed: () => setState(() => _cutoffs[shift]!.remove(weekday)),
            ),
          ] else
            TextButton.icon(
              onPressed: () => _pickTime(shift, weekday),
              icon: const Icon(LucideIcons.plus, size: 16, color: AbmTokens.brand),
              label: Text('Set time', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}
