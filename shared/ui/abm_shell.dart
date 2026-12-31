import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/assistant/presentation/erp_assistant_chat_modal.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/institute_banner_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

// ── Dark sidebar / rail palette ──────────────────────────────────────────────
// The old `MainShellScaffold` look: a brand dark-green surface (`colors.primary`)
// with white-alpha inactive text/icons and a gold (`colors.secondary`) active
// accent. Derived from existing tokens — no raw colours introduced. Only the
// desktop sidebar and tablet rail use these; the content area, the mobile bottom
// bar and the mobile top-bar institute switcher stay on the light palette.
const Color _navBg = AbmTokens.brand;
const Color _navActive = AbmTokens.gold;
final Color _navActiveBg = AbmTokens.onBrand.withValues(alpha: 0.12);
final Color _navInactive = AbmTokens.onBrand.withValues(alpha: 0.75);
final Color _navText = AbmTokens.onBrand.withValues(alpha: 0.90);
final Color _navHair = AbmTokens.onBrand.withValues(alpha: 0.16);
final Color _navFill = AbmTokens.onBrand.withValues(alpha: 0.08);
final Color _navAvatar = AbmTokens.onBrand.withValues(alpha: 0.14);
final Color _navOverline = AbmTokens.onBrand.withValues(alpha: 0.60);

/// A bottom-bar / sidebar destination.
class AbmTab {
  const AbmTab({required this.route, required this.icon, required this.label, this.unreadDot = false});
  final String route;
  final IconData icon;
  final String label;

  /// Marks the destination that carries the unread-notifications badge (the
  /// Inbox tab). The live count comes from `unreadCountProvider`, passed into
  /// the bars as `unread`; this just flags which tab it belongs on.
  final bool unreadDot;
}

