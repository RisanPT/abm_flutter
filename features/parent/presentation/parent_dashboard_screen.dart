import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/features/accounts/data/finance_repository.dart' show FeeLedger, LedgerMonth;
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/hifz/data/hifz_repository.dart' show HifzRecord;
import 'package:abm_madrasa/features/homework/data/homework_repository.dart' show Homework;
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/features/notifications/presentation/notifications_screen.dart';
import 'package:abm_madrasa/features/parent/data/parent_repository.dart';
import 'package:abm_madrasa/features/parent/presentation/fee_invoice_pdf.dart';
import 'package:abm_madrasa/features/students/data/student_portal_repository.dart'
    show PortalProfile;
import 'package:abm_madrasa/features/students/presentation/report_card_pdf.dart';
import 'package:abm_madrasa/features/students/presentation/student_portal_screen.dart' show showStudentIdCard;
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

// Brand Madrasa Colors
const _green = Color(0xFF1B3D2F);

class ParentDashboardScreen extends ConsumerStatefulWidget {
  const ParentDashboardScreen({super.key});

  @override
  ConsumerState<ParentDashboardScreen> createState() => _ParentDashboardScreenState();
}

class _ParentDashboardScreenState extends ConsumerState<ParentDashboardScreen> {
  int _selectedChildIndex = 0;

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(parentOverviewProvider);
    final unread = ref.watch(unreadCountProvider);

    return SelectionArea(
      child: Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: overviewAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AbmTokens.brand),
        ),
        error: (e, _) => SafeArea(
          child: AbmError(
            message: friendlyErrorMessage(e),
            onRetry: () => ref.invalidate(parentOverviewProvider),
          ),
        ),
        data: (overview) {
          if (overview.children.isEmpty) {
            return _buildEmptyState(context, unread);
          }

          final safeIndex = _selectedChildIndex.clamp(0, overview.children.length - 1);
          final selectedChild = overview.children[safeIndex];

          return RefreshIndicator(
            color: _green,
            onRefresh: () async {
              ref.invalidate(parentOverviewProvider);
              ref.invalidate(parentChildDetailsProvider(selectedChild.studentId));
              ref.invalidate(parentChildLedgerProvider(selectedChild.studentId));
              await ref.read(parentOverviewProvider.future);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _HeaderBanner(
                    overview: overview,
                    selectedIndex: safeIndex,
                    unread: unread,
                    onSelectChild: (i) => setState(() => _selectedChildIndex = i),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: _ChildMainContent(child: selectedChild),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
    );
  }

  Widget _buildEmptyState(BuildContext context, int unread) {
    return SafeArea(
      child: Column(
        children: [
          _ParentHeaderBar(
            unread: unread,
            onLogout: () => ref.read(authControllerProvider.notifier).logout(),
          ),
          const Expanded(
            child: AbmEmpty(
              icon: LucideIcons.users,
              title: 'No children linked',
              message:
                  'No active students are linked to this parent login yet. Please contact the madrasa office.',
            ),
          ),
        ],
      ),
    );
  }
}

/// Flat top bar for the parent portal: wordmark + bell + logout.
class _ParentHeaderBar extends StatelessWidget {
  const _ParentHeaderBar({required this.unread, required this.onLogout});
  final int unread;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s8, AbmTokens.s8, AbmTokens.s8),
      decoration: const BoxDecoration(border: AbmTokens.hairBottom),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Parent Portal', style: AbmType.section),
                Text(
                  'Anas Bin Malik Madrasa',
                  style: AbmType.secondary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          _BellButton(unread: unread),
          AbmIconButton(
            icon: LucideIcons.logOut,
            tooltip: 'Logout',
            onTap: onLogout,
          ),
        ],
      ),
    );
  }
}

// ── Header Banner with Islamic geometry & Child Switcher ──────────────────────
class _HeaderBanner extends StatelessWidget {
  const _HeaderBanner({
    required this.overview,
    required this.selectedIndex,
    required this.unread,
    required this.onSelectChild,
  });

  final ParentOverview overview;
  final int selectedIndex;
  final int unread;
  final ValueChanged<int> onSelectChild;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(border: AbmTokens.hairBottom),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top bar: wordmark + bell + logout
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s8, AbmTokens.s8, AbmTokens.s8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Parent Portal', style: AbmType.section),
                        Text(
                          'Anas Bin Malik Madrasa',
                          style: AbmType.secondary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _BellButton(unread: unread),
                  Consumer(
                    builder: (context, ref, _) => AbmIconButton(
                      icon: LucideIcons.logOut,
                      tooltip: 'Logout',
                      onTap: () =>
                          ref.read(authControllerProvider.notifier).logout(),
                    ),
                  ),
                ],
              ),
            ),

            // Child switcher (only when more than one child)
            if (overview.children.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
                child: SizedBox(
                  height: 56,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: overview.children.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AbmTokens.s8),
                    itemBuilder: (context, i) => _ChildTabPill(
                      child: overview.children[i],
                      isSelected: selectedIndex == i,
                      onTap: () => onSelectChild(i),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: AbmTokens.s4),
          ],
        ),
      ),
    );
  }
}

class _ChildTabPill extends StatelessWidget {
  const _ChildTabPill({
    required this.child,
    required this.isSelected,
    required this.onTap,
  });

