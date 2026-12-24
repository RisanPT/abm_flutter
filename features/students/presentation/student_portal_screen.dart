import 'dart:math' as math;
import 'dart:typed_data';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:go_router/go_router.dart';
import 'package:abm_madrasa/features/notifications/presentation/notifications_screen.dart';
import 'package:abm_madrasa/features/notifications/presentation/bug_report.dart';
import 'package:abm_madrasa/features/students/data/student_portal_repository.dart';
import 'package:abm_madrasa/features/students/presentation/report_card_pdf.dart';
import 'package:abm_madrasa/features/exams/data/exam_repository.dart';
import 'package:abm_madrasa/features/exams/presentation/report_card_pdf.dart' as exam_pdf;
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Student portal — redesigned (Phase 2). Flat canvas, hairline cards, brand
/// green and gold as accents only. Presentation-only conversion: the same
/// providers, repository calls, navigation, callbacks and payloads as before.
class StudentPortalScreen extends ConsumerStatefulWidget {
  const StudentPortalScreen({super.key});
  @override
  ConsumerState<StudentPortalScreen> createState() => _StudentPortalScreenState();
}

class _StudentPortalScreenState extends ConsumerState<StudentPortalScreen> {
  int _tab = 1; // 0 = Schedule, 1 = Home, 2 = Fees

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(studentPortalProvider);
    return SelectionArea(
      child: Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: async.when(
          loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
          error: (e, _) => SafeArea(
            child: AbmError(
              message: friendlyErrorMessage(e),
              onRetry: () => ref.invalidate(studentPortalProvider),
            ),
          ),
          data: (data) => switch (_tab) {
            0 => _ScheduleTab(profile: data.profile),
            2 => _FeesTab(data: data),
            _ => _HomeTab(data: data, goTab: (i) => setState(() => _tab = i)),
          },
        ),
        bottomNavigationBar: async.maybeWhen(
          data: (_) => _BottomNav(index: _tab, onTap: (i) => setState(() => _tab = i)),
          orElse: () => null,
        ),
      ),
    );
  }
}