/// New navigation shell — replaces `MainShellScaffold` as the `ShellRoute`
/// builder. Presentation only: it reads the SAME auth + permission providers and
/// navigates with go_router; it changes no redirect or role logic.
///
/// - Mobile (<600): content + a 5-tab bottom bar (Home · Role · Inbox · Explore · Profile).
/// - Tablet (600–1023): a 72px icon rail + content.
/// - Desktop (≥1024): a 240px dark-green sidebar + content.
class AbmShell extends ConsumerWidget {
  const AbmShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authControllerProvider).value?.role ?? AppRoles.staff;
    final allowed = ref.read(permissionControllerProvider.notifier).getPermissionsForRole(role);
    final location = GoRouterState.of(context).uri.path;
    final tabs = buildTabs(role, allowed);
    final current = _activeIndex(tabs, location);
    // Live unread-notifications count — restores the badge the old shell showed
    // on every screen for every role (was a hardcoded static dot here).
    final unread = ref.watch(unreadCountProvider);

    void go(String route) {
      if (GoRouterState.of(context).uri.path != route) context.go(route);
    }

    if (context.isDesktop) {
      return Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: Row(
          children: [
            _Sidebar(role: role, allowed: allowed, location: location, onGo: go, unread: unread),
            const VerticalDivider(width: 1, thickness: 1, color: AbmTokens.hairline),
            Expanded(child: _adaptChildViewport(context, AbmTokens.sidebar + 1, SelectionArea(child: child))),
          ],
        ),
      );
    }

    if (context.isTablet) {
      return Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: Row(
          children: [
            _Rail(tabs: tabs, current: current, onGo: go, unread: unread),
            const VerticalDivider(width: 1, thickness: 1, color: AbmTokens.hairline),
            Expanded(child: _adaptChildViewport(context, AbmTokens.rail + 1, SelectionArea(child: child))),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SelectionArea(child: child),
      bottomNavigationBar: AbmBottomBar(tabs: tabs, current: current, onGo: go, unread: unread),
    );
  }

  /// Reflects the actual content-pane width (after subtracting desktop sidebar
  /// or tablet rail) so `context.isMobile` / `isTablet` / `isDesktop` and
  /// `MediaQuery.sizeOf(context).width` stay accurate inside child screens.
  static Widget _adaptChildViewport(BuildContext context, double navReservedWidth, Widget child) {
    final mq = MediaQuery.of(context);
    final adjustedWidth = (mq.size.width - navReservedWidth).clamp(0.0, mq.size.width);
    return MediaQuery(
      data: mq.copyWith(size: Size(adjustedWidth, mq.size.height)),
      child: child,
    );
  }

  /// The 5 mobile tabs for [role], from the existing permission logic.
  static List<AbmTab> buildTabs(String role, Set<String> allowed) {
    final home = role.defaultRoute(allowed);
    final (roleRoute, roleIcon, roleLabel) = _roleTab(role, allowed);
    return [
      AbmTab(route: home, icon: LucideIcons.home, label: 'Home'),
      AbmTab(route: roleRoute, icon: roleIcon, label: roleLabel),
      const AbmTab(route: RouteNames.notifications, icon: LucideIcons.inbox, label: 'Inbox', unreadDot: true),
      const AbmTab(route: RouteNames.explore, icon: LucideIcons.layoutGrid, label: 'Explore'),
      const AbmTab(route: RouteNames.profile, icon: LucideIcons.user, label: 'Profile'),
    ];
  }

  static (String, IconData, String) _roleTab(String role, Set<String> allowed) {
    switch (role) {
      case AppRoles.teacher:
        // Teachers are the daily attendance-takers, so Attendance stays their
        // labelled quick-tab even when they also have Hifz access (Hifz remains
        // reachable from the Home tab and Explore).
        if (role.canAccess(AppModule.attendance, allowed)) {
          return (RouteNames.attendance, LucideIcons.clipboardCheck, 'Attendance');
        }
        if (role.canAccess(AppModule.hifz, allowed)) {
          return (RouteNames.hifz, LucideIcons.bookOpen, 'Hifz');
        }
        return (RouteNames.attendance, LucideIcons.clipboardCheck, 'Attendance');
      case AppRoles.treasurer:
        if (role.canAccess(AppModule.accounts, allowed)) {
          return (RouteNames.accounts, LucideIcons.wallet, 'Accounts');
        }
        return (RouteNames.dashboard, LucideIcons.layoutDashboard, 'Dashboard');
      default:
        if (role.canAccess(AppModule.attendance, allowed)) {
          return (RouteNames.attendance, LucideIcons.clipboardCheck, 'Attendance');
        }
        // Fall back to the next allowed nav item.
        final items = role.navigationItems(allowed);
        final first = items.isNotEmpty ? items.first : null;
        return (first?.route ?? RouteNames.dashboard, first?.icon ?? LucideIcons.layoutDashboard, first?.label ?? 'Menu');
    }
  }

  static int _activeIndex(List<AbmTab> tabs, String location) {
    var best = 0;
    var bestLen = -1;
    for (var i = 0; i < tabs.length; i++) {
      final r = tabs[i].route;
      if (location == r || location.startsWith('$r/')) {
        if (r.length > bestLen) {
          best = i;
          bestLen = r.length;
        }
      }
    }
    return best;
  }
}