  final ParentChild child;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: child.fullName,
      borderRadius: AbmTokens.br12,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: isSelected ? AbmTokens.brandSoft : AbmTokens.fill,
          borderRadius: AbmTokens.br12,
          border: Border.all(
            color: isSelected ? AbmTokens.brand : AbmTokens.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AbmAvatar(name: child.fullName, radius: 16),
            const SizedBox(width: AbmTokens.s8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.fullName,
                    style: AbmType.name.copyWith(
                      color: isSelected ? AbmTokens.brand : AbmTokens.ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    child.grade,
                    style: AbmType.tiny,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (child.balance > 0) ...[
              const SizedBox(width: AbmTokens.s8),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                    color: AbmTokens.danger, shape: BoxShape.circle),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Main Content for Selected Child ───────────────────────────────────────────
class _ChildMainContent extends ConsumerWidget {
  const _ChildMainContent({required this.child});
  final ParentChild child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailsAsync = ref.watch(parentChildDetailsProvider(child.studentId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Hero Child Profile Card
        _HeroChildCard(child: child, detailsAsync: detailsAsync),
        const Gap(16),

        // 2. Fee Alert Banner if Due
        if (child.balance > 0) ...[
          _FeeDueAlertBanner(child: child),
          const Gap(16),
        ],

        // 3. Four Key Metric Cards
        _MetricsRow(child: child),
        const Gap(20),

        // 4. Section Title: Quick Services
        const AbmSectionHeader(title: 'Student services'),
        const Gap(10),

        // 5. 8 Touch Tiles (2x4 Grid)
        _QuickServicesGrid(child: child, detailsAsync: detailsAsync),
        const Gap(24),

        // 6. Recent Hifz Activity or Timetable Preview
        detailsAsync.maybeWhen(
          data: (details) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (details.hifzRecords.isNotEmpty) ...[
                _RecentHifzSnippet(record: details.hifzRecords.first, onOpenAll: () => _openHifzSheet(context, details)),
                const Gap(16),
              ],
              if (details.homework.isNotEmpty) ...[
                _ActiveHomeworkSnippet(
                  homeworkList: details.homework,
                  onOpenAll: () => _openHomeworkSheet(context, details),
                ),
              ],
            ],
          ),
          orElse: () => const SizedBox.shrink(),
        ),
      ],
    );
  }

  void _openHifzSheet(BuildContext context, ParentChildDetails details) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChildHifzSheet(details: details),
    );
  }

  void _openHomeworkSheet(BuildContext context, ParentChildDetails details) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChildHomeworkSheet(details: details),
    );
  }
}