// ── Bottom navigation (flat token bar) ───────────────────────────────────────
class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairTop),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              Expanded(child: _navItem(0, LucideIcons.calendarDays, 'Schedule')),
              Expanded(child: _navItem(1, LucideIcons.home, 'Home')),
              Expanded(child: _navItem(2, LucideIcons.wallet, 'Fees')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final active = index == i;
    final color = active ? AbmTokens.brand : AbmTokens.muted;
    return Tooltip(
      message: label,
      child: AbmPressable(
        onTap: () => onTap(i),
        haptic: true,
        semanticLabel: label,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: AbmTokens.s4),
              Text(
                label,
                style: AbmType.tiny.copyWith(
                  color: color,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── HOME TAB ─────────────────────────────────────────────────────────────────
class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.data, required this.goTab});
  final StudentPortalData data;
  final ValueChanged<int> goTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      color: AbmTokens.brand,
      onRefresh: () async {
        ref.invalidate(studentPortalProvider);
        ref.invalidate(studentTimetableProvider);
        ref.invalidate(myNotificationsProvider);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _TopHeader(data: data)),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _AttendanceFeeCard(data: data, onPay: () => goTab(2)),
                if (data.profile.profileEditEnabled) ...[
                  const SizedBox(height: AbmTokens.s12),
                  _ProfileCorrectionBanner(
                    until: data.profile.profileEditUntil,
                    onTap: () => showEditStudentProfileSheet(context, data.profile),
                  ),
                ],
                const SizedBox(height: AbmTokens.s24),
                _UrgentCircular(onTap: () => _push(context, const NotificationsScreen())),
                _QuickServices(onTap: (a) => _onAction(context, ref, a)),
                const SizedBox(height: AbmTokens.s24),
                _TodayLiveClasses(onOpenSchedule: () => goTab(0)),
                const SizedBox(height: AbmTokens.s24),
                _PerformanceStanding(
                  data: data,
                  onViewAll: () => _push(context, _ResultsPage(reports: data.reports, profile: data.profile)),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  void _onAction(BuildContext context, WidgetRef ref, String a) {
    switch (a) {
      case 'schedule':
        goTab(0);
        break;
      case 'fees':
        goTab(2);
        break;
      case 'results':
        context.push(RouteNames.myResults);
        break;
      case 'hifz':
        context.push(RouteNames.myHifz);
        break;
      case 'homework':
        context.push(RouteNames.myHomework);
        break;
      case 'leave':
        context.push(RouteNames.myLeave);
        break;
      case 'materials':
      case 'kitab':
        _push(context, _MaterialsPage());
        break;
      case 'announcements':
        _push(context, const NotificationsScreen());
        break;
      case 'academic':
        showAcademicInfoSheet(context, data.profile);
        break;
      case 'id':
        showStudentIdCard(context, data.profile);
        break;
      case 'profile':
        showProfileSheet(context, data.profile,
            onEditProfile: data.profile.profileEditEnabled
                ? () => showEditStudentProfileSheet(context, data.profile)
                : null,
            onChangePassword: () => showChangeStudentPasswordDialog(context, ref),
            onReportBug: () => showBugReportDialog(context, ref),
            onLogout: () => ref.read(authControllerProvider.notifier).logout());
        break;
    }
  }

  void _push(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }
}

int? _minsOf(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length < 2) return null;
  final h = int.tryParse(parts[0].trim());
  final m = int.tryParse(parts[1].trim());
  if (h == null || m == null) return null;
  return h * 60 + m;
}

String _academicYearNow() {
  final n = DateTime.now();
  return n.month >= 6 ? '${n.year}–${n.year + 1}' : '${n.year - 1}–${n.year}';
}

// ── Top header: flat wordmark bar + greeting + profile ─────────────────────────
class _TopHeader extends ConsumerWidget {
  const _TopHeader({required this.data});
  final StudentPortalData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = data.profile;
    final unread = ref.watch(unreadCountProvider);
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairBottom),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s8, AbmTokens.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Brand bar: logo + wordmark + bell + QR.
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      'assets/images/abm_logo.png',
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(LucideIcons.school, color: AbmTokens.brand, size: 20),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('STUDENT PORTAL', style: AbmType.tiny.copyWith(color: AbmTokens.gold, letterSpacing: 1.1, fontWeight: FontWeight.w700)),
                        Text('Anas Bin Malik Madrasa', style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  AbmIconButton(
                    icon: LucideIcons.bell,
                    tooltip: 'Notifications',
                    badge: unread > 0,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                    ),
                  ),
                  AbmIconButton(
                    icon: LucideIcons.qrCode,
                    tooltip: 'Student ID card',
                    color: AbmTokens.gold,
                    onTap: () => showStudentIdCard(context, p),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              // Greeting + profile.
              Row(
                children: [
                  AbmPressable(
                    onTap: () => showProfileSheet(context, p,
                        onChangePassword: () => showChangeStudentPasswordDialog(context, ref),
                        onReportBug: () => showBugReportDialog(context, ref),
                        onLogout: () => ref.read(authControllerProvider.notifier).logout()),
                    semanticLabel: p.fullName,
                    child: AbmAvatar(name: p.fullName, photoUrl: p.photoUrl, radius: 26, ring: true),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('As-salamu alaykum', style: AbmType.secondary),
                        const SizedBox(height: 2),
                        Text(p.fullName, style: AbmType.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: AbmTokens.s8),
                        Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s4,
                          children: [
                            _chip([p.grade, if ((p.shift ?? '').isNotEmpty) p.shift!].join('  •  '), AbmTokens.brand),
                            _chip(_academicYearNow(), AbmTokens.muted),
                            if (p.admissionNumber.isNotEmpty) _chip('STU · ${p.admissionNumber}', AbmTokens.gold),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Attendance + Fee card ─────────────────────────────────────────────────────
class _AttendanceFeeCard extends StatelessWidget {
  const _AttendanceFeeCard({required this.data, required this.onPay});
  final StudentPortalData data;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final a = data.attendance;
    final f = data.fees;
    final ringColor = a.percentage >= 75
        ? AbmTokens.success
        : (a.percentage >= 50 ? AbmTokens.warning : AbmTokens.danger);
    final attLabel = a.percentage >= 90 ? 'Exemplary' : (a.percentage >= 75 ? 'On track' : 'Needs focus');
    final hasDue = f.balance > 0;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  SizedBox(
                    width: 54,
                    height: 54,
                    child: CustomPaint(
                      painter: _RingPainter(a.percentage / 100, ringColor, AbmTokens.hairline, 6),
                      child: Center(
                        child: Text('${a.percentage}%', style: AbmType.name.copyWith(color: AbmTokens.brand)),
                      ),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('ATTENDANCE', style: AbmType.tiny.copyWith(letterSpacing: 0.6, fontWeight: FontWeight.w700)),
                        Text('${a.present}/${a.total} days', style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Row(children: [
                          Icon(LucideIcons.medal, size: 13, color: ringColor),
                          const SizedBox(width: AbmTokens.s4),
                          Flexible(
                            child: Text(attLabel,
                                style: AbmType.tiny.copyWith(color: ringColor, fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: AbmTokens.s12), color: AbmTokens.hairline),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text('TUITION FEE',
                          style: AbmType.tiny.copyWith(letterSpacing: 0.6, fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (hasDue) ...[
                      const SizedBox(width: AbmTokens.s4),
                      _chip('Due soon', AbmTokens.warning),
                    ],
                  ]),
                  const SizedBox(height: 2),
                  Text('SAR ${f.balance.toStringAsFixed(0)}',
                      style: AbmType.section.copyWith(color: hasDue ? AbmTokens.danger : AbmTokens.success),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: AbmTokens.s8),
                  AbmPressable(
                    onTap: onPay,
                    haptic: true,
                    semanticLabel: hasDue ? 'Pay now' : 'View fees',
                    borderRadius: AbmTokens.br8,
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: hasDue ? AbmTokens.brand : AbmTokens.success,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(hasDue ? 'Pay now' : 'View',
                            style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.w700)),
                        const Icon(LucideIcons.chevronRight, size: 15, color: AbmTokens.onBrand),
                      ]),
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s4),
                  Text(hasDue ? 'Balance outstanding' : 'All fees cleared',
                      style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Urgent circular (top important announcement) ──────────────────────────────
class _UrgentCircular extends ConsumerWidget {
  const _UrgentCircular({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myNotificationsProvider);
    // Surface the first UNREAD Important notice as an urgent circular; nothing
    // shows once it has been read (or when there are no important notices).
    final ann = async.maybeWhen(
      data: (feed) {
        for (final n in feed.items) {
          if (n.isImportant && !n.read) return n;
        }
        return null;
      },
      orElse: () => null,
    );
    if (ann == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AbmTokens.s8, bottom: AbmTokens.s24),
      child: AbmPressable(
        onTap: onTap,
        borderRadius: AbmTokens.br12,
        semanticLabel: ann.title,
        child: Container(
          padding: const EdgeInsets.all(AbmTokens.s12),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.gold.withValues(alpha: 0.4)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AbmTokens.goldSoft, borderRadius: AbmTokens.br8),
                child: const Icon(LucideIcons.megaphone, size: 19, color: AbmTokens.gold),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(ann.isImportant ? 'URGENT CIRCULAR' : 'CIRCULAR',
                              style: AbmType.tiny.copyWith(color: AbmTokens.gold, letterSpacing: 0.8, fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ),
                        if (ann.createdAt != null)
                          Text(DateFormat('dd MMM').format(ann.createdAt!), style: AbmType.tiny),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s4),
                    Text(ann.title, style: AbmType.name),
                    if (ann.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(ann.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: AbmType.secondary),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Quick services grid ───────────────────────────────────────────────────────
class _QuickServices extends ConsumerWidget {
  const _QuickServices({required this.onTap});
  final ValueChanged<String> onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Admin-controlled student access: hide a self-service tile if the admin has
    // turned that module off for students (Module Permissions → Student access).
    final perms = ref.watch(permissionControllerProvider).value;
    final studentMatch = (perms ?? []).where((p) => p.role == AppRoles.student);
    final allowed = studentMatch.isEmpty
        ? (kDefaultRolePermissions[AppRoles.student] ?? const <String>{})
        : studentMatch.first.permissions.toSet();
    // Tile id → the module that gates it (tiles without an entry are always shown).
    const gate = {
      'hifz': 'hifz',
      'homework': 'homework',
      'results': 'exams',
      'leave': 'studentLeave',
      'kitab': 'studyMaterials',
    };
    final items = <(String, IconData, String, Color, int)>[
      ('hifz', LucideIcons.bookOpen, 'Hifz', AbmTokens.brand, 0),
      ('homework', LucideIcons.bookMarked, 'Homework', AbmTokens.brand, 0),
      ('results', LucideIcons.award, 'Results', AbmTokens.gold, 0),
      ('leave', LucideIcons.calendarOff, 'Leave', AbmTokens.danger, 0),
      ('kitab', LucideIcons.bookCopy, 'Materials', AbmTokens.brand, 0),
      ('fees', LucideIcons.receipt, 'Fees', AbmTokens.success, 0),
      ('id', LucideIcons.contact, 'ID Pass', AbmTokens.gold, 0),
      ('profile', LucideIcons.userCog, 'Profile', AbmTokens.muted, 0),
    ].where((it) => !gate.containsKey(it.$1) || allowed.contains(gate[it.$1])).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.layoutGrid, size: 18, color: AbmTokens.brand),
            const SizedBox(width: AbmTokens.s8),
            Expanded(child: Text('Quick services', style: AbmType.section)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
              decoration: BoxDecoration(
                color: AbmTokens.fill,
                borderRadius: AbmTokens.brFull,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Text('Madrasa Hub', style: AbmType.tiny),
            ),
          ],
        ),
        const SizedBox(height: AbmTokens.s12),
        for (int row = 0; row < items.length; row += 4) ...[
          if (row > 0) const SizedBox(height: AbmTokens.s12),
          Row(
            children: [
              for (int i = row; i < row + 4 && i < items.length; i++) ...[
                if (i > row) const SizedBox(width: AbmTokens.s12),
                Expanded(child: _svcTile(items[i].$1, items[i].$2, items[i].$3, items[i].$4, items[i].$5)),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _svcTile(String id, IconData icon, String label, Color color, int badge) {
    return AbmPressable(
      onTap: () => onTap(id),
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br12,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AbmTokens.s12, horizontal: AbmTokens.s4),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.br12),
                  child: Icon(icon, color: color, size: 21),
                ),
                if (badge > 0)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(AbmTokens.s4),
                      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AbmTokens.danger,
                        shape: BoxShape.circle,
                        border: Border.all(color: AbmTokens.canvas, width: 1.5),
                      ),
                      child: Text('$badge', style: AbmType.badge),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AbmTokens.s8),
            Text(label,
                textAlign: TextAlign.center,
                style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

// ── Today's live classes ──────────────────────────────────────────────────────
class _TodayLiveClasses extends ConsumerWidget {
  const _TodayLiveClasses({required this.onOpenSchedule});
  final VoidCallback onOpenSchedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(studentTimetableProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.clock, size: 18, color: AbmTokens.brand),
            const SizedBox(width: AbmTokens.s8),
            Expanded(child: Text("Today's classes", style: AbmType.section)),
            Text(DateFormat('EEE, hh:mm a').format(DateTime.now()),
                style: AbmType.tiny.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: AbmTokens.s12),
        async.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: AbmTokens.s24),
            child: Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
          ),
          error: (e, _) => _liveEmpty('Could not load your classes.'),
          data: (tt) {
            if (tt.days.isEmpty) return _liveEmpty('No classes in the next two weeks.');
            final today = tt.days.firstWhere((d) => d.isToday, orElse: () => tt.days.first);
            final periods = today.periods;
            if (periods.isEmpty) return _liveEmpty('No classes scheduled today.');
            final now = DateTime.now().hour * 60 + DateTime.now().minute;
            int activeIdx = -1, nextIdx = -1;
            for (int i = 0; i < periods.length; i++) {
              final s = _minsOf(periods[i].startTime);
              final e = _minsOf(periods[i].endTime);
              if (s != null && e != null && now >= s && now < e) activeIdx = i;
              if (nextIdx < 0 && s != null && s > now) nextIdx = i;
            }
            final heroIdx = activeIdx >= 0 ? activeIdx : (nextIdx >= 0 ? nextIdx : 0);
            final followIdx = activeIdx >= 0 ? nextIdx : (nextIdx >= 0 && nextIdx + 1 < periods.length ? nextIdx + 1 : -1);
            final isLive = activeIdx >= 0;
            return Column(
              children: [
                _activeClassCard(today, periods[heroIdx], isLive),
                if (followIdx >= 0 && followIdx < periods.length) ...[
                  const SizedBox(height: AbmTokens.s12),
                  _nextClassRow(periods[followIdx], now),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _activeClassCard(PortalDay day, PortalPeriod p, bool isLive) {
    final time = p.startTime.isEmpty ? 'Period ${p.period}' : '${p.startTime} - ${p.endTime}';
    final accent = isLive ? AbmTokens.success : AbmTokens.brand;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: isLive ? AbmTokens.gold : AbmTokens.hairline, width: isLive ? 1.6 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: AbmTokens.brFull),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.circle, size: 7, color: accent),
                  const SizedBox(width: AbmTokens.s4),
                  Text(isLive ? 'NOW · ACTIVE' : 'UP NEXT',
                      style: AbmType.tiny.copyWith(color: accent, fontWeight: FontWeight.w700)),
                ]),
              ),
              const Spacer(),
              Text(time, style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Text(p.subjectName, style: AbmType.section),
          const SizedBox(height: AbmTokens.s4),
          Row(children: [
            const Icon(LucideIcons.user, size: 13, color: AbmTokens.muted),
            const SizedBox(width: AbmTokens.s4),
            Flexible(child: Text(p.teacherName.isEmpty ? '—' : p.teacherName, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (day.shift.isNotEmpty) ...[
              const SizedBox(width: AbmTokens.s8),
              _chip(day.shift, AbmTokens.brand),
            ],
          ]),
          const SizedBox(height: AbmTokens.s12),
          Row(
            children: [
              Expanded(
                child: AbmButton(
                  label: 'Lesson notes',
                  icon: LucideIcons.fileText,
                  expand: true,
                  onPressed: onOpenSchedule,
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: AbmButton(
                  label: 'Full schedule',
                  icon: LucideIcons.calendarDays,
                  kind: AbmButtonKind.secondary,
                  expand: true,
                  onPressed: onOpenSchedule,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _nextClassRow(PortalPeriod p, int now) {
    final s = _minsOf(p.startTime);
    final inMin = s != null ? s - now : null;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
      child: Row(
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(p.startTime.isEmpty ? 'P${p.period}' : p.startTime, style: AbmType.name.copyWith(color: AbmTokens.brand)),
            if (p.endTime.isNotEmpty) Text(p.endTime, style: AbmType.tiny),
          ]),
          const SizedBox(width: AbmTokens.s12),
          Container(width: 3, height: 32, decoration: const BoxDecoration(color: AbmTokens.gold, borderRadius: AbmTokens.brFull)),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(p.subjectName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (p.teacherName.isNotEmpty) Text(p.teacherName, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          if (inMin != null && inMin > 0) ...[
            const SizedBox(width: AbmTokens.s8),
            _chip('In ${inMin}m', AbmTokens.success),
          ],
        ],
      ),
    );
  }

  Widget _liveEmpty(String msg) => Container(
        padding: const EdgeInsets.all(AbmTokens.s24),
        width: double.infinity,
        decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
        child: Center(child: Text(msg, textAlign: TextAlign.center, style: AbmType.secondary)),
      );
}

// ── Performance standing ──────────────────────────────────────────────────────
class _PerformanceStanding extends StatelessWidget {
  const _PerformanceStanding({required this.data, required this.onViewAll});
  final StudentPortalData data;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final reports = data.reports;
    if (reports.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
        child: Row(children: [
          const Icon(LucideIcons.trophy, size: 20, color: AbmTokens.gold),
          const SizedBox(width: AbmTokens.s12),
          Expanded(child: Text('Your academic standing appears here once results are published.', style: AbmType.secondary)),
        ]),
      );
    }
    final r = reports.first;
    final grades = r.grades;
    final gpa = grades.isEmpty ? 0.0 : grades.map((g) => g.mark.toDouble()).reduce((a, b) => a + b) / grades.length;
    final band = gpa >= 90 ? 'Distinction' : (gpa >= 80 ? 'Merit' : (gpa >= 70 ? 'Pass' : 'Developing'));
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PERFORMANCE STANDING', style: AbmType.tiny.copyWith(color: AbmTokens.gold, letterSpacing: 0.8, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Academic standing', style: AbmType.section),
                ]),
              ),
              const SizedBox(width: AbmTokens.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                decoration: const BoxDecoration(color: AbmTokens.goldSoft, borderRadius: AbmTokens.br8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.award, size: 13, color: AbmTokens.gold),
                  const SizedBox(width: AbmTokens.s4),
                  Text([r.term, r.academicYear].where((s) => s.isNotEmpty).join(' · '),
                      style: AbmType.tiny.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w600)),
                ]),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
                child: const Icon(LucideIcons.graduationCap, size: 17, color: AbmTokens.onBrand),
              ),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: Text('Cumulative Madrasa GPA', style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text('${gpa.toStringAsFixed(1)}%', style: AbmType.name),
              const SizedBox(width: AbmTokens.s8),
              _chip(band, AbmTokens.gold),
            ]),
          ),
          const SizedBox(height: AbmTokens.s12),
          for (int i = 0; i < grades.length; i++) ...[
            if (i > 0) const SizedBox(height: AbmTokens.s12),
            _subjectBar(grades[i], i.isEven ? AbmTokens.success : AbmTokens.gold),
          ],
          const SizedBox(height: AbmTokens.s12),
          AbmPressable(
            onTap: onViewAll,
            borderRadius: AbmTokens.br8,
            semanticLabel: 'View report cards',
            child: Container(
              padding: const EdgeInsets.all(AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.gold.withValues(alpha: 0.4)),
              ),
              child: Row(children: [
                const Icon(LucideIcons.target, size: 16, color: AbmTokens.gold),
                const SizedBox(width: AbmTokens.s8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('VIEW REPORT CARDS', style: AbmType.tiny.copyWith(color: AbmTokens.gold, letterSpacing: 0.6, fontWeight: FontWeight.w700)),
                    Text('Download term results as PDF', style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.gold),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _subjectBar(ReportGrade g, Color color) {
    final pct = (g.mark.toDouble().clamp(0, 100)) / 100.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(LucideIcons.circle, size: 8, color: color),
          const SizedBox(width: AbmTokens.s8),
          Expanded(child: Text(g.subject, style: AbmType.secondary.copyWith(color: AbmTokens.ink), maxLines: 1, overflow: TextOverflow.ellipsis)),
          Text('${g.mark}%', style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700)),
          if (g.grade.isNotEmpty) ...[
            const SizedBox(width: AbmTokens.s4),
            Text('(${g.grade})', style: AbmType.tiny.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w700)),
          ],
        ]),
        const SizedBox(height: AbmTokens.s4),
        ClipRRect(
          borderRadius: AbmTokens.brFull,
          child: LinearProgressIndicator(value: pct, minHeight: 6, backgroundColor: AbmTokens.hairline, valueColor: AlwaysStoppedAnimation(color)),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.pct, this.color, this.track, this.stroke);
  final double pct;
  final Color color, track;
  final double stroke;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = (size.width - stroke) / 2;
    final bg = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, bg);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * pct.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.pct != pct || o.color != color;
}

Widget scheduleRow(PortalPeriod p) {
  final time = p.startTime.isEmpty ? '—' : p.startTime;
  return Container(
    margin: const EdgeInsets.only(bottom: AbmTokens.s8),
    padding: const EdgeInsets.all(AbmTokens.s12),
    decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br12),
    child: Row(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(time, style: AbmType.name.copyWith(color: AbmTokens.brand)),
            if (p.endTime.isNotEmpty) Text(p.endTime, style: AbmType.tiny),
          ],
        ),
        const SizedBox(width: AbmTokens.s12),
        Container(width: 3, height: 34, decoration: const BoxDecoration(color: AbmTokens.gold, borderRadius: AbmTokens.brFull)),
        const SizedBox(width: AbmTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(p.subjectName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (p.teacherName.isNotEmpty) Text(p.teacherName, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        const SizedBox(width: AbmTokens.s8),
        _chip('P${p.period}', AbmTokens.brand),
      ],
    ),
  );
}

class _ScheduleTab extends ConsumerStatefulWidget {
  const _ScheduleTab({required this.profile});
  final PortalProfile profile;
  @override
  ConsumerState<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends ConsumerState<_ScheduleTab> {
  int _sel = -1;
  @override
  Widget build(BuildContext context) {
    final async = ref.watch(studentTimetableProvider);
    return Column(
      children: [
        _tabHeader('My timetable', widget.profile.grade),
        Expanded(
          child: RefreshIndicator(
            color: AbmTokens.brand,
            onRefresh: () async => ref.invalidate(studentTimetableProvider),
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              error: (e, _) => ListView(
                children: const [
                  AbmEmpty(icon: LucideIcons.wifiOff, title: 'Could not load your timetable', message: 'Pull down to try again.'),
                ],
              ),
              data: (tt) {
                if (tt.days.isEmpty) {
                  return ListView(
                    children: const [
                      AbmEmpty(icon: LucideIcons.calendarOff, title: 'No classes scheduled', message: 'No classes in the next two weeks.'),
                    ],
                  );
                }
                final todayIdx = tt.days.indexWhere((d) => d.isToday);
                final sel = (_sel >= 0 && _sel < tt.days.length) ? _sel : (todayIdx >= 0 ? todayIdx : 0);
                final day = tt.days[sel];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
                  children: [
                    SizedBox(
                      height: 64,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: tt.days.length,
                        separatorBuilder: (_, _) => const SizedBox(width: AbmTokens.s8),
                        itemBuilder: (_, i) => _dayChip(tt.days[i], i == sel, () => setState(() => _sel = i)),
                      ),
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            day.isToday ? 'Today' : (day.date != null ? DateFormat('EEEE, dd MMM').format(day.date!) : day.weekday),
                            style: AbmType.section,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (day.shift.isNotEmpty) ...[
                          const SizedBox(width: AbmTokens.s8),
                          _chip(day.shift, AbmTokens.brand),
                        ],
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    if (day.periods.isEmpty) _empty('No classes on this day.') else for (final p in day.periods) scheduleRow(p),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

Widget _dayChip(PortalDay d, bool selected, VoidCallback onTap) {
  final wd = d.weekday.length >= 3 ? d.weekday.substring(0, 3) : d.weekday;
  final dayNum = d.date != null ? DateFormat('d').format(d.date!) : '';
  return AbmPressable(
    onTap: onTap,
    haptic: true,
    semanticLabel: d.weekday,
    borderRadius: AbmTokens.br12,
    child: Container(
      width: 54,
      decoration: BoxDecoration(
        color: selected ? AbmTokens.brand : AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: d.isToday && !selected ? AbmTokens.brand : AbmTokens.hairline),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(wd, style: AbmType.tiny.copyWith(color: selected ? AbmTokens.onBrand : AbmTokens.muted)),
          const SizedBox(height: 2),
          Text(dayNum, style: AbmType.name.copyWith(color: selected ? AbmTokens.onBrand : AbmTokens.ink)),
        ],
      ),
    ),
  );
}

// ── FEES TAB ─────────────────────────────────────────────────────────────────
class _FeesTab extends StatelessWidget {
  const _FeesTab({required this.data});
  final StudentPortalData data;
  @override
  Widget build(BuildContext context) {
    final f = data.fees;
    final rows = data.feeRecords;
    final hasDue = f.balance > 0;
    return Column(
      children: [
        _tabHeader('My fees', data.profile.grade),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s16),
                decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Outstanding balance', style: AbmType.secondary),
                    const SizedBox(height: AbmTokens.s4),
                    Text('SAR ${f.balance.toStringAsFixed(0)}',
                        style: AbmType.stat.copyWith(color: hasDue ? AbmTokens.danger : AbmTokens.success)),
                    const SizedBox(height: AbmTokens.s16),
                    Row(
                      children: [
                        Expanded(child: _feeStat('Paid', 'SAR ${f.totalPaid.toStringAsFixed(0)}')),
                        Expanded(child: _feeStat('Arrears', 'SAR ${f.arrears.toStringAsFixed(0)}')),
                        if (f.advanceBalance > 0) Expanded(child: _feeStat('Advance', 'SAR ${f.advanceBalance.toStringAsFixed(0)}')),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AbmTokens.s24),
              Text('Fee history', style: AbmType.section),
              const SizedBox(height: AbmTokens.s12),
              if (rows.isEmpty)
                _empty('No fee records yet.')
              else
                for (final r in rows) _feeRow(r),
            ],
          ),
        ),
      ],
    );
  }

  Widget _feeStat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(label, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      );

  Widget _feeRow(FeeRow r) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s8),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.monthLabel, style: AbmType.name),
                Text('SAR ${r.totalPaid.toStringAsFixed(0)} / ${r.totalDue.toStringAsFixed(0)}', style: AbmType.secondary),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmStatusPill.status(r.status),
        ],
      ),
    );
  }
}

// ── Shared flat helpers ───────────────────────────────────────────────────────
Widget _tabHeader(String title, String subtitle) => Container(
      width: double.infinity,
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairBottom),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: AbmType.title),
              if (subtitle.isNotEmpty) Text(subtitle, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );

/// Small token pill: a tinted label chip used for shifts, periods, badges.
Widget _chip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.brFull),
      child: Text(text, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
    );

Widget _empty(String msg) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s16),
      child: Center(child: Text(msg, textAlign: TextAlign.center, style: AbmType.secondary)),
    );

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  return parts.length == 1 ? parts.first[0].toUpperCase() : (parts[0][0] + parts[1][0]).toUpperCase();
}

// ── QR Student ID card ───────────────────────────────────────────────────────
void showStudentIdCard(BuildContext context, PortalProfile p) {
  showAbmSheet(
    context,
    title: 'Student ID card',
    child: SingleChildScrollView(
      padding: AbmTokens.screenPad,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AbmTokens.s16),
            decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('STUDENT ID CARD', style: AbmType.tiny.copyWith(color: AbmTokens.gold, letterSpacing: 1.6, fontWeight: FontWeight.w700)),
                const SizedBox(height: AbmTokens.s8),
                Text(p.fullName, style: AbmType.section, textAlign: TextAlign.center),
                Text(
                  '${p.grade}${(p.shift ?? '').isNotEmpty ? '  ·  ${p.shift}' : ''}${p.admissionNumber.isNotEmpty ? '  ·  ${p.admissionNumber}' : ''}',
                  style: AbmType.secondary,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AbmTokens.s16),
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br8, border: Border.all(color: AbmTokens.hairline)),
                  child: QrImageView(
                    data: 'ABM|${p.admissionNumber.isNotEmpty ? p.admissionNumber : p.fullName}|${p.grade}',
                    size: 176,
                    padding: EdgeInsets.zero,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AbmTokens.brand),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AbmTokens.brand),
                  ),
                ),
                const SizedBox(height: AbmTokens.s16),
                if ((p.parentContact ?? '').isNotEmpty) _idRow('Contact', p.parentContact!),
                if ((p.address ?? '').isNotEmpty) _idRow('Address', p.address!),
                const SizedBox(height: AbmTokens.s8),
                Text('Show this code for quick identification & attendance',
                    textAlign: TextAlign.center, style: AbmType.tiny),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
          AbmButton(
            label: 'Close',
            kind: AbmButtonKind.secondary,
            expand: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );
}

