import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/dashboard/domain/dashboard_stats_model.dart';
import 'package:abm_madrasa/features/dashboard/presentation/dashboard_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Admin dashboard — redesigned (Phase 2). White, edge-to-edge: a 52px top bar,
/// one row of numbers, one chart, then what needs action. No decoration.
/// Same data: watches [dashboardControllerProvider] and the same stats fields.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final allowed = user != null
        ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role)
        : <String>{};
    final canFinance = allowed.contains(AppModule.finance.name) || allowed.contains(AppModule.accounts.name);
    // Routes this role can reach — gates the quick actions, same as the old dashboard.
    final navRoutes = user != null
        ? user.role
            .navigationItems(allowed)
            .expand((i) => [i.route, ...(i.children?.map((c) => c.route) ?? const <String>[])])
            .toSet()
        : <String>{};
    final state = ref.watch(dashboardControllerProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AbmTopBar(
            title: 'Dashboard',
            subtitle: 'Assalamu Alaikum, ${user?.username ?? ''}',
            actions: [
              AbmIconButton(icon: LucideIcons.search, tooltip: 'Search students', onTap: () => context.go(RouteNames.students)),
            ],
          ),
          Expanded(
            child: state.when(
              loading: () => const _DashboardSkeleton(),
              error: (err, _) => AbmError(
                message: 'Could not load the dashboard.\n${friendlyErrorMessage(err)}',
                onRetry: () => ref.read(dashboardControllerProvider.notifier).refresh(),
              ),
              data: (stats) => RefreshIndicator(
                color: AbmTokens.brand,
                onRefresh: () => ref.read(dashboardControllerProvider.notifier).refresh(),
                child: _Content(stats: stats, canFinance: canFinance, navRoutes: navRoutes),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.stats, required this.canFinance, required this.navRoutes});
  final DashboardStats stats;
  final bool canFinance;
  final Set<String> navRoutes;

  @override
  Widget build(BuildContext context) {
    final rate = stats.attendanceRate;
    final rateStr = '${rate.toStringAsFixed(rate % 1 == 0 ? 0 : 1)}%';
    final numbers = <AbmStat>[
      AbmStat(value: '${stats.totalStudents}', label: 'Students'),
      AbmStat(
        value: rateStr,
        label: stats.markedToday > 0 ? '${stats.presentToday}/${stats.markedToday} present' : 'Attendance',
        color: AbmTokens.success,
      ),
      if (canFinance)
        AbmStat(
          value: NumberFormat.compactCurrency(symbol: 'SAR ').format(stats.feeCollectedThisMonth),
          label: 'Fee this month',
        ),
      AbmStat(value: stats.upcomingEvents.toString().padLeft(2, '0'), label: 'Upcoming events'),
    ];

    final quickActions = <_QuickAction>[
      if (navRoutes.contains(RouteNames.attendance))
        const _QuickAction(LucideIcons.clipboardCheck, 'Attendance', RouteNames.attendance),
      if (navRoutes.contains(RouteNames.finance))
        const _QuickAction(LucideIcons.banknote, 'Collect Fee', RouteNames.finance),
      if (navRoutes.contains(RouteNames.students))
        const _QuickAction(LucideIcons.userPlus, 'Add Student', RouteNames.addStudent),
      if (navRoutes.contains(RouteNames.timetable))
        const _QuickAction(LucideIcons.calendarDays, 'Timetable', RouteNames.timetable),
      if (navRoutes.contains(RouteNames.transport))
        const _QuickAction(LucideIcons.bus, 'Transport', RouteNames.transport),
      if (navRoutes.contains(RouteNames.progressReports))
        const _QuickAction(LucideIcons.fileSpreadsheet, 'Upload Grades', RouteNames.progressReports),
    ];

    final segments = stats.segmentData.entries
        .where((e) => e.value.income != 0 || e.value.expense != 0)
        .toList();

    final content = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(bottom: context.isMobile ? 24 : 24, top: AbmTokens.s8),
      children: [
        // 1 — Numbers
        Padding(
          padding: AbmTokens.screenPad,
          child: _Numbers(numbers: numbers),
        ),
        const SizedBox(height: AbmTokens.s8),
        const AbmHairline(),

        // Quick actions — one-tap shortcuts, gated by the role's nav routes.
        if (quickActions.isNotEmpty) ...[
          const AbmSectionHeader(title: 'Quick actions'),
          _QuickActions(actions: quickActions),
          const AbmHairline(),
        ],

        // 2 — Chart
        if (canFinance && stats.monthlyFinanceData.length > 1) ...[
          const AbmSectionHeader(title: 'Revenue overview'),
          Padding(
            padding: AbmTokens.screenPad,
            child: _ChartCard(data: stats.monthlyFinanceData),
          ),
        ],

        // Accounts this month
        if (canFinance && segments.isNotEmpty) ...[
          const AbmSectionHeader(title: 'Accounts this month'),
          for (final e in segments) _SegmentRow(name: e.key, data: e.value),
        ],

        // 3 — Needs action / recent activity
        AbmSectionHeader(title: 'Recent activity', actionLabel: stats.recentActivities.isNotEmpty ? null : null),
        if (stats.recentActivities.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AbmTokens.s24),
            child: AbmEmpty(icon: LucideIcons.inbox, title: 'Nothing new', message: 'New enrolments and payments show here.'),
          )
        else
          for (var i = 0; i < stats.recentActivities.length; i++) ...[
            if (i > 0) const AbmHairline(indent: 68),
            _ActivityRow(a: stats.recentActivities[i]),
          ],
      ],
    );

    // Data screens render full-width edge-to-edge on desktop (no contentWide cap);
    // inner sections keep AbmTokens.screenPad horizontal padding so nothing is flush.
    return content;
  }
}

