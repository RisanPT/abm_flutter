import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_status.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart' hide DayPeriod;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Read-only, whole-day timetable grid — every class and period at a glance,
/// laid out like a printed timetable (periods down, classes across). Opens as a
/// dialog from the Shift Planner when a planned day is tapped. Admins get an
/// Edit action (whole day, or tap a class column to edit that class).
Future<void> showDayTimetableView(
  BuildContext context, {
  required DateTime date,
  required String shift,
  required String academicYear,
  required String instituteId,
  required bool canEdit,
  required VoidCallback onEditDay,
  void Function(String classroom)? onEditClass,
}) {
  return showDialog(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => DayTimetableView(
      date: date,
      shift: shift,
      academicYear: academicYear,
      instituteId: instituteId,
      canEdit: canEdit,
      onEditDay: onEditDay,
      onEditClass: onEditClass,
    ),
  );
}

class DayTimetableView extends ConsumerStatefulWidget {
  const DayTimetableView({
    super.key,
    required this.date,
    required this.shift,
    required this.academicYear,
    required this.instituteId,
    required this.canEdit,
    required this.onEditDay,
    this.onEditClass,
  });

  final DateTime date;
  final String shift;
  final String academicYear;
  final String instituteId;
  final bool canEdit;
  final VoidCallback onEditDay;
  final void Function(String classroom)? onEditClass;

  @override
  ConsumerState<DayTimetableView> createState() => _DayTimetableViewState();
}