Widget _idRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 76, child: Text(label, style: AbmType.tiny)),
          Expanded(child: Text(value, style: AbmType.secondary.copyWith(color: AbmTokens.ink), textAlign: TextAlign.right)),
        ],
      ),
    );

// ── Academic & personal info sheet ───────────────────────────────────────────
void showAcademicInfoSheet(BuildContext context, PortalProfile p) => showProfileSheet(context, p);

void showProfileSheet(
  BuildContext context,
  PortalProfile p, {
  VoidCallback? onEditProfile,
  VoidCallback? onChangePassword,
  VoidCallback? onLogout,
  VoidCallback? onReportBug,
}) {
  String? d(DateTime? x) => x != null ? DateFormat('dd MMM yyyy').format(x) : null;
  final rows = <(String, String?)>[
    ('Class', p.grade),
    ('Shift', p.shift),
    ('Admission No.', p.admissionNumber),
    ('Date of Birth', d(p.dateOfBirth)),
    ('Gender', p.gender),
    ('Blood Group', p.bloodGroup),
    ('Guardian', p.guardianName),
    ('Contact', p.parentContact),
    ('Guardian Iqama', p.parentIqamaId),
    ('Address', p.address),
    ('Admitted On', d(p.admissionDate)),
  ].where((e) => (e.$2 ?? '').isNotEmpty && e.$2 != 'Not provided').toList();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AbmTokens.canvas,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
    builder: (sheetCtx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: AbmTokens.s16),
              Row(
                children: [
                  AbmAvatar(name: p.fullName, photoUrl: p.photoUrl, radius: 26),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.fullName, style: AbmType.section, maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text('${p.grade}${p.admissionNumber.isNotEmpty ? '  ·  ${p.admissionNumber}' : ''}', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s16),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 110, child: Text(r.$1, style: AbmType.secondary)),
                      Expanded(child: Text(r.$2!, style: AbmType.body)),
                    ],
                  ),
                ),
              if (onEditProfile != null) ...[
                const SizedBox(height: AbmTokens.s16),
                AbmButton(
                  label: p.profileEditUntil != null
                      ? 'Edit profile & photo (open until ${DateFormat('dd MMM').format(p.profileEditUntil!)})'
                      : 'Edit profile & photo',
                  icon: LucideIcons.pencil,
                  expand: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    onEditProfile();
                  },
                ),
              ],
              if (onChangePassword != null) ...[
                const SizedBox(height: AbmTokens.s12),
                AbmButton(
                  label: 'Change password',
                  icon: LucideIcons.keyRound,
                  kind: AbmButtonKind.secondary,
                  expand: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    onChangePassword();
                  },
                ),
              ],
              if (onReportBug != null) ...[
                const SizedBox(height: AbmTokens.s12),
                AbmButton(
                  label: 'Report a bug',
                  icon: LucideIcons.bug,
                  kind: AbmButtonKind.secondary,
                  expand: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    onReportBug();
                  },
                ),
              ],
              if (onLogout != null) ...[
                const SizedBox(height: AbmTokens.s12),
                AbmButton(
                  label: 'Log out',
                  icon: LucideIcons.logOut,
                  kind: AbmButtonKind.secondary,
                  danger: true,
                  expand: true,
                  onPressed: () {
                    Navigator.of(context).pop();
                    onLogout();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

void showEditStudentProfileSheet(BuildContext context, PortalProfile profile) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AbmTokens.canvas,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
    builder: (_) => _EditStudentProfileSheet(profile: profile),
  );
}

Future<void> showChangeStudentPasswordDialog(BuildContext context, WidgetRef _) async {
  final updated = await showDialog<bool>(
    context: context,
    builder: (_) => const _ChangeStudentPasswordDialog(),
  );
  if (updated == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Password updated successfully.')),
    );
  }
}