// ── Hero Child Card ────────────────────────────────────────────────────────────
class _HeroChildCard extends ConsumerWidget {
  const _HeroChildCard({required this.child, required this.detailsAsync});
  final ParentChild child;
  final AsyncValue<ParentChildDetails> detailsAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AbmAvatar(name: child.fullName, radius: 26),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.fullName,
                      style: AbmType.section,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AbmTokens.s4),
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AbmTokens.s8, vertical: 2),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brandSoft,
                            borderRadius: AbmTokens.br8,
                          ),
                          child: Text(
                            child.grade,
                            style: AbmType.tiny.copyWith(
                                color: AbmTokens.brand,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text('#${child.admissionNumber}',
                            style: AbmType.secondary),
                        if (child.shift.isNotEmpty)
                          Text('• ${child.shift}', style: AbmType.secondary),
                      ],
                    ),
                  ],
                ),
              ),
              AbmIconButton(
                icon: LucideIcons.qrCode,
                tooltip: 'Student ID card',
                onTap: () {
                  detailsAsync.maybeWhen(
                    data: (d) => showStudentIdCard(context, d.profile),
                    orElse: () {
                      final p = PortalProfile(
                        fullName: child.fullName,
                        admissionNumber: child.admissionNumber,
                        grade: child.grade,
                        shift: child.shift,
                        parentContact: child.parentContact,
                      );
                      showStudentIdCard(context, p);
                    },
                  );
                },
              ),
            ],
          ),
          if (child.bloodGroup.isNotEmpty || child.guardianName.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s12),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (child.bloodGroup.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.droplet,
                          size: 15, color: AbmTokens.danger),
                      const SizedBox(width: AbmTokens.s4),
                      Text('Blood ${child.bloodGroup}', style: AbmType.secondary),
                    ],
                  ),
                if (child.lastHifzSabaq != null)
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.bookOpen,
                            size: 15, color: AbmTokens.gold),
                        const SizedBox(width: AbmTokens.s4),
                        Flexible(
                          child: Text(
                            'Sabaq: ${child.lastHifzSabaq}',
                            style: AbmType.tiny.copyWith(color: AbmTokens.brand),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Fee Due Alert Banner ───────────────────────────────────────────────────────
class _FeeDueAlertBanner extends ConsumerWidget {
  const _FeeDueAlertBanner({required this.child});
  final ParentChild child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AbmPressable(
      onTap: () => _openLedger(context, ref, child),
      haptic: true,
      semanticLabel: 'Fee balance due, open ledger',
      borderRadius: AbmTokens.br12,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
        decoration: BoxDecoration(
          color: AbmTokens.dangerSoft,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.alertCircle,
                color: AbmTokens.danger, size: 20),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fee balance due',
                      style: AbmType.name.copyWith(color: AbmTokens.danger)),
                  Text(
                    child.arrears > 0
                        ? 'Includes overdue balance from prior months'
                        : 'Current month fee is pending',
                    style: AbmType.tiny,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AbmTokens.s12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(sar(child.balance),
                    style: AbmType.name.copyWith(color: AbmTokens.danger)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Pay / ledger',
                        style: AbmType.tiny.copyWith(
                            color: AbmTokens.danger,
                            fontWeight: FontWeight.w700)),
                    const Icon(LucideIcons.chevronRight,
                        size: 14, color: AbmTokens.danger),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openLedger(BuildContext context, WidgetRef ref, ParentChild child) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LedgerSheet(child: child),
    );
  }
}

// ── 4 Quick Metric Cards ───────────────────────────────────────────────────────
class _MetricsRow extends StatelessWidget {
  const _MetricsRow({required this.child});
  final ParentChild child;

  @override
  Widget build(BuildContext context) {
    final attPct = child.attendancePercentage > 0
        ? '${child.attendancePercentage}%'
        : (child.present + child.absent > 0
            ? '${((child.present / (child.present + child.absent)) * 100).round()}%'
            : '${child.present}d');

    return Row(
      children: [
        _MetricCard(
          label: 'Attendance',
          value: attPct,
          subtitle: '${child.present} present • ${child.absent} absent',
          icon: LucideIcons.calendarCheck2,
          color: AbmTokens.success,
        ),
        const SizedBox(width: AbmTokens.s12),
        _MetricCard(
          label: 'Fees',
          value: child.balance > 0 ? sar(child.balance) : 'Cleared',
          subtitle: child.balance > 0 ? 'Balance due' : 'All paid',
          icon: LucideIcons.wallet,
          color: child.balance > 0 ? AbmTokens.danger : AbmTokens.success,
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: AbmType.tiny),
                Icon(icon, size: 16, color: color),
              ],
            ),
            const SizedBox(height: AbmTokens.s8),
            Text(
              value,
              style: AbmType.section.copyWith(color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AbmType.tiny,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ── 8 Touch Tiles (Services Hub Grid) ─────────────────────────────────────────
class _QuickServicesGrid extends ConsumerWidget {
  const _QuickServicesGrid({required this.child, required this.detailsAsync});
  final ParentChild child;
  final AsyncValue<ParentChildDetails> detailsAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final services = [
      _ServiceItem(
        title: 'Hifz & Quran',
        subtitle: 'Sabaq & Tilawah',
        icon: LucideIcons.bookOpen,
        color: AbmTokens.brand,
        onTap: () => _openHifz(context),
      ),
      _ServiceItem(
        title: 'Exam Results',
        subtitle: 'Report cards PDF',
        icon: LucideIcons.award,
        color: AbmTokens.gold,
        onTap: () => _openReports(context),
      ),
      _ServiceItem(
        title: 'Homework & Diary',
        subtitle: 'Class tasks',
        icon: LucideIcons.fileText,
        color: AbmTokens.brand,
        badge: child.activeHomeworkCount > 0 ? '${child.activeHomeworkCount}' : null,
        onTap: () => _openHomework(context),
      ),
      _ServiceItem(
        title: 'Attendance & Leave',
        subtitle: 'Apply for leave',
        icon: LucideIcons.calendarDays,
        color: AbmTokens.success,
        badge: child.pendingLeaveCount > 0 ? '1 pending' : null,
        onTap: () => _openAttendance(context),
      ),
      _ServiceItem(
        title: 'Class Timetable',
        subtitle: 'Daily periods',
        icon: LucideIcons.clock,
        color: AbmTokens.brand,
        onTap: () => _openTimetable(context),
      ),
      _ServiceItem(
        title: 'Fee Ledger',
        subtitle: 'Dues & receipts',
        icon: LucideIcons.receipt,
        color: AbmTokens.danger,
        onTap: () => _openLedger(context, ref),
      ),
      _ServiceItem(
        title: 'Student ID Card',
        subtitle: 'Digital QR pass',
        icon: LucideIcons.contact,
        color: AbmTokens.brand,
        onTap: () => _openIdCard(context),
      ),
      _ServiceItem(
        title: 'Announcements',
        subtitle: 'Madrasa circulars',
        icon: LucideIcons.bellRing,
        color: AbmTokens.gold,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NotificationsScreen()),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth < 360
            ? 1
            : (constraints.maxWidth >= 600 ? 3 : 2);
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: AbmTokens.s12,
            mainAxisSpacing: AbmTokens.s12,
            mainAxisExtent: 76,
          ),
          itemCount: services.length,
          itemBuilder: (context, i) {
            final s = services[i];
            return _ServiceTile(service: s);
          },
        );
      },
    );
  }

  void _openHifz(BuildContext context) {
    detailsAsync.whenData((d) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ChildHifzSheet(details: d),
      );
    });
  }

  void _openReports(BuildContext context) {
    detailsAsync.whenData((d) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ChildReportsSheet(details: d),
      );
    });
  }

  void _openHomework(BuildContext context) {
    detailsAsync.whenData((d) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ChildHomeworkSheet(details: d),
      );
    });
  }

  void _openAttendance(BuildContext context) {
    detailsAsync.whenData((d) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ChildAttendanceLeaveSheet(child: child, details: d),
      );
    });
  }

  void _openTimetable(BuildContext context) {
    detailsAsync.whenData((d) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ChildTimetableSheet(details: d),
      );
    });
  }

  void _openLedger(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LedgerSheet(child: child),
    );
  }

  void _openIdCard(BuildContext context) {
    detailsAsync.maybeWhen(
      data: (d) => showStudentIdCard(context, d.profile),
      orElse: () {
        final p = PortalProfile(
          fullName: child.fullName,
          admissionNumber: child.admissionNumber,
          grade: child.grade,
          shift: child.shift,
          parentContact: child.parentContact,
        );
        showStudentIdCard(context, p);
      },
    );
  }
}

class _ServiceItem {
  const _ServiceItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? badge;
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service});
  final _ServiceItem service;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: service.onTap,
      haptic: true,
      semanticLabel: service.title,
      borderRadius: AbmTokens.br12,
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s12),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: service.color.withValues(alpha: 0.10),
                borderRadius: AbmTokens.br8,
              ),
              child: Icon(service.icon, size: 20, color: service.color),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    service.title,
                    style: AbmType.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    service.subtitle,
                    style: AbmType.tiny,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (service.badge != null) ...[
              const SizedBox(width: AbmTokens.s4),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AbmTokens.s8, vertical: 2),
                decoration: const BoxDecoration(
                  color: AbmTokens.gold,
                  borderRadius: AbmTokens.brFull,
                ),
                child: Text(service.badge!, style: AbmType.badge),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Activity Snippets (Hifz & Homework) ────────────────────────────────────────