/// A one-tap shortcut on the dashboard.
class _QuickAction {
  const _QuickAction(this.icon, this.label, this.route);
  final IconData icon;
  final String label;
  final String route;
}

/// Horizontal row of quick-action tiles — re-adds the shortcut row the old
/// dashboard had (`_buildQuickActions`), token-styled. Each tile pushes the same
/// route the old one did; role gating is applied by the caller.
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.actions});
  final List<_QuickAction> actions;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: AbmTokens.screenPad,
      child: Row(
        children: [
          for (final a in actions)
            Padding(
              padding: const EdgeInsets.only(right: AbmTokens.s12),
              child: _QuickTile(action: a),
            ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.action});
  final _QuickAction action;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: () => context.push(action.route),
      semanticLabel: action.label,
      child: SizedBox(
        width: 84,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br12),
              alignment: Alignment.center,
              child: Icon(action.icon, size: 24, color: AbmTokens.brand),
            ),
            const SizedBox(height: AbmTokens.s8),
            Text(
              action.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AbmType.tiny.copyWith(color: AbmTokens.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// Numbers: 4-across on desktop, 2×2 on mobile — flat, hairline-separated.
class _Numbers extends StatelessWidget {
  const _Numbers({required this.numbers});
  final List<AbmStat> numbers;

  @override
  Widget build(BuildContext context) {
    if (!context.isMobile) return AbmStatRow(stats: numbers);
    final rows = <Widget>[];
    for (var i = 0; i < numbers.length; i += 2) {
      final pair = numbers.sublist(i, (i + 2).clamp(0, numbers.length));
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : AbmTokens.s16),
        child: AbmStatRow(stats: pair),
      ));
    }
    return Column(children: rows);
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.data});
  final List<MonthlyFinanceData> data;

  @override
  Widget build(BuildContext context) {
    final maxRevenue = data.isEmpty ? 1000.0 : data.map((e) => e.revenue).reduce((a, b) => a > b ? a : b);
    final maxY = maxRevenue == 0 ? 1000.0 : maxRevenue * 1.2;
    return Container(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s8, AbmTokens.s16, AbmTokens.s16, AbmTokens.s12),
      decoration: BoxDecoration(border: AbmTokens.hairAll, borderRadius: AbmTokens.br12),
      child: SizedBox(
        height: 190,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: (data.length > 1) ? (data.length - 1).toDouble() : 5.0,
            minY: 0,
            maxY: maxY,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => const FlLine(color: AbmTokens.hairline, strokeWidth: 1),
            ),
            titlesData: FlTitlesData(
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: 1,
                  getTitlesWidget: (value, meta) => Padding(
                    padding: const EdgeInsets.only(top: AbmTokens.s8),
                    child: Text(
                      value >= 0 && value < data.length ? data[value.toInt()].month.split(' ')[0] : '',
                      style: AbmType.tiny,
                    ),
                  ),
                ),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 42,
                  getTitlesWidget: (value, meta) => value == maxY && value != 0
                      ? const SizedBox.shrink()
                      : Text(NumberFormat.compact().format(value), style: AbmType.tiny),
                ),
              ),
            ),
            borderData: FlBorderData(show: false),
            lineBarsData: [
              LineChartBarData(
                spots: data.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.revenue)).toList(),
                isCurved: true,
                color: AbmTokens.brand,
                barWidth: 3,
                isStrokeCapRound: true,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: AbmTokens.brand.withValues(alpha: 0.08)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({required this.name, required this.data});
  final String name;
  final AccountSegmentData data;

  @override
  Widget build(BuildContext context) {
    final net = data.income - data.expense;
    final netColor = net >= 0 ? AbmTokens.success : AbmTokens.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      // Screen stays full-width, but bound the label→amount pair so they read as a
      // unit instead of stranding across a very wide monitor.
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
          child: Row(
            children: [
              Expanded(child: Text(name, style: AbmType.name)),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('SAR ${NumberFormat.decimalPattern().format(net)}', style: AbmType.name.copyWith(color: netColor)),
                  Text('In ${NumberFormat.compact().format(data.income)} · Out ${NumberFormat.compact().format(data.expense)}', style: AbmType.tiny),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.a});
  final RecentActivity a;

  @override
  Widget build(BuildContext context) {
    final isFee = a.type == 'Fee';
    // Bound the row so the time doesn't strand at the far edge on wide monitors.
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
        child: AbmListRow(
          leading: SizedBox(
            width: 40,
            height: 40,
            child: Icon(isFee ? LucideIcons.wallet : LucideIcons.userPlus, size: 22, color: AbmTokens.brand),
          ),
          title: a.title,
          subtitle: a.subtitle,
          trailing: Text(abmRelativeTime(a.time.toLocal()), style: AbmType.tiny),
        ),
      ),
    );
  }
}

class _DashboardSkeleton extends StatelessWidget {
  const _DashboardSkeleton();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AbmTokens.s16),
      children: [
        Row(children: const [
          Expanded(child: _SkStat()),
          SizedBox(width: AbmTokens.s24),
          Expanded(child: _SkStat()),
        ]),
        const SizedBox(height: AbmTokens.s24),
        Row(children: const [
          Expanded(child: _SkStat()),
          SizedBox(width: AbmTokens.s24),
          Expanded(child: _SkStat()),
        ]),
        const SizedBox(height: AbmTokens.s32),
        const AbmSkeleton(height: 190, radius: AbmTokens.r12),
        const SizedBox(height: AbmTokens.s32),
        const AbmListSkeleton(rows: 4),
      ],
    );
  }
}

class _SkStat extends StatelessWidget {
  const _SkStat();
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          AbmSkeleton(width: 70, height: 26),
          SizedBox(height: AbmTokens.s8),
          AbmSkeleton(width: 100, height: 12),
        ],
      );
}