class _ChangeStudentPasswordDialog extends ConsumerStatefulWidget {
  const _ChangeStudentPasswordDialog();

  @override
  ConsumerState<_ChangeStudentPasswordDialog> createState() => _ChangeStudentPasswordDialogState();
}

class _ChangeStudentPasswordDialogState extends ConsumerState<_ChangeStudentPasswordDialog> {
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _hideCur = true;
  bool _hideNew = true;
  bool _saving = false;
  String? _errorText;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cur = _curCtrl.text;
    final next = _newCtrl.text;
    final conf = _confirmCtrl.text;
    if (cur.isEmpty) {
      setState(() => _errorText = 'Enter your current password.');
      return;
    }
    if (next.length < 6) {
      setState(() => _errorText = 'New password must be at least 6 characters.');
      return;
    }
    if (next != conf) {
      setState(() => _errorText = 'New password and confirmation do not match.');
      return;
    }
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      await ref.read(studentPortalRepositoryProvider).changeMyPassword(
            currentPassword: cur,
            newPassword: next,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _errorText = friendlyErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Row(
        children: [
          const Icon(LucideIcons.keyRound, size: 20, color: AbmTokens.brand),
          const SizedBox(width: AbmTokens.s8),
          Text('Change password', style: AbmType.section),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _curCtrl,
              obscureText: _hideCur,
              style: AbmType.body,
              decoration: InputDecoration(
                labelText: 'Current password',
                suffixIcon: IconButton(
                  icon: Icon(_hideCur ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
                  onPressed: () => setState(() => _hideCur = !_hideCur),
                ),
              ),
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: _newCtrl,
              obscureText: _hideNew,
              style: AbmType.body,
              decoration: InputDecoration(
                labelText: 'New password (min 6 chars)',
                suffixIcon: IconButton(
                  icon: Icon(_hideNew ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
                  onPressed: () => setState(() => _hideNew = !_hideNew),
                ),
              ),
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: _confirmCtrl,
              obscureText: _hideNew,
              style: AbmType.body,
              decoration: const InputDecoration(labelText: 'Confirm new password'),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: AbmTokens.s8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(_errorText!, style: AbmType.tiny.copyWith(color: AbmTokens.danger)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        AbmButton(
          label: 'Cancel',
          kind: AbmButtonKind.text,
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        AbmButton(
          label: _saving ? 'Saving…' : 'Update password',
          onPressed: _saving ? null : _submit,
        ),
      ],
    );
  }
}

class _ProfileCorrectionBanner extends StatelessWidget {
  const _ProfileCorrectionBanner({this.until, required this.onTap});
  final DateTime? until;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final untilText = until != null ? ' until ${DateFormat('dd MMM yyyy').format(until!)}' : '';
    return AbmPressable(
      onTap: onTap,
      borderRadius: AbmTokens.br12,
      semanticLabel: 'Verify and update profile',
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s12),
        decoration: BoxDecoration(
          color: AbmTokens.successSoft,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.success.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
              child: const Icon(LucideIcons.userCheck, color: AbmTokens.onBrand, size: 18),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Verify & update profile$untilText', style: AbmType.name.copyWith(color: AbmTokens.success)),
                  const SizedBox(height: 2),
                  Text('Fix name spelling, date of birth, mobile number & upload your photo.', style: AbmType.tiny),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, color: AbmTokens.success, size: 18),
          ],
        ),
      ),
    );
  }
}