class _RecentHifzSnippet extends StatelessWidget {
  const _RecentHifzSnippet({required this.record, required this.onOpenAll});
  final HifzRecord record;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final dateStr = record.date != null
        ? DateFormat('dd MMM yyyy').format(record.date!)
        : 'Today';

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AbmSectionHeader(
            title: 'Latest Quran memorization',
            actionLabel: 'View history',
            onAction: onOpenAll,
          ),
          const SizedBox(height: AbmTokens.s12),
          Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: const BoxDecoration(
              color: AbmTokens.brandSoft,
              borderRadius: AbmTokens.br8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sabaq: ${record.sabaqLabel}',
                          style:
                              AbmType.name.copyWith(color: AbmTokens.brand)),
                      const SizedBox(height: 2),
                      Text(
                        'Date: $dateStr${record.quality.isNotEmpty ? ' • Quality: ${record.quality}' : ''}',
                        style: AbmType.tiny,
                      ),
                    ],
                  ),
                ),
                if (record.quality.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                    decoration: BoxDecoration(
                      color: AbmTokens.canvas,
                      borderRadius: AbmTokens.br8,
                      border: Border.all(color: AbmTokens.hairline),
                    ),
                    child: Text(record.quality,
                        style: AbmType.tiny.copyWith(
                            color: AbmTokens.brand,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          if (record.notes.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s8),
            Text('Ustadh note: "${record.notes}"',
                style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }
}

class _ActiveHomeworkSnippet extends StatelessWidget {
  const _ActiveHomeworkSnippet({required this.homeworkList, required this.onOpenAll});
  final List<Homework> homeworkList;
  final VoidCallback onOpenAll;

  @override
  Widget build(BuildContext context) {
    final topHw = homeworkList.first;

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AbmSectionHeader(
            title: 'Daily class homework',
            actionLabel: 'View all (${homeworkList.length})',
            onAction: onOpenAll,
          ),
          const SizedBox(height: AbmTokens.s12),
          Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: const BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(topHw.title, style: AbmType.name),
                      const SizedBox(height: 2),
                      Text(
                        '${topHw.subject}${topHw.dueDate != null ? ' • Due ${DateFormat('dd MMM').format(topHw.dueDate!)}' : ''}',
                        style: AbmType.tiny,
                      ),
                    ],
                  ),
                ),
                if (topHw.completed)
                  const Icon(LucideIcons.checkCircle2,
                      color: AbmTokens.success, size: 20)
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AbmTokens.s8, vertical: 2),
                    decoration: const BoxDecoration(
                      color: AbmTokens.warningSoft,
                      borderRadius: AbmTokens.brFull,
                    ),
                    child: Text('Pending',
                        style: AbmType.tiny.copyWith(
                            color: AbmTokens.warning,
                            fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Bottom Sheet: Hifz & Quran Memorization ──────────────────────────────────
class _ChildHifzSheet extends StatelessWidget {
  const _ChildHifzSheet({required this.details});
  final ParentChildDetails details;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                    child: const Icon(LucideIcons.bookOpen, size: 20, color: AbmTokens.brand),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hifz & Quran Progress', style: AbmType.section),
                        Text('${details.profile.fullName} • ${details.hifzRecords.length} records logged', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
            Expanded(
              child: details.hifzRecords.isEmpty
                  ? const AbmEmpty(
                      icon: LucideIcons.bookOpen,
                      title: 'No Hifz records logged',
                      message: 'Memorization records will appear here once the teacher logs them.',
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
                      itemCount: details.hifzRecords.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
                      itemBuilder: (context, i) {
                        final h = details.hifzRecords[i];
                        final dStr = h.date != null ? DateFormat('EEEE, dd MMM yyyy').format(h.date!) : '-';
                        return Container(
                          padding: const EdgeInsets.all(AbmTokens.s16),
                          decoration: BoxDecoration(
                            color: AbmTokens.canvas,
                            borderRadius: AbmTokens.br12,
                            border: Border.all(color: AbmTokens.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(dStr, style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
                                  if (h.quality.isNotEmpty)
                                    AbmStatusPill(label: h.quality, color: _qualityColor(h.quality)),
                                ],
                              ),
                              const SizedBox(height: AbmTokens.s8),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                                    decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
                                    child: Text('Sabaq', style: AbmType.badge),
                                  ),
                                  const SizedBox(width: AbmTokens.s8),
                                  Expanded(
                                    child: Text(
                                      h.sabaqLabel,
                                      style: AbmType.name,
                                    ),
                                  ),
                                ],
                              ),
                              if (h.sabqi.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s8),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                                      decoration: const BoxDecoration(color: AbmTokens.gold, borderRadius: AbmTokens.br8),
                                      child: Text('Sabqi', style: AbmType.badge),
                                    ),
                                    const SizedBox(width: AbmTokens.s8),
                                    Text(h.sabqi, style: AbmType.secondary.copyWith(color: AbmTokens.ink)),
                                  ],
                                ),
                              ],
                              if (h.manzil.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s8),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                                      decoration: const BoxDecoration(color: AbmTokens.muted, borderRadius: AbmTokens.br8),
                                      child: Text('Manzil', style: AbmType.badge),
                                    ),
                                    const SizedBox(width: AbmTokens.s8),
                                    Text(h.manzil, style: AbmType.secondary.copyWith(color: AbmTokens.ink)),
                                  ],
                                ),
                              ],
                              if (h.notes.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(AbmTokens.s8),
                                  decoration: const BoxDecoration(
                                    color: AbmTokens.fill,
                                    borderRadius: AbmTokens.br8,
                                  ),
                                  child: Text('Remarks: ${h.notes}', style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic)),
                                ),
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
    );
  }

  Color _qualityColor(String q) {
    return switch (q.toLowerCase()) {
      'excellent' => AbmTokens.success,
      'good' => AbmTokens.brand,
      'average' => AbmTokens.warning,
      _ => AbmTokens.danger,
    };
  }
}