/// The mobile 5-tab bottom bar. Icon-only (tooltip + Semantics each), active tab
/// filled/heavier, live unread count on Inbox. No raised centre button.
class AbmBottomBar extends StatelessWidget {
  const AbmBottomBar({super.key, required this.tabs, required this.current, required this.onGo, this.unread = 0});
  final List<AbmTab> tabs;
  final int current;
  final void Function(String route) onGo;
  final int unread;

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
              for (var i = 0; i < tabs.length; i++) Expanded(child: _tab(context, i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int i) {
    final tab = tabs[i];
    final active = i == current;
    final color = active ? AbmTokens.brand : AbmTokens.muted;
    return Tooltip(
      message: tab.label,
      child: AbmPressable(
        onTap: () => onGo(tab.route),
        haptic: true,
        semanticLabel: tab.label,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(tab.icon, size: 24, color: color),
                  if (tab.unreadDot && unread > 0)
                    Positioned(
                      top: -8,
                      right: -12,
                      child: _CountBadge(unread),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(color: active ? AbmTokens.brand : Colors.transparent, shape: BoxShape.circle),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tablet icon rail (72px) — dark-green surface, white/gold icons (matches the
/// desktop sidebar).
class _Rail extends StatelessWidget {
  const _Rail({required this.tabs, required this.current, required this.onGo, this.unread = 0});
  final List<AbmTab> tabs;
  final int current;
  final void Function(String route) onGo;
  final int unread;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AbmTokens.rail,
      color: _navBg,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const SizedBox(height: AbmTokens.s16),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: _navAvatar, borderRadius: AbmTokens.br8),
                      alignment: Alignment.center,
                      child: const Icon(LucideIcons.graduationCap, color: AbmTokens.onBrand, size: 20),
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    const _InstituteSwitcher(variant: _SwitcherVariant.rail),
                    for (var i = 0; i < tabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                        child: tabs[i].unreadDot
                            ? Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  AbmIconButton(
                                    icon: tabs[i].icon,
                                    tooltip: tabs[i].label,
                                    color: i == current ? _navActive : _navInactive,
                                    onTap: () => onGo(tabs[i].route),
                                  ),
                                  if (unread > 0) Positioned(top: 4, right: 4, child: _CountBadge(unread)),
                                ],
                              )
                            : AbmIconButton(
                                icon: tabs[i].icon,
                                tooltip: tabs[i].label,
                                color: i == current ? _navActive : _navInactive,
                                onTap: () => onGo(tabs[i].route),
                              ),
                      ),
                    const Spacer(),
                    // AI Assistant — reachable from every screen (was dropped from the shell).
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                      child: AbmIconButton(
                        icon: LucideIcons.sparkles,
                        tooltip: 'AI Assistant',
                        color: _navInactive,
                        onTap: () => showErpAssistantModal(context),
                      ),
                    ),
                    const SizedBox(height: AbmTokens.s8),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop dark-green sidebar (240px): wordmark, role nav items, profile/settings
/// footer. White-alpha inactive, gold active (old `MainShellScaffold` palette).
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.role, required this.allowed, required this.location, required this.onGo, this.unread = 0});
  final String role;
  final Set<String> allowed;
  final String location;
  final void Function(String route) onGo;
  final int unread;

  bool _isActive(String route) => location == route || location.startsWith('$route/');

  @override
  Widget build(BuildContext context) {
    final items = role.navigationItems(allowed);
    return Container(
      width: AbmTokens.sidebar,
      color: _navBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s24, AbmTokens.s16, AbmTokens.s16),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: _navAvatar, borderRadius: AbmTokens.br8),
                    alignment: Alignment.center,
                    child: const Icon(LucideIcons.graduationCap, color: AbmTokens.onBrand, size: 20),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(child: Text('Anas Bin Malik', style: AbmType.section.copyWith(color: AbmTokens.onBrand), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            const _InstituteSwitcher(variant: _SwitcherVariant.sidebar),
            Expanded(
              child: _SidebarNav(
                children: [
                  for (final item in items)
                    if (item.children != null && item.children!.isNotEmpty)
                      _NavSection(item: item, location: location, onGo: onGo)
                    else
                      _navRow(item.icon, item.label, item.route),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: _navHair),
            // Compact footer pill — Notifications / AI Assistant / Profile /
            // Settings as one row of icon+label columns (was four stacked
            // full-width rows), which also frees vertical room for the nav above.
            _footerPill(context),
          ],
        ),
      ),
    );
  }