class _EditStudentProfileSheet extends ConsumerStatefulWidget {
  const _EditStudentProfileSheet({required this.profile});
  final PortalProfile profile;

  @override
  ConsumerState<_EditStudentProfileSheet> createState() => _EditStudentProfileSheetState();
}

class _EditStudentProfileSheetState extends ConsumerState<_EditStudentProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _guardianCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _fatherWaCtrl;
  late final TextEditingController _motherWaCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _bloodCtrl;
  late String _gender;
  DateTime? _dob;
  String? _photoUrl;
  Uint8List? _localBytes;
  bool _uploadingPhoto = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _nameCtrl = TextEditingController(text: p.fullName);
    _guardianCtrl = TextEditingController(text: p.guardianName ?? '');
    _contactCtrl = TextEditingController(text: p.parentContact ?? '');
    _fatherWaCtrl = TextEditingController(text: p.fatherWhatsapp ?? '');
    _motherWaCtrl = TextEditingController(text: p.motherWhatsapp ?? '');
    _addressCtrl = TextEditingController(text: p.address ?? '');
    _bloodCtrl = TextEditingController(text: p.bloodGroup ?? '');
    _gender = (p.gender == 'Female') ? 'Female' : 'Male';
    _dob = p.dateOfBirth;
    _photoUrl = p.photoUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _guardianCtrl.dispose();
    _contactCtrl.dispose();
    _fatherWaCtrl.dispose();
    _motherWaCtrl.dispose();
    _addressCtrl.dispose();
    _bloodCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 75);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _localBytes = bytes;
      _uploadingPhoto = true;
    });
    try {
      final url = await ref.read(studentPortalRepositoryProvider).uploadMyPhoto(bytes, picked.name);
      if (!mounted) return;
      setState(() {
        _photoUrl = url;
        _uploadingPhoto = false;
      });
      ref.invalidate(studentPortalProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Photo uploaded!')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _pickDob() async {
    final initial = _dob ?? DateTime(2016, 1, 1);
    final chosen = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1995),
      lastDate: DateTime.now(),
    );
    if (chosen != null && mounted) {
      setState(() => _dob = chosen);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'fullName': _nameCtrl.text.trim(),
        'gender': _gender,
        'guardianName': _guardianCtrl.text.trim(),
        'parentContact': _contactCtrl.text.trim(),
        'fatherWhatsapp': _fatherWaCtrl.text.trim(),
        'motherWhatsapp': _motherWaCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'bloodGroup': _bloodCtrl.text.trim(),
        if (_dob != null) 'dateOfBirth': _dob!.toIso8601String(),
        if (_photoUrl != null && _photoUrl!.isNotEmpty) 'photoUrl': _photoUrl,
      };
      await ref.read(studentPortalRepositoryProvider).updateMyProfile(payload);
      ref.invalidate(studentPortalProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Profile details updated!')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s24 + bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: AbmTokens.s12),
              Text('Update profile & photo', style: AbmType.section),
              const SizedBox(height: AbmTokens.s4),
              Text(
                'Temporary correction window${widget.profile.profileEditUntil != null ? ' (open until ${DateFormat('dd MMM yyyy').format(widget.profile.profileEditUntil!)})' : ''}. ID & Class remain managed by the office.',
                style: AbmType.secondary,
              ),
              const SizedBox(height: AbmTokens.s16),
              Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: AbmTokens.brandSoft,
                    backgroundImage: _localBytes != null
                        ? MemoryImage(_localBytes!) as ImageProvider
                        : ((_photoUrl != null && _photoUrl!.isNotEmpty) ? NetworkImage(_photoUrl!) : null),
                    child: (_localBytes == null && (_photoUrl == null || _photoUrl!.isEmpty))
                        ? Text(_initials(widget.profile.fullName), style: AbmType.section.copyWith(color: AbmTokens.brand))
                        : null,
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: AbmButton(
                      label: _uploadingPhoto ? 'Uploading photo…' : 'Upload / change photo',
                      icon: LucideIcons.camera,
                      kind: AbmButtonKind.secondary,
                      expand: true,
                      onPressed: _uploadingPhoto ? null : _pickAndUploadPhoto,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s16),
              TextFormField(
                controller: _nameCtrl,
                style: AbmType.body,
                decoration: const InputDecoration(labelText: 'Student full name *', border: OutlineInputBorder(), isDense: true),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
              ),
              const SizedBox(height: AbmTokens.s12),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _pickDob,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Date of birth',
                          border: OutlineInputBorder(),
                          isDense: true,
                          suffixIcon: Icon(LucideIcons.calendar, size: 16),
                        ),
                        child: Text(_dob != null ? DateFormat('dd MMM yyyy').format(_dob!) : 'Select DOB', style: AbmType.body),
                      ),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _gender,
                      style: AbmType.body,
                      decoration: const InputDecoration(labelText: 'Gender', border: OutlineInputBorder(), isDense: true),
                      items: const [
                        DropdownMenuItem(value: 'Male', child: Text('Male')),
                        DropdownMenuItem(value: 'Female', child: Text('Female')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _gender = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _guardianCtrl,
                      style: AbmType.body,
                      decoration: const InputDecoration(labelText: 'Guardian / Father name', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: TextFormField(
                      controller: _bloodCtrl,
                      style: AbmType.body,
                      decoration: const InputDecoration(labelText: 'Blood group', border: OutlineInputBorder(), isDense: true, hintText: 'O+'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              TextFormField(
                controller: _contactCtrl,
                keyboardType: TextInputType.phone,
                style: AbmType.body,
                decoration: const InputDecoration(labelText: 'Primary mobile number *', border: OutlineInputBorder(), isDense: true),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Mobile number is required' : null,
              ),
              const SizedBox(height: AbmTokens.s12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _fatherWaCtrl,
                      keyboardType: TextInputType.phone,
                      style: AbmType.body,
                      decoration: const InputDecoration(labelText: 'Father WhatsApp', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: TextFormField(
                      controller: _motherWaCtrl,
                      keyboardType: TextInputType.phone,
                      style: AbmType.body,
                      decoration: const InputDecoration(labelText: 'Mother WhatsApp', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              TextFormField(
                controller: _addressCtrl,
                maxLines: 2,
                style: AbmType.body,
                decoration: const InputDecoration(labelText: 'Address *', border: OutlineInputBorder(), isDense: true),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Address is required' : null,
              ),
              const SizedBox(height: AbmTokens.s16),
              AbmButton(
                label: _saving ? 'Saving…' : 'Save profile changes',
                expand: true,
                onPressed: (_saving || _uploadingPhoto) ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Pushed page scaffold ─────────────────────────────────────────────────────
class _PortalPage extends StatelessWidget {
  const _PortalPage({required this.title, required this.subtitle, required this.child});
  final String title, subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              AbmTopBar(title: title, subtitle: subtitle.isEmpty ? null : subtitle, showBack: true),
              const AbmHairline(),
              Expanded(child: child),
            ],
          ),
        ),
      );
}

Widget _emptyFull(IconData icon, String title, String subtitle) =>
    AbmEmpty(icon: icon, title: title, message: subtitle);

// ── Materials ────────────────────────────────────────────────────────────────
class _MaterialsPage extends ConsumerStatefulWidget {
  @override
  ConsumerState<_MaterialsPage> createState() => _MaterialsPageState();
}

class _MaterialsPageState extends ConsumerState<_MaterialsPage> {
  String _search = '';
  String _selectedSubject = 'All';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(studentMaterialsProvider);
    final portalAsync = ref.watch(studentPortalProvider);
    final studentGrade = portalAsync.asData?.value.profile.grade ?? '';

    return _PortalPage(
      title: 'Study materials',
      subtitle: studentGrade.isNotEmpty ? 'Class: $studentGrade & General' : 'Resources for your class',
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
        error: (e, _) => _emptyFull(LucideIcons.wifiOff, 'Could not load', 'Please try again.'),
        data: (list) {
          if (list.isEmpty) {
            return _emptyFull(LucideIcons.bookOpen, 'No materials yet', 'Study materials shared by your teachers for $studentGrade will appear here.');
          }

          final subjects = <String>{'All'};
          for (final m in list) {
            if (m.subject.trim().isNotEmpty) subjects.add(m.subject.trim());
          }

          final filtered = list.where((m) {
            final matchesSubject = _selectedSubject == 'All' || m.subject.trim().toLowerCase() == _selectedSubject.toLowerCase();
            final matchesSearch = _search.isEmpty ||
                m.title.toLowerCase().contains(_search.toLowerCase()) ||
                m.subject.toLowerCase().contains(_search.toLowerCase()) ||
                m.description.toLowerCase().contains(_search.toLowerCase());
            return matchesSubject && matchesSearch;
          }).toList();

          return RefreshIndicator(
            color: AbmTokens.brand,
            onRefresh: () async => ref.invalidate(studentMaterialsProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s24),
              children: [
                // Info banner explaining how class-wise documents are provided
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                  margin: const EdgeInsets.only(bottom: AbmTokens.s12),
                  decoration: BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.shieldCheck, size: 18, color: AbmTokens.brand),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: Text(
                          studentGrade.isNotEmpty
                              ? 'Curated for your class: $studentGrade & General Madrasa notes'
                              : 'Materials assigned directly to your class by teachers',
                          style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
                // Search bar
                Container(
                  decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v.trim()),
                    style: AbmType.body,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                      hintText: 'Search materials or subjects…',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: AbmTokens.s8),
                // Subject filter horizontal chips
                if (subjects.length > 2) ...[
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: subjects.length,
                      separatorBuilder: (_, _) => const SizedBox(width: AbmTokens.s8),
                      itemBuilder: (_, i) {
                        final subj = subjects.elementAt(i);
                        return AbmChip(
                          label: subj,
                          selected: _selectedSubject == subj,
                          onTap: () => setState(() => _selectedSubject = subj),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                ],
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AbmTokens.s32),
                    child: Center(child: Text('No study materials match your search', style: AbmType.secondary)),
                  )
                else
                  for (final m in filtered) _materialTile(context, m),
              ],
            ),
          );
        },
      ),
    );
  }
}

Widget _materialTile(BuildContext context, StudyMaterial m) {
  Color iconColor;
  IconData iconData;

  if (m.isPdf) {
    iconColor = AbmTokens.danger;
    iconData = LucideIcons.fileText;
  } else if (m.isVideo) {
    iconColor = AbmTokens.gold;
    iconData = LucideIcons.video;
  } else if (m.isAudio) {
    iconColor = AbmTokens.success;
    iconData = LucideIcons.headphones;
  } else if (m.isDrive) {
    iconColor = AbmTokens.brand;
    iconData = LucideIcons.hardDrive;
  } else {
    iconColor = AbmTokens.brand;
    iconData = LucideIcons.bookOpen;
  }

  final isClassSpecific = m.grade.isNotEmpty && m.grade.toLowerCase() != 'all';

  return Container(
    margin: const EdgeInsets.only(bottom: AbmTokens.s12),
    decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
    child: AbmPressable(
      onTap: () => _launchUrl(context, m.url),
      borderRadius: AbmTokens.br12,
      semanticLabel: m.title,
      child: Padding(
        padding: const EdgeInsets.all(AbmTokens.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: iconColor.withValues(alpha: 0.12), borderRadius: AbmTokens.br12),
              child: Icon(iconData, color: iconColor, size: 22),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.title, style: AbmType.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: AbmTokens.s4),
                  Wrap(
                    spacing: AbmTokens.s4,
                    runSpacing: AbmTokens.s4,
                    children: [
                      _chip(m.displayType, iconColor),
                      _chip(isClassSpecific ? m.grade : 'All Classes', isClassSpecific ? AbmTokens.brand : AbmTokens.muted),
                      if (m.subject.isNotEmpty) _chip(m.subject, AbmTokens.brand),
                    ],
                  ),
                  if (m.description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AbmTokens.s4),
                      child: Text(m.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: AbmType.secondary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AbmTokens.s8),
            AbmPressable(
              onTap: () => _launchUrl(context, m.url),
              haptic: true,
              semanticLabel: 'Open ${m.title}',
              borderRadius: AbmTokens.br8,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Open', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                  const SizedBox(width: AbmTokens.s4),
                  const Icon(LucideIcons.externalLink, size: 13, color: AbmTokens.brand),
                ]),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _launchUrl(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null && await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } else if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }
}

// ── Results ──────────────────────────────────────────────────────────────────
class _ResultsPage extends ConsumerStatefulWidget {
  const _ResultsPage({required this.reports, required this.profile});
  final List<ReportRow> reports;
  final PortalProfile profile;
  @override
  ConsumerState<_ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends ConsumerState<_ResultsPage> {
  bool _downloading = false;

  // Build the official pink exam marksheet (First Term + Final Exam) from the
  // student's own published exam results — the same card staff/admins generate.
  Future<void> _downloadOfficialMarksheet() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _downloading = true);
    try {
      final results = await ref.read(examRepositoryProvider).getMyResults();
      GradeScheme? scheme;
      try {
        scheme = await ref.read(examRepositoryProvider).getGradeScheme();
      } catch (_) {
        scheme = null; // fall back to the built-in scale
      }
      final ok = await exam_pdf.downloadStudentExamMarksheet(
        results: results,
        studentName: widget.profile.fullName,
        admissionNumber: widget.profile.admissionNumber,
        classroom: widget.profile.grade,
        shift: widget.profile.shift ?? '',
        scheme: scheme,
      );
      if (!ok && mounted) {
        messenger.showSnackBar(const SnackBar(
          content: Text('No published exam results to download yet.'),
        ));
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(const SnackBar(
          content: Text('Could not prepare the marksheet. Please try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reports = widget.reports;
    final profile = widget.profile;
    return _PortalPage(
      title: 'Results',
      subtitle: profile.grade,
      child: ListView(
        padding: const EdgeInsets.all(AbmTokens.s16),
        children: [
          _officialMarksheetCard(_downloading, _downloading ? null : _downloadOfficialMarksheet),
          const SizedBox(height: AbmTokens.s16),
          if (reports.isEmpty)
            _emptyFull(LucideIcons.award, 'No term reports yet', 'Your progress reports will appear here once published.')
          else ...[
            Text('Term progress reports', style: AbmType.name),
            const SizedBox(height: AbmTokens.s8),
            for (final r in reports) _resultCard(context, r, profile),
          ],
        ],
      ),
    );
  }
}

// The official exam marksheet download (First Term + Final Exam, stamped card).
Widget _officialMarksheetCard(bool downloading, VoidCallback? onPressed) {
  return Container(
    padding: const EdgeInsets.all(AbmTokens.s16),
    decoration: BoxDecoration(
      color: AbmTokens.canvas,
      borderRadius: AbmTokens.br12,
      border: Border.all(color: AbmTokens.gold.withValues(alpha: 0.4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
            child: const Icon(LucideIcons.fileText, size: 20, color: AbmTokens.onBrand),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Official exam marksheet', style: AbmType.name),
              const SizedBox(height: 2),
              Text('First Term + Final Exam · stamped card', style: AbmType.secondary),
            ]),
          ),
        ]),
        const SizedBox(height: AbmTokens.s12),
        AbmButton(
          label: downloading ? 'Preparing…' : 'Download marksheet',
          icon: downloading ? null : LucideIcons.download,
          expand: true,
          onPressed: onPressed,
        ),
      ],
    ),
  );
}

Widget _resultCard(BuildContext context, ReportRow r, PortalProfile profile) {
  return Container(
    margin: const EdgeInsets.only(bottom: AbmTokens.s12),
    padding: const EdgeInsets.all(AbmTokens.s16),
    decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: AbmTokens.br12, border: Border.all(color: AbmTokens.hairline)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text([r.term, r.academicYear].where((s) => s.isNotEmpty).join(' · '), style: AbmType.name)),
            _chip('Att ${r.attendanceRate.toStringAsFixed(0)}%', AbmTokens.brand),
            const SizedBox(width: AbmTokens.s4),
            AbmIconButton(
              icon: LucideIcons.download,
              tooltip: 'Download term progress report',
              color: AbmTokens.brand,
              onTap: () => shareReportCard(profile, r),
            ),
          ],
        ),
        if (r.grades.isNotEmpty) ...[
          const SizedBox(height: AbmTokens.s4),
          for (final g in r.grades)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
              child: Row(
                children: [
                  Expanded(child: Text(g.subject, style: AbmType.body)),
                  Text('${g.mark}', style: AbmType.name),
                  const SizedBox(width: AbmTokens.s8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 38),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 2, horizontal: AbmTokens.s4),
                    decoration: const BoxDecoration(color: AbmTokens.goldSoft, borderRadius: AbmTokens.br8),
                    child: Text(g.grade.isEmpty ? '—' : g.grade, style: AbmType.tiny.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
        ],
        if (r.remarks.isNotEmpty) ...[
          const SizedBox(height: AbmTokens.s8),
          Text('“${r.remarks}”', style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic)),
        ],
      ],
    ),
  );
}