// ── Bottom Sheet: Exam Results & Progress Reports with PDF Download ───────────
class _ChildReportsSheet extends StatelessWidget {
  const _ChildReportsSheet({required this.details});
  final ParentChildDetails details;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(color: AbmTokens.goldSoft, borderRadius: AbmTokens.br8),
                    child: const Icon(LucideIcons.award, size: 20, color: AbmTokens.gold),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Exam Results & Progress Reports', style: AbmType.section),
                        Text('${details.profile.fullName} • ${details.reports.length} report cards available', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
            Expanded(
              child: details.reports.isEmpty
                  ? const AbmEmpty(
                      icon: LucideIcons.award,
                      title: 'No reports published',
                      message: 'Exam report cards will appear here once published by the madrasa administration.',
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
                      itemCount: details.reports.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s16),
                      itemBuilder: (context, i) {
                        final r = details.reports[i];
                        final totalMarks = r.grades.fold<num>(0, (s, g) => s + g.mark);
                        final avg = r.grades.isNotEmpty ? (totalMarks / r.grades.length).round() : 0;

                        return Container(
                          padding: const EdgeInsets.all(AbmTokens.s16),
                          decoration: BoxDecoration(
                            color: AbmTokens.canvas,
                            borderRadius: AbmTokens.br12,
                            border: Border.all(color: AbmTokens.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(r.term.isEmpty ? 'Term Exam' : r.term, style: AbmType.name),
                                      Text('Academic Year: ${r.academicYear.isEmpty ? '-' : r.academicYear}', style: AbmType.secondary),
                                    ],
                                  ),
                                  AbmStatusPill(label: '$avg% Avg', color: AbmTokens.brand),
                                ],
                              ),
                              const SizedBox(height: AbmTokens.s12),
                              // Marks Table
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: AbmTokens.br8,
                                  border: Border.all(color: AbmTokens.hairline),
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                                      color: AbmTokens.fill,
                                      child: Row(
                                        children: [
                                          Expanded(flex: 3, child: Text('Subject', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600))),
                                          Expanded(child: Text('Marks', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600), textAlign: TextAlign.center)),
                                          Expanded(child: Text('Grade', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600), textAlign: TextAlign.right)),
                                        ],
                                      ),
                                    ),
                                    ...r.grades.map((g) => Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                                      child: Row(
                                        children: [
                                          Expanded(flex: 3, child: Text(g.subject, style: AbmType.body)),
                                          Expanded(child: Text('${g.mark}', style: AbmType.name, textAlign: TextAlign.center)),
                                          Expanded(child: Text(g.grade, style: AbmType.name.copyWith(color: AbmTokens.brand), textAlign: TextAlign.right)),
                                        ],
                                      ),
                                    )),
                                  ],
                                ),
                              ),
                              if (r.remarks.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s12),
                                Text('Teacher Remarks: "${r.remarks}"', style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic)),
                              ],
                              const SizedBox(height: AbmTokens.s16),
                              // Download Official PDF Report Card
                              AbmButton(
                                label: 'Download Official PDF Report Card',
                                onPressed: () => shareReportCard(details.profile, r),
                                kind: AbmButtonKind.secondary,
                                icon: LucideIcons.downloadCloud,
                                expand: true,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Bottom Sheet: Homework & Diary ───────────────────────────────────────────
class _ChildHomeworkSheet extends StatelessWidget {
  const _ChildHomeworkSheet({required this.details});
  final ParentChildDetails details;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                    child: const Icon(LucideIcons.fileText, size: 20, color: AbmTokens.brand),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Homework & Madrasa Diary', style: AbmType.section),
                        Text('${details.profile.fullName} • ${details.profile.grade}', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
            Expanded(
              child: details.homework.isEmpty
                  ? const AbmEmpty(
                      icon: LucideIcons.fileText,
                      title: 'No homework assigned',
                      message: 'No active assignments for this classroom.',
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
                      itemCount: details.homework.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
                      itemBuilder: (context, i) {
                        final hw = details.homework[i];
                        final due = hw.dueDate != null ? DateFormat('EEEE, dd MMM yyyy').format(hw.dueDate!) : 'No due date';

                        return Container(
                          padding: const EdgeInsets.all(AbmTokens.s16),
                          decoration: BoxDecoration(
                            color: AbmTokens.canvas,
                            borderRadius: AbmTokens.br12,
                            border: Border.all(color: AbmTokens.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  AbmStatusPill(label: hw.subject.isEmpty ? 'General' : hw.subject, color: AbmTokens.brand),
                                  if (hw.completed)
                                    const AbmStatusPill(label: 'Completed', color: AbmTokens.success, icon: LucideIcons.checkCircle2),
                                ],
                              ),
                              const SizedBox(height: AbmTokens.s8),
                              Text(hw.title, style: AbmType.name),
                              if (hw.description.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s4),
                                Text(hw.description, style: AbmType.body.copyWith(color: AbmTokens.muted)),
                              ],
                              const SizedBox(height: AbmTokens.s12),
                              Row(
                                children: [
                                  const Icon(LucideIcons.calendar, size: 13, color: AbmTokens.muted),
                                  const SizedBox(width: AbmTokens.s4),
                                  Text('Due: $due', style: AbmType.secondary),
                                  if (hw.assignedByName.isNotEmpty) ...[
                                    const SizedBox(width: AbmTokens.s12),
                                    Text('• By: ${hw.assignedByName}', style: AbmType.secondary),
                                  ],
                                ],
                              ),
                              if (hw.attachmentUrl.isNotEmpty) ...[
                                const SizedBox(height: AbmTokens.s12),
                                InkWell(
                                  onTap: () => launchUrl(Uri.parse(hw.attachmentUrl), mode: LaunchMode.externalApplication),
                                  child: Row(
                                    children: [
                                      const Icon(LucideIcons.paperclip, size: 14, color: AbmTokens.brand),
                                      const SizedBox(width: AbmTokens.s4),
                                      Text('View Attached File', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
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
    );
  }
}

// ── Bottom Sheet: Attendance Calendar & Leave Application ────────────────────
class _ChildAttendanceLeaveSheet extends StatefulWidget {
  const _ChildAttendanceLeaveSheet({required this.child, required this.details});
  final ParentChild child;
  final ParentChildDetails details;

  @override
  State<_ChildAttendanceLeaveSheet> createState() => _ChildAttendanceLeaveSheetState();
}

class _ChildAttendanceLeaveSheetState extends State<_ChildAttendanceLeaveSheet> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                    child: const Icon(LucideIcons.calendarCheck2, size: 20, color: AbmTokens.brand),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Attendance & Leaves', style: AbmType.section),
                        Text(widget.details.profile.fullName, style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabCtrl,
              labelColor: AbmTokens.brand,
              unselectedLabelColor: AbmTokens.muted,
              indicatorColor: AbmTokens.brand,
              tabs: const [
                Tab(text: 'Attendance History'),
                Tab(text: 'Leave Requests'),
              ],
            ),
            const AbmHairline(),
            Expanded(
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // Tab 1: Attendance History
                  _buildAttendanceTab(context, scroll),
                  // Tab 2: Leave Requests + Apply Button
                  _buildLeaveTab(context, scroll),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAttendanceTab(BuildContext context, ScrollController scroll) {
    final sum = widget.details.attendanceSummary;

    return ListView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
      children: [
        // Attendance Summary Box
        Container(
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.hairline),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statItem(context, 'Rate', '${sum.percentage}%', AbmTokens.success),
              _statItem(context, 'Present', '${sum.present}', AbmTokens.success),
              _statItem(context, 'Absent', '${sum.absent}', AbmTokens.danger),
              _statItem(context, 'Total Days', '${sum.total}', AbmTokens.muted),
            ],
          ),
        ),
        const SizedBox(height: AbmTokens.s16),
        Text('Daily Records', style: AbmType.name),
        const SizedBox(height: AbmTokens.s8),
        if (widget.details.recentAttendance.isEmpty)
          const AbmEmpty(
            icon: LucideIcons.calendar,
            title: 'No attendance records yet',
            message: 'Attendance entries will show up here daily.',
          )
        else
          ...widget.details.recentAttendance.map((a) {
            final dStr = a.date != null ? DateFormat('EEEE, dd MMM yyyy').format(a.date!) : '-';
            final isPres = a.status.toLowerCase() == 'present';
            final isLate = a.status.toLowerCase() == 'late';
            final statusColor = isPres ? AbmTokens.success : (isLate ? AbmTokens.warning : AbmTokens.danger);

            return Container(
              margin: const EdgeInsets.only(bottom: AbmTokens.s8),
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br12,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(isPres ? LucideIcons.checkCircle : (isLate ? LucideIcons.clock : LucideIcons.xCircle),
                          size: 16, color: statusColor),
                      const SizedBox(width: AbmTokens.s12),
                      Text(dStr, style: AbmType.body),
                    ],
                  ),
                  AbmStatusPill(label: a.status, color: statusColor),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildLeaveTab(BuildContext context, ScrollController scroll) {
    return ListView(
      controller: scroll,
      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
      children: [
        // Action: Apply for Leave Button
        AbmButton(
          label: 'Apply for Leave for ${widget.child.fullName}',
          onPressed: () => _openApplyLeaveDialog(context),
          icon: LucideIcons.plusCircle,
          expand: true,
        ),
        const SizedBox(height: AbmTokens.s16),
        Text('Past Leave Requests', style: AbmType.name),
        const SizedBox(height: AbmTokens.s8),
        if (widget.details.leaves.isEmpty)
          const AbmEmpty(
            icon: LucideIcons.fileCheck,
            title: 'No leave applications',
            message: 'Tap the button above to request medical or family leave for your child.',
          )
        else
          ...widget.details.leaves.map((l) {
            final fromStr = l.fromDate != null ? DateFormat('dd MMM').format(l.fromDate!) : '-';
            final toStr = l.toDate != null ? DateFormat('dd MMM yyyy').format(l.toDate!) : '-';
            final statusColor = switch (l.status.toLowerCase()) {
              'approved' => AbmTokens.success,
              'rejected' => AbmTokens.danger,
              _ => AbmTokens.warning,
            };

            return Container(
              margin: const EdgeInsets.only(bottom: AbmTokens.s12),
              padding: const EdgeInsets.all(AbmTokens.s16),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br12,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('$fromStr — $toStr', style: AbmType.name),
                      AbmStatusPill(label: l.status, color: statusColor),
                    ],
                  ),
                  if (l.reason.isNotEmpty) ...[
                    const SizedBox(height: AbmTokens.s8),
                    Text('Reason: ${l.reason}', style: AbmType.body.copyWith(color: AbmTokens.muted)),
                  ],
                  if (l.decisionNote.isNotEmpty) ...[
                    const SizedBox(height: AbmTokens.s8),
                    Text('Madrasa Note: "${l.decisionNote}"', style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic)),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }

  void _openApplyLeaveDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => _ApplyLeaveDialog(child: widget.child),
    );
  }

  Widget _statItem(BuildContext context, String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: AbmType.section.copyWith(color: color)),
        const SizedBox(height: 2),
        Text(label, style: AbmType.secondary),
      ],
    );
  }
}

// ── Dialog: Apply for Student Leave ───────────────────────────────────────────
class _ApplyLeaveDialog extends ConsumerStatefulWidget {
  const _ApplyLeaveDialog({required this.child});
  final ParentChild child;

  @override
  ConsumerState<_ApplyLeaveDialog> createState() => _ApplyLeaveDialogState();
}

class _ApplyLeaveDialogState extends ConsumerState<_ApplyLeaveDialog> {
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a reason for leave.')));
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(parentRepositoryProvider).submitLeave(
            studentId: widget.child.studentId,
            fromDate: _fromDate,
            toDate: _toDate,
            reason: reason,
          );
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Leave application submitted successfully!')),
        );
        ref.invalidate(parentChildDetailsProvider(widget.child.studentId));
        ref.invalidate(parentOverviewProvider);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit leave: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Text('Apply for Leave', style: AbmType.section),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Child: ${widget.child.fullName} (${widget.child.grade})', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
            const SizedBox(height: AbmTokens.s16),
            Text('From Date', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: AbmTokens.s4),
            AbmButton(
              label: DateFormat('dd MMM yyyy').format(_fromDate),
              kind: AbmButtonKind.secondary,
              icon: LucideIcons.calendar,
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _fromDate,
                  firstDate: DateTime.now().subtract(const Duration(days: 7)),
                  lastDate: DateTime.now().add(const Duration(days: 60)),
                );
                if (d != null) {
                  setState(() {
                    _fromDate = d;
                    if (_toDate.isBefore(d)) _toDate = d;
                  });
                }
              },
            ),
            const SizedBox(height: AbmTokens.s12),
            Text('To Date (Inclusive)', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: AbmTokens.s4),
            AbmButton(
              label: DateFormat('dd MMM yyyy').format(_toDate),
              kind: AbmButtonKind.secondary,
              icon: LucideIcons.calendar,
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _toDate.isBefore(_fromDate) ? _fromDate : _toDate,
                  firstDate: _fromDate,
                  lastDate: DateTime.now().add(const Duration(days: 60)),
                );
                if (d != null) setState(() => _toDate = d);
              },
            ),
            const SizedBox(height: AbmTokens.s16),
            Text('Reason for Leave', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: AbmTokens.s4),
            TextField(
              controller: _reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'e.g. Fever & doctor appointment, family travel, etc.',
                border: OutlineInputBorder(borderRadius: AbmTokens.br8),
              ),
            ),
          ],
        ),
      ),
      actions: [
        AbmButton(
          label: 'Cancel',
          kind: AbmButtonKind.text,
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        ),
        AbmButton(
          label: _submitting ? 'Submitting…' : 'Submit Application',
          onPressed: _submitting ? null : _submit,
        ),
      ],
    );
  }
}