  Widget _navRow(IconData icon, String label, String route, {int badgeCount = 0}) {
    final active = _isActive(route);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: AbmPressable(
        onTap: () => onGo(route),
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
          decoration: BoxDecoration(
            color: active ? _navActiveBg : Colors.transparent,
            borderRadius: AbmTokens.br8,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: active ? _navActive : _navInactive),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AbmType.name.copyWith(color: active ? _navActive : _navText, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
                ),
              ),
              if (badgeCount > 0) _CountBadge(badgeCount),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact footer pill: Notifications / AI Assistant / Profile / Settings as a
  /// single row of icon-over-label columns inside a rounded, subtly-tinted
  /// container with a hairline border — replaces the four stacked full-width
  /// footer rows, matching the reference footer and freeing vertical room for the
  /// scrollable nav above.
  Widget _footerPill(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s8, AbmTokens.s8, AbmTokens.s8, AbmTokens.s12),
      child: Container(
        decoration: BoxDecoration(
          color: _navFill,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: _navHair),
        ),
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: AbmTokens.s8),
        child: Row(
          children: [
            Expanded(
              child: _footerItem(
                icon: LucideIcons.inbox,
                label: 'Alerts',
                route: RouteNames.notifications,
                badgeCount: unread,
              ),
            ),
            Expanded(
              child: _footerItem(
                icon: LucideIcons.sparkles,
                label: 'AI',
                onTap: () => showErpAssistantModal(context),
              ),
            ),
            Expanded(
              child: _footerItem(
                icon: LucideIcons.user,
                label: 'Profile',
                route: RouteNames.profile,
              ),
            ),
            Expanded(
              child: _footerItem(
                icon: LucideIcons.settings,
                label: 'Settings',
                route: RouteNames.settings,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One column of the footer pill: a centred icon (optionally badged with the
  /// unread count) over a short label, independently tappable with the same
  /// active treatment as the nav rows. Pass [route] to navigate, or [onTap] for
  /// an action (the AI Assistant modal).
  Widget _footerItem({
    required IconData icon,
    required String label,
    String? route,
    VoidCallback? onTap,
    int badgeCount = 0,
  }) {
    final active = route != null && _isActive(route);
    return AbmPressable(
      onTap: onTap ?? () => onGo(route!),
      semanticLabel: label,
      borderRadius: AbmTokens.br8,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: active ? _navActiveBg : Colors.transparent,
          borderRadius: AbmTokens.br8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 22,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: 20, color: active ? _navActive : _navInactive),
                  if (badgeCount > 0)
                    Positioned(top: -6, right: -8, child: _CountBadge(badgeCount)),
                ],
              ),
            ),
            const SizedBox(height: AbmTokens.s4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AbmType.tiny.copyWith(
                color: active ? _navActive : _navText,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrollable main-nav area for the desktop sidebar. Owns a [ScrollController]
/// so a persistent, light scrollbar can signal that the nav scrolls on short
/// windows — Flutter web's default thumb is near-invisible on the dark sidebar,
/// and the pinned footer squeezes the scroll region so items can hide.
class _SidebarNav extends StatefulWidget {
  const _SidebarNav({required this.children});
  final List<Widget> children;

  @override
  State<_SidebarNav> createState() => _SidebarNavState();
}

class _SidebarNavState extends State<_SidebarNav> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // RawScrollbar paints a thumb deterministically on web (the Material
    // Scrollbar's theme thumb colour is unreliable on the canvas renderer).
    // Light token thumb (white @ 40%) so it reads on the dark-green sidebar.
    return RawScrollbar(
      controller: _controller,
      thumbVisibility: true,
      thumbColor: AbmTokens.onBrand.withValues(alpha: 0.4),
      thickness: 6,
      radius: const Radius.circular(AbmTokens.s4),
      child: ListView(
        controller: _controller,
        // Bottom pad so the last item doesn't jam the footer divider, and a
        // little right pad so rows clear the always-on thumb.
        padding: const EdgeInsets.fromLTRB(AbmTokens.s8, 0, AbmTokens.s12, AbmTokens.s12),
        children: widget.children,
      ),
    );
  }
}

/// A desktop-sidebar parent that has sub-items. The header is tappable to the
/// section's own landing route; a trailing chevron expands / collapses the
/// children (each a token-styled row that highlights when it is the active
/// route). The section auto-expands when the current route moves inside it —
/// mirrors the old `MainShellScaffold` ExpansionTile behaviour, restyled with
/// the redesign tokens so children are reachable from the dark sidebar.
class _NavSection extends StatefulWidget {
  const _NavSection({required this.item, required this.location, required this.onGo});
  final AppNavItem item;
  final String location;
  final void Function(String route) onGo;

  @override
  State<_NavSection> createState() => _NavSectionState();
}

class _NavSectionState extends State<_NavSection> {
  late bool _expanded = _sectionActive;

  bool _isActive(String route) => widget.location == route || widget.location.startsWith('$route/');

  bool get _sectionActive =>
      _isActive(widget.item.route) || (widget.item.children?.any((c) => _isActive(c.route)) ?? false);

  @override
  void didUpdateWidget(covariant _NavSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Auto-expand whenever navigation moves the current route into this section.
    // Never auto-collapses, so a section the user opened stays open.
    if (widget.location != oldWidget.location && _sectionActive && !_expanded) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final sectionActive = _sectionActive;
    final children = item.children ?? const <AppNavItem>[];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Label + icon navigate to the section's landing page.
              Expanded(
                child: AbmPressable(
                  onTap: () => widget.onGo(item.route),
                  semanticLabel: item.label,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                    child: Row(
                      children: [
                        Icon(item.icon, size: 20, color: sectionActive ? _navActive : _navInactive),
                        const SizedBox(width: AbmTokens.s12),
                        Expanded(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AbmType.name.copyWith(
                              color: sectionActive ? _navActive : _navText,
                              fontWeight: sectionActive ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Chevron toggles expand / collapse without navigating.
              AbmPressable(
                onTap: () => setState(() => _expanded = !_expanded),
                semanticLabel: _expanded ? 'Collapse ${item.label}' : 'Expand ${item.label}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                  child: Icon(
                    _expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                    size: 18,
                    color: _navInactive,
                  ),
                ),
              ),
            ],
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.only(left: AbmTokens.s16, top: 2, bottom: 2),
              child: Container(
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: _navHair)),
                ),
                child: Column(
                  children: [for (final child in children) _childRow(child)],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _childRow(AppNavItem child) {
    final active = _isActive(child.route);
    return Padding(
      padding: const EdgeInsets.only(left: AbmTokens.s8, top: 2, bottom: 2),
      child: AbmPressable(
        onTap: () => widget.onGo(child.route),
        semanticLabel: child.label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
          decoration: BoxDecoration(
            color: active ? _navActiveBg : Colors.transparent,
            borderRadius: AbmTokens.br8,
          ),
          child: Row(
            children: [
              Icon(child.icon, size: 18, color: active ? _navActive : _navInactive),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Text(
                  child.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AbmType.name.copyWith(
                    color: active ? _navActive : _navText,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small unread-count badge (shows "99+" past 99), token-styled. Replaces the
/// old static unread dot with a live count from `unreadCountProvider`, shown on
/// the shell's notifications entries (mobile Inbox tab, tablet rail, desktop
/// sidebar). Gold fill + white text reads on both the light bottom bar and the
/// dark sidebar/rail.
class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: const BoxDecoration(color: AbmTokens.gold, borderRadius: AbmTokens.brFull),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.w700),
      ),
    );
  }
}

enum _SwitcherVariant { sidebar, rail, topbar }

/// The active-institute switcher, surfaced in the shell so global admins can
/// re-scope data from every redesigned screen (the old `InstituteBannerChip`
/// only lived in `ABMPageHeader`, which the redesign replaced). It reuses the
/// existing picker via [showInstitutePicker] and the existing
/// `selectedInstituteProvider` — no scoping/provider logic changes here.
///
/// Self-gates to super admin / IT admin (same `canSwitch` rule as the old chip);
/// for every other role it renders nothing, so non-global roles never see it.
/// - sidebar: a labelled pill under the desktop brand header (dark treatment).
/// - rail: an icon button in the tablet rail (dark treatment).
/// - topbar: a compact icon button added to [AbmTopBar] on mobile only (light).
class _InstituteSwitcher extends ConsumerWidget {
  const _InstituteSwitcher({required this.variant});
  final _SwitcherVariant variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(authControllerProvider).asData?.value?.role;
    final canSwitch = role == AppRoles.superAdmin || role == AppRoles.itAdmin;
    if (!canSwitch) return const SizedBox.shrink();

    final institute = ref.watch(selectedInstituteProvider);
    void open() => showInstitutePicker(context, ref);

    switch (variant) {
      case _SwitcherVariant.rail:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
          child: AbmIconButton(
            icon: institute.icon,
            tooltip: 'Switch institute · ${institute.name}',
            color: _navInactive,
            onTap: open,
          ),
        );
      case _SwitcherVariant.topbar:
        return AbmIconButton(
          icon: LucideIcons.building2,
          tooltip: 'Switch institute · ${institute.name}',
          color: AbmTokens.muted,
          onTap: open,
        );
      case _SwitcherVariant.sidebar:
        return Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s8, 0, AbmTokens.s8, AbmTokens.s8),
          child: AbmPressable(
            onTap: open,
            semanticLabel: 'Switch institute. Current institute: ${institute.name}',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
              decoration: BoxDecoration(
                color: _navFill,
                borderRadius: AbmTokens.br12,
                border: Border.all(color: _navHair),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(color: _navAvatar, borderRadius: AbmTokens.br8),
                    alignment: Alignment.center,
                    child: Icon(institute.icon, size: 16, color: AbmTokens.gold),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('INSTITUTE', style: AbmType.tiny.copyWith(color: _navOverline)),
                        Text(
                          institute.name,
                          style: AbmType.name.copyWith(color: AbmTokens.onBrand),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s8),
                  Icon(LucideIcons.chevronsUpDown, size: 16, color: _navInactive),
                ],
              ),
            ),
          ),
        );
    }
  }
}

/// A reusable 52px mobile top bar for redesigned screens (title left, ≤2 actions
/// right; or a back arrow + centred title for detail screens).
class AbmTopBar extends StatelessWidget implements PreferredSizeWidget {
  const AbmTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.showBack = false,
    this.centerTitle = false,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool showBack;
  final bool centerTitle;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => Size.fromHeight(subtitle != null && subtitle!.isNotEmpty ? 64 : AbmTokens.topBar);

  @override
  Widget build(BuildContext context) {
    final titleCol = Column(
      crossAxisAlignment: centerTitle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: AbmType.title.copyWith(fontSize: centerTitle ? 17 : 22), maxLines: 1, overflow: TextOverflow.ellipsis),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(subtitle!, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
    return SafeArea(
      bottom: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AbmTokens.topBar),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final hasActions = actions.isNotEmpty || context.isMobile;
              final maxActionsWidth = constraints.maxWidth * 0.52;
              return Row(
                children: [
                  if (showBack)
                    AbmIconButton(
                      icon: LucideIcons.arrowLeft,
                      tooltip: 'Back',
                      onTap: onBack ?? () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: AbmTokens.s8),
                  Expanded(child: centerTitle ? Center(child: titleCol) : titleCol),
                  if (hasActions)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxActionsWidth),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (context.isMobile) const _InstituteSwitcher(variant: _SwitcherVariant.topbar),
                            ...actions,
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