class _DayTimetableViewState extends ConsumerState<DayTimetableView> {
  bool _loading = true;
  String? _error;
  DayTimetable? _data;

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
      final data = await ref.read(plannerRepositoryProvider).getDayTimetable(
            date: widget.date,
            instituteId: widget.instituteId,
            academicYear: widget.academicYear,
            shift: widget.shift,
          );
      _data = data;
    } catch (e) {
      _error = '$e';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _editClass(String classroom) {
    Navigator.of(context).pop();
    widget.onEditClass?.call(classroom);
  }

  void _editDay() {
    Navigator.of(context).pop();
    widget.onEditDay();
  }

  // Natural-ish sort so STD-2 < STD-10.
  int _cmpClass(String a, String b) {
    int? na = int.tryParse(RegExp(r'\d+').firstMatch(a)?.group(0) ?? '');
    int? nb = int.tryParse(RegExp(r'\d+').firstMatch(b)?.group(0) ?? '');
    if (na != null && nb != null && na != nb) return na.compareTo(nb);
    return a.compareTo(b);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
          horizontal: isMobile ? AbmTokens.s8 : AbmTokens.s32,
          vertical: isMobile ? AbmTokens.s16 : AbmTokens.s32),
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 1000, maxHeight: size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(),
            const AbmHairline(),
            Flexible(child: _body(isMobile)),
            if (_hasGrid) ...[
              const AbmHairline(),
              _footer(),
            ],
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _header() {
    final status = _data?.isHoliday == true ? 'Holiday' : (_data?.dayStatus ?? 'Planned');
    final style = plannerStatusStyle(status);
    return Container(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s12, AbmTokens.s16),
      color: AbmTokens.brand.withValues(alpha: 0.04),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
            child: const Icon(LucideIcons.calendarDays, color: AbmTokens.brand, size: 20),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(DateFormat('EEEE, dd MMMM yyyy').format(widget.date),
                    style: AbmType.section.copyWith(color: AbmTokens.brand), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AbmTokens.s4),
                Row(
                  children: [
                    AbmStatusPill(label: widget.shift, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s8),
                    AbmStatusPill(label: style.label, color: style.color, icon: style.icon),
                  ],
                ),
              ],
            ),
          ),
          if (widget.canEdit)
            AbmButton(
              label: 'Edit',
              kind: AbmButtonKind.text,
              icon: LucideIcons.pencil,
              onPressed: _editDay,
            ),
          AbmIconButton(
            icon: LucideIcons.x,
            tooltip: 'Close',
            color: AbmTokens.muted,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────────────────────
  Widget _body(bool isMobile) {
    if (_loading) return const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return AbmEmpty(icon: LucideIcons.alertTriangle, title: 'Couldn’t load', message: _error!);
    }

    final data = _data;
    if (data == null || !data.isPlanned) {
      return AbmEmpty(
        icon: LucideIcons.calendarX,
        title: 'Not a class day',
        message: 'This date isn’t planned for ${widget.shift}.',
      );
    }
    if (data.isHoliday) {
      return const AbmEmpty(
        icon: LucideIcons.ban,
        title: 'Holiday',
        message: 'No classes are scheduled on this day.',
      );
    }

    final periods = data.periods;
    if (periods.isEmpty) {
      return AbmEmpty(
        icon: LucideIcons.coffee,
        title: 'No timetable yet',
        message: widget.canEdit
            ? 'This day is planned but empty. Tap Edit to build its timetable.'
            : 'No periods have been added for this day.',
        actionLabel: widget.canEdit ? 'Build timetable' : null,
        onAction: widget.canEdit ? _editDay : null,
      );
    }

    final classes = periods.map((p) => p.classroomName).where((s) => s.isNotEmpty).toSet().toList()..sort(_cmpClass);
    final periodNums = periods.map((p) => p.period).toSet().toList()..sort();
    final cell = <String, DayPeriod>{}; // "class|period" -> period
    final timeOf = <int, String>{};
    for (final p in periods) {
      cell['${p.classroomName}|${p.period}'] = p;
      if ((timeOf[p.period] ?? '').isEmpty && p.startTime.isNotEmpty) {
        timeOf[p.period] = p.endTime.isNotEmpty ? '${p.startTime}–${p.endTime}' : p.startTime;
      }
    }

    const periodColW = 74.0;
    final classColW = isMobile ? 126.0 : 158.0;

    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // header row
            Row(
              children: [
                _corner(periodColW),
                for (final c in classes) _classHeader(c, classColW),
              ],
            ),
            // period rows
            for (final n in periodNums)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _periodLabel(n, timeOf[n] ?? '', periodColW),
                    for (final c in classes) _gridCell(cell['$c|$n'], c, classColW),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool get _hasGrid {
    final d = _data;
    return !_loading && _error == null && d != null && d.isPlanned && !d.isHoliday && d.periods.isNotEmpty;
  }

  Widget _corner(double w) => Container(
        width: w,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: AbmTokens.brand, border: Border(right: BorderSide(color: AbmTokens.onBrand.withValues(alpha: 0.15)))),
        child: const Icon(LucideIcons.clock, size: 15, color: AbmTokens.onBrand),
      );

  Widget _classHeader(String name, double w) => Container(
        width: w,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AbmTokens.brand,
          border: Border(left: BorderSide(color: AbmTokens.onBrand.withValues(alpha: 0.12))),
        ),
        child: Text(name,
            style: AbmType.name.copyWith(color: AbmTokens.onBrand),
            maxLines: 1, overflow: TextOverflow.ellipsis),
      );

  Widget _periodLabel(int n, String time, double w) {
    return Container(
      width: w,
      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s8, horizontal: AbmTokens.s4),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AbmTokens.brandSoft,
        border: Border(top: AbmTokens.hairSide, right: AbmTokens.hairSide),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('P$n', style: AbmType.name.copyWith(color: AbmTokens.brand)),
          if (time.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(time, textAlign: TextAlign.center, style: AbmType.tiny),
          ],
        ],
      ),
    );
  }

  Widget _gridCell(DayPeriod? p, String cls, double w) {
    if (p == null || p.subjectName.isEmpty) {
      return Container(
        width: w,
        decoration: const BoxDecoration(border: Border(top: AbmTokens.hairSide, left: AbmTokens.hairSide)),
        alignment: Alignment.center,
        child: Text('—', style: AbmType.secondary.copyWith(color: AbmTokens.muted.withValues(alpha: 0.4))),
      );
    }
    final cancelled = p.status == 'Cancelled';
    final style = plannerStatusStyle(p.status);
    final tappable = widget.canEdit && widget.onEditClass != null;
    return InkWell(
      onTap: tappable ? () => _editClass(cls) : null,
      child: Container(
        width: w,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 6),
        decoration: BoxDecoration(
          color: cancelled ? AbmTokens.fill.withValues(alpha: 0.5) : style.color.withValues(alpha: 0.06),
          border: const Border(top: AbmTokens.hairSide, left: AbmTokens.hairSide),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              p.subjectName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AbmType.name.copyWith(
                color: cancelled ? AbmTokens.muted : AbmTokens.brand,
                decoration: cancelled ? TextDecoration.lineThrough : null,
                height: 1.1,
              ),
            ),
            if ((p.teacherName ?? '').isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                p.teacherName!,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AbmType.tiny.copyWith(
                  decoration: cancelled ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
            if (cancelled) ...[
              const SizedBox(height: 3),
              Text('Cancelled', style: AbmType.tiny.copyWith(color: style.color, fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _footer() {
    final tappable = widget.canEdit && widget.onEditClass != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
      child: Row(
        children: [
          const Icon(LucideIcons.info, size: 13, color: AbmTokens.muted),
          const SizedBox(width: AbmTokens.s8),
          Expanded(
            child: Text(
              tappable ? 'Tap any class column to edit that class’s timetable.' : 'Read-only timetable view.',
              style: AbmType.tiny,
            ),
          ),
          AbmButton(
            label: 'Close',
            kind: AbmButtonKind.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