// ── Bottom Sheet: Class Timetable ─────────────────────────────────────────────
class _ChildTimetableSheet extends StatelessWidget {
  const _ChildTimetableSheet({required this.details});
  final ParentChildDetails details;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                    child: const Icon(LucideIcons.calendar, size: 20, color: AbmTokens.brand),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Class Timetable & Schedule', style: AbmType.section),
                        Text('${details.profile.fullName} • ${details.profile.grade}', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
            Expanded(
              child: details.timetable.isEmpty
                  ? const AbmEmpty(
                      icon: LucideIcons.calendar,
                      title: 'No timetable scheduled',
                      message: 'Class periods will appear here once published.',
                    )
                  : ListView.separated(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
                      itemCount: details.timetable.length,
                      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s16),
                      itemBuilder: (context, i) {
                        final d = details.timetable[i];
                        final dStr = d.date != null ? DateFormat('EEEE, dd MMM').format(d.date!) : d.weekday;

                        return Container(
                          padding: const EdgeInsets.all(AbmTokens.s16),
                          decoration: BoxDecoration(
                            color: AbmTokens.canvas,
                            borderRadius: AbmTokens.br12,
                            border: Border.all(color: d.isToday ? AbmTokens.brand : AbmTokens.hairline, width: d.isToday ? 2 : 1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(dStr, style: AbmType.name.copyWith(color: d.isToday ? AbmTokens.brand : AbmTokens.ink)),
                                  if (d.isToday)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                                      decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
                                      child: Text('Today', style: AbmType.badge),
                                    ),
                                ],
                              ),
                              const SizedBox(height: AbmTokens.s12),
                              ...d.periods.map((p) => Container(
                                margin: const EdgeInsets.only(bottom: AbmTokens.s8),
                                padding: const EdgeInsets.all(AbmTokens.s12),
                                decoration: const BoxDecoration(
                                  color: AbmTokens.fill,
                                  borderRadius: AbmTokens.br8,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 26,
                                      height: 26,
                                      alignment: Alignment.center,
                                      decoration: const BoxDecoration(color: AbmTokens.brandSoft, shape: BoxShape.circle),
                                      child: Text('${p.period}', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                    ),
                                    const SizedBox(width: AbmTokens.s12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.subjectName, style: AbmType.name),
                                          if (p.teacherName.isNotEmpty)
                                            Text('Ustadh: ${p.teacherName}', style: AbmType.secondary),
                                        ],
                                      ),
                                    ),
                                    if (p.startTime.isNotEmpty)
                                      Text('${p.startTime} - ${p.endTime}', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              )),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Notifications Bell Button ──────────────────────────────────────────────────
class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread});
  final int unread;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AbmIconButton(
          icon: LucideIcons.bell,
          tooltip: 'Notifications',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationsScreen()),
          ),
        ),
        if (unread > 0)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AbmTokens.danger,
                borderRadius: AbmTokens.brFull,
                border: Border.all(color: AbmTokens.canvas, width: 1.5),
              ),
              child: Text(
                unread > 9 ? '9+' : '$unread',
                textAlign: TextAlign.center,
                style: AbmType.badge.copyWith(fontSize: 9),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Bottom Sheet: Fee Ledger ──────────────────────────────────────────────────
class _LedgerSheet extends ConsumerWidget {
  const _LedgerSheet({required this.child});
  final ParentChild child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledgerAsync = ref.watch(parentChildLedgerProvider(child.studentId));

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s12),
            Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull)),
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s16, AbmTokens.s24, AbmTokens.s8),
              child: Row(
                children: [
                  const Icon(LucideIcons.receipt, size: 20, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Text('${child.fullName} — Fee Ledger',
                        style: AbmType.section,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
            const AbmHairline(),
            Expanded(
              child: ledgerAsync.when(
                loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
                error: (e, _) => AbmError(
                  message: friendlyErrorMessage(e),
                  onRetry: () => ref.invalidate(parentChildLedgerProvider(child.studentId)),
                ),
                data: (ledger) => _LedgerBody(ledger: ledger, scrollController: scrollController, child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerBody extends StatelessWidget {
  const _LedgerBody({
    required this.ledger,
    required this.scrollController,
    required this.child,
  });
  final FeeLedger ledger;
  final ScrollController scrollController;
  final ParentChild child;

  @override
  Widget build(BuildContext context) {
    final months = ledger.months.reversed.toList();
    final paidMonths = months.where((m) => m.totalPaid > 0 || m.status.toLowerCase() == 'paid').toList();

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32 + MediaQuery.paddingOf(context).bottom),
      children: [
        Container(
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.hairline),
          ),
          child: Row(
            children: [
              Expanded(child: _summaryCell(context, 'Overdue', sar(ledger.arrears), ledger.arrears > 0 ? AbmTokens.danger : AbmTokens.success)),
              Container(width: 1, height: 36, color: AbmTokens.hairline),
              Expanded(child: _summaryCell(context, 'This month', sar(ledger.currentDue), ledger.currentDue > 0 ? AbmTokens.warning : AbmTokens.success)),
              Container(width: 1, height: 36, color: AbmTokens.hairline),
              Expanded(child: _summaryCell(context, 'Total due', sar(ledger.totalOutstanding), ledger.totalOutstanding > 0 ? AbmTokens.danger : AbmTokens.success)),
            ],
          ),
        ),
        if (paidMonths.isNotEmpty) ...[
          const SizedBox(height: AbmTokens.s16),
          AbmButton(
            label: 'Download Latest Invoice (${paidMonths.first.monthLabel})',
            onPressed: () => printOrDownloadFeeInvoice(child: child, month: paidMonths.first),
            icon: LucideIcons.downloadCloud,
            expand: true,
          ),
        ],
        const SizedBox(height: AbmTokens.s16),
        Text('Month-by-month Invoices', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: AbmTokens.s8),
        ...months.map((m) => _MonthRow(month: m, child: child)),
        const SizedBox(height: AbmTokens.s16),
        Container(
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.brand.withValues(alpha: 0.05),
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.15)),
          ),
          child: Column(
            children: [
              Text(
                'To pay fees, submit payment receipts, or for billing questions, reach the accounts office:',
                style: AbmType.secondary,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AbmTokens.s12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AbmButton(
                    label: 'Call Office',
                    kind: AbmButtonKind.secondary,
                    icon: LucideIcons.phone,
                    onPressed: () => launchUrl(Uri.parse('tel:+966500000000')),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  AbmButton(
                    label: 'WhatsApp',
                    kind: AbmButtonKind.secondary,
                    icon: LucideIcons.messageCircle,
                    onPressed: () => launchUrl(Uri.parse('https://wa.me/966500000000'), mode: LaunchMode.externalApplication),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryCell(BuildContext context, String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: AbmType.name.copyWith(color: color)),
        const SizedBox(height: 2),
        Text(label, style: AbmType.secondary),
      ],
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.month, required this.child});
  final LedgerMonth month;
  final ParentChild child;

  @override
  Widget build(BuildContext context) {
    final isPaidOrPartial = month.totalPaid > 0 || month.status.toLowerCase() == 'paid';

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s8),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(month.monthLabel, style: AbmType.name),
                const SizedBox(height: 2),
                Text('Paid ${sar(month.totalPaid)} of ${sar(month.totalDue)}',
                    style: AbmType.secondary),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AbmStatusPill.status(month.waived ? 'Waived' : month.status),
              if (isPaidOrPartial) ...[
                const SizedBox(height: AbmTokens.s8),
                InkWell(
                  onTap: () => printOrDownloadFeeInvoice(child: child, month: month),
                  borderRadius: AbmTokens.br8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                    decoration: BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: AbmTokens.br8,
                      border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.downloadCloud, size: 12, color: AbmTokens.brand),
                        const SizedBox(width: AbmTokens.s4),
                        Text(
                          'PDF Invoice',
                          style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
