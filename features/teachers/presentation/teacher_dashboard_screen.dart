import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/attendance/presentation/class_attendance_sheet.dart';
import 'package:abm_madrasa/features/timetable/domain/planning_models.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

class TeacherDashboardScreen extends ConsumerWidget {
  const TeacherDashboardScreen({super.key, this.teacherId});

  /// When null, the backend resolves the logged-in teacher.
  final String? teacherId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AbmTokens.canvas,
        appBar: AbmTopBar(
          title: 'My Classes',
          subtitle: DateFormat('EEEE, dd MMMM').format(instituteToday()),
        ),
        body: Column(
          children: [
            Container(
              color: AbmTokens.canvas,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelColor: AbmTokens.brand,
                      indicatorColor: AbmTokens.brand,
                      indicatorWeight: 3,
                      indicatorSize: TabBarIndicatorSize.label,
                      unselectedLabelColor: AbmTokens.muted,
                      labelStyle: AbmType.name,
                      unselectedLabelStyle: AbmType.body,
                      tabs: const [
                        Tab(text: 'Today'),
                        Tab(text: 'Upcoming'),
                        Tab(text: 'Completed'),
                      ],
                    ),
                  ),
                  const AbmHairline(),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _ScheduleList(scope: 'today', teacherId: teacherId),
                  _ScheduleList(scope: 'upcoming', teacherId: teacherId),
                  _ScheduleList(scope: 'completed', teacherId: teacherId),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleList extends ConsumerWidget {
  const _ScheduleList({required this.scope, this.teacherId});
  final String scope;
  final String? teacherId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(teacherScheduleProvider(scope, teacherId: teacherId));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
        child: AbmListSkeleton(rows: 5),
      ),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () =>
            ref.invalidate(teacherScheduleProvider(scope, teacherId: teacherId)),
      ),
      data: (classes) {
        void refresh() =>
            ref.invalidate(teacherScheduleProvider(scope, teacherId: teacherId));

        // Upcoming / Completed keep the plain list + full-screen empty state.
        if (scope != 'today') {
          if (classes.isEmpty) return _empty(scope);
          return RefreshIndicator(
            color: AbmTokens.brand,
            onRefresh: () async => refresh(),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: classes.length,
              itemBuilder: (_, i) =>
                  _ClassCard(c: classes[i], onRefresh: refresh),
            ),
          );
        }

        // Today = a mini dashboard: overview + quick access + today's classes,
        // so the grid is always there even on a day with no classes.
        return RefreshIndicator(
          color: AbmTokens.brand,
          onRefresh: () async => refresh(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
                AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _TodayHero(classes: classes),
              // Quick access only on the teacher's own dashboard, not when an
              // admin is viewing a specific teacher via ?teacherId=.
              if (teacherId == null) const _TeacherQuickServices(),
              const SizedBox(height: AbmTokens.s24),
              Row(
                children: [
                  const Icon(LucideIcons.clock, size: 18, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                      child: Text("Today's classes", style: AbmType.section)),
                  Text('${classes.length}',
                      style: AbmType.tiny.copyWith(
                          color: AbmTokens.muted, fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              if (classes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AbmTokens.s24),
                  child: Column(
                    children: [
                      const Icon(LucideIcons.calendarCheck,
                          size: 36, color: AbmTokens.muted),
                      const SizedBox(height: AbmTokens.s8),
                      Text('No classes today', style: AbmType.name),
                      const SizedBox(height: 2),
                      Text('Enjoy your day!', style: AbmType.secondary),
                    ],
                  ),
                )
              else
                for (final c in classes) _ClassCard(c: c, onRefresh: refresh),
            ],
          ),
        );
      },
    );
  }

  Widget _empty(String scope) {
    const titles = {
      'today': 'No classes today',
      'upcoming': 'No upcoming classes',
      'completed': 'No completed classes',
    };
    const messages = {
      'today': 'Enjoy your day!',
      'upcoming': 'Nothing scheduled ahead yet.',
      'completed': 'Nothing to show here.',
    };
    return AbmEmpty(
      icon: LucideIcons.calendarCheck,
      title: titles[scope] ?? 'Nothing here',
      message: messages[scope],
    );
  }
}

/// Brand banner summarising the teacher's day: total classes, how many still
/// need attendance, and how many are done.
class _TodayHero extends StatelessWidget {
  const _TodayHero({required this.classes});
  final List<TeacherClass> classes;

  @override
  Widget build(BuildContext context) {
    bool isAttendancePeriod(TeacherClass c) {
      final isSaturday = c.date.weekday == DateTime.saturday;
      return c.shift == 'Shift-2'
          ? (isSaturday ? (c.period == 1 || c.period == 2) : c.period == 1)
          : c.period == 1;
    }

    final total = classes.length;
    final attendanceClasses = classes.where(isAttendancePeriod).toList();
    final marked = attendanceClasses.where((c) => c.alreadyMarked).length;
    final pending =
        attendanceClasses.where((c) => c.attendanceEnabled && !c.alreadyMarked).length;

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s16),
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.brand,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.sun, color: AbmTokens.gold, size: 20),
              const SizedBox(width: AbmTokens.s8),
              Text('Today’s Overview',
                  style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
              const Spacer(),
              Text(DateFormat('dd MMM').format(instituteToday()),
                  style: AbmType.secondary
                      .copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.8))),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          Row(
            children: [
              _HeroStat(value: total, label: 'Classes', icon: LucideIcons.bookOpen),
              _heroDivider(),
              _HeroStat(
                  value: pending,
                  label: 'To mark',
                  icon: LucideIcons.clock,
                  accent: AbmTokens.gold),
              _heroDivider(),
              _HeroStat(value: marked, label: 'Done', icon: LucideIcons.checkCircle2),
            ],
          ),
          if (pending == 0 && total > 0) ...[
            const SizedBox(height: AbmTokens.s12),
            Row(
              children: [
                const Icon(LucideIcons.partyPopper, size: 15, color: AbmTokens.gold),
                const SizedBox(width: AbmTokens.s4),
                Text('All attendance marked for today',
                    style: AbmType.secondary
                        .copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.9))),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _heroDivider() => Container(
      width: 1, height: 34, color: AbmTokens.onBrand.withValues(alpha: 0.18));
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.value,
    required this.label,
    required this.icon,
    this.accent,
  });
  final int value;
  final String label;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? AbmTokens.onBrand;
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 16, color: color.withValues(alpha: 0.9)),
          const SizedBox(height: AbmTokens.s4),
          Text('$value', style: AbmType.stat.copyWith(color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: AbmType.tiny
                  .copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.75))),
        ],
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({required this.c, required this.onRefresh});
  final TeacherClass c;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final isSaturday = c.date.weekday == DateTime.saturday;
    final isPeriodAllowed = c.shift == 'Shift-2'
        ? (isSaturday ? (c.period == 1 || c.period == 2) : c.period == 1)
        : c.period == 1;

    final marked = c.alreadyMarked;
    final canMark = isPeriodAllowed && c.attendanceEnabled;
    final accent = marked
        ? AbmTokens.success
        : canMark
            ? AbmTokens.brand
            : AbmTokens.muted;

    final hasTime = c.startTime.isNotEmpty;

    final timeBlock = Container(
      width: 62,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AbmTokens.r12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            hasTime ? c.startTime : 'P${c.period}',
            style: AbmType.name.copyWith(color: accent),
          ),
          const SizedBox(height: 2),
          Text(
            hasTime ? c.endTime : 'Period',
            style: AbmType.tiny,
          ),
        ],
      ),
    );

    final subtitleParts = [
      c.classroomName,
      'Period ${c.period}',
      if (c.room.isNotEmpty) c.room,
    ].where((s) => s.isNotEmpty).join('  •  ');

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          c.subjectName.isEmpty ? 'Class' : c.subjectName,
          style: AbmType.name.copyWith(color: AbmTokens.ink),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(
          subtitleParts,
          style: AbmType.secondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          DateFormat('EEE, dd MMM').format(c.date),
          style: AbmType.tiny,
        ),
      ],
    );

    // Status pill: only shown for periods where attendance is taken (1st period,
    // or 2nd period on Shift-2 Saturdays). 2nd/3rd/later periods have no options.
    Widget? statusPill;
    if (isPeriodAllowed) {
      if (marked) {
        statusPill = const AbmStatusPill(
            label: 'Marked', color: AbmTokens.success, icon: LucideIcons.checkCircle2);
      } else if (!canMark) {
        statusPill = const AbmStatusPill(
            label: 'Class Teacher Only', color: AbmTokens.muted, icon: LucideIcons.lock);
      }
    }

    void openSheet() => showClassAttendanceSheet(
          context,
          scheduledClassId: c.id,
          classroomName: c.classroomName,
          subjectName: c.subjectName,
          period: c.period,
          shift: c.shift,
          onSaved: onRefresh,
        );

    final markButton = AbmButton(
      label: marked ? 'Edit Attendance' : 'Mark Attendance',
      icon: marked ? LucideIcons.edit3 : LucideIcons.clipboardCheck,
      kind: marked ? AbmButtonKind.secondary : AbmButtonKind.primary,
      expand: true,
      onPressed: openSheet,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: canMark ? openSheet : null,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 5, color: accent),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 620;
                        return Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  timeBlock,
                                  const SizedBox(width: 14),
                                  Expanded(child: info),
                                  if (statusPill != null && !compact) ...[
                                    const SizedBox(width: AbmTokens.s8),
                                    statusPill,
                                  ],
                                  if (canMark && !compact) ...[
                                    const SizedBox(width: AbmTokens.s12),
                                    SizedBox(width: marked ? 175 : 190, child: markButton),
                                  ],
                                ],
                              ),
                              if (compact && (statusPill != null || canMark)) ...[
                                const SizedBox(height: 12),
                                if (statusPill != null) ...[
                                  statusPill,
                                  if (canMark) const SizedBox(height: 10),
                                ],
                                if (canMark) markButton,
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quick-access grid on the teacher's own dashboard — mirrors the student
/// portal's "Quick services". Each tile is gated by the signed-in user's
/// effective module permissions, so a module an admin has turned off for the
/// role hides its tile (same rule as the sidebar/bottom-bar navigation).
class _TeacherQuickServices extends ConsumerWidget {
  const _TeacherQuickServices();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authControllerProvider).value?.role ?? AppRoles.teacher;
    final allowed = ref
        .read(permissionControllerProvider.notifier)
        .getPermissionsForRole(role);

    // (route, icon, label, accent, gating module — null = always shown)
    final all = <(String, IconData, String, Color, AppModule?)>[
      (RouteNames.hifz, LucideIcons.bookOpen, 'Hifz', AbmTokens.brand, AppModule.hifz),
      (RouteNames.homework, LucideIcons.bookMarked, 'Homework', AbmTokens.brand, AppModule.homework),
      (RouteNames.materials, LucideIcons.bookCopy, 'Materials', AbmTokens.brand, AppModule.studyMaterials),
      (RouteNames.exams, LucideIcons.award, 'Exams', AbmTokens.gold, AppModule.exams),
      (RouteNames.students, LucideIcons.users, 'Students', AbmTokens.brand, AppModule.students),
      (RouteNames.progressReports, LucideIcons.trendingUp, 'Progress', AbmTokens.brand, AppModule.progressReports),
      (RouteNames.timetable, LucideIcons.calendarDays, 'Timetable', AbmTokens.brand, AppModule.timetable),
      (RouteNames.studentLeave, LucideIcons.calendarOff, 'Leaves', AbmTokens.danger, AppModule.studentLeave),
      (RouteNames.staffCheckin, LucideIcons.userCheck, 'Check-in', AbmTokens.success, AppModule.teacherCheckIn),
      (RouteNames.profile, LucideIcons.userCog, 'Profile', AbmTokens.muted, null),
    ];
    final items = all
        .where((it) => it.$5 == null || role.canAccess(it.$5!, allowed))
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AbmTokens.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.layoutGrid, size: 18, color: AbmTokens.brand),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: Text('Quick access', style: AbmType.section)),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          for (int row = 0; row < items.length; row += 4) ...[
            if (row > 0) const SizedBox(height: AbmTokens.s12),
            Row(
              children: [
                for (int i = row; i < row + 4; i++) ...[
                  if (i > row) const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: i < items.length
                        ? _svcTile(context, items[i])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _svcTile(
      BuildContext context, (String, IconData, String, Color, AppModule?) it) {
    final (route, icon, label, color, _) = it;
    return AbmPressable(
      onTap: () => context.push(route),
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br12,
      child: Container(
        padding: const EdgeInsets.symmetric(
            vertical: AbmTokens.s12, horizontal: AbmTokens.s4),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: AbmTokens.br12,
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(height: AbmTokens.s8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AbmType.tiny
                  .copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
