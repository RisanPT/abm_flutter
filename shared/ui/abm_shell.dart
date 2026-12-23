import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// A bottom-bar / sidebar destination.
class AbmTab {
  const AbmTab({required this.route, required this.icon, required this.label, this.unreadDot = false});
  final String route;
  final IconData icon;
  final String label;
  final bool unreadDot;
}

/// New navigation shell — replaces `MainShellScaffold` as the `ShellRoute`
/// builder. Presentation only: it reads the SAME auth + permission providers and
/// navigates with go_router; it changes no redirect or role logic.
///
/// - Mobile (<600): content + a 5-tab bottom bar (Home · Role · Inbox · Explore · Profile).
/// - Tablet (600–1023): a 72px icon rail + content.
/// - Desktop (≥1024): a 240px light sidebar + content.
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

    void go(String route) {
      if (GoRouterState.of(context).uri.path != route) context.go(route);
    }

    if (context.isDesktop) {
      return Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: Row(
          children: [
            _Sidebar(role: role, allowed: allowed, location: location, onGo: go),
            const VerticalDivider(width: 1, thickness: 1, color: AbmTokens.hairline),
            Expanded(child: child),
          ],
        ),
      );
    }

    if (context.isTablet) {
      return Scaffold(
        backgroundColor: AbmTokens.canvas,
        body: Row(
          children: [
            _Rail(tabs: tabs, current: current, onGo: go),
            const VerticalDivider(width: 1, thickness: 1, color: AbmTokens.hairline),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: child,
      bottomNavigationBar: AbmBottomBar(tabs: tabs, current: current, onGo: go),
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
/// filled/heavier, unread dot on Inbox. No raised centre button.
class AbmBottomBar extends StatelessWidget {
  const AbmBottomBar({super.key, required this.tabs, required this.current, required this.onGo});
  final List<AbmTab> tabs;
  final int current;
  final void Function(String route) onGo;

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
                  if (tab.unreadDot)
                    Positioned(
                      top: -2,
                      right: -4,
                      child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AbmTokens.gold, shape: BoxShape.circle)),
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

/// Tablet icon rail (72px).
class _Rail extends StatelessWidget {
  const _Rail({required this.tabs, required this.current, required this.onGo});
  final List<AbmTab> tabs;
  final int current;
  final void Function(String route) onGo;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AbmTokens.rail,
      color: AbmTokens.canvas,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: AbmTokens.s16),
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
              alignment: Alignment.center,
              child: const Icon(LucideIcons.graduationCap, color: AbmTokens.onBrand, size: 20),
            ),
            const SizedBox(height: AbmTokens.s16),
            for (var i = 0; i < tabs.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                child: AbmIconButton(
                  icon: tabs[i].icon,
                  tooltip: tabs[i].label,
                  badge: tabs[i].unreadDot,
                  color: i == current ? AbmTokens.brand : AbmTokens.muted,
                  onTap: () => onGo(tabs[i].route),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Desktop light sidebar (240px): wordmark, role nav items, profile/settings footer.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.role, required this.allowed, required this.location, required this.onGo});
  final String role;
  final Set<String> allowed;
  final String location;
  final void Function(String route) onGo;

  bool _isActive(String route) => location == route || location.startsWith('$route/');

  @override
  Widget build(BuildContext context) {
    final items = role.navigationItems(allowed);
    return Container(
      width: AbmTokens.sidebar,
      color: AbmTokens.canvas,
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
                    decoration: const BoxDecoration(color: AbmTokens.brand, borderRadius: AbmTokens.br8),
                    alignment: Alignment.center,
                    child: const Icon(LucideIcons.graduationCap, color: AbmTokens.onBrand, size: 20),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(child: Text('Anas Bin Malik', style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
                children: [
                  for (final item in items) _navRow(item.icon, item.label, item.route),
                ],
              ),
            ),
            const AbmHairline(),
            _navRow(LucideIcons.user, 'Profile', RouteNames.profile),
            _navRow(LucideIcons.settings, 'Settings', RouteNames.settings),
            const SizedBox(height: AbmTokens.s8),
          ],
        ),
      ),
    );
  }

  Widget _navRow(IconData icon, String label, String route) {
    final active = _isActive(route);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: AbmPressable(
        onTap: () => onGo(route),
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
          decoration: BoxDecoration(
            color: active ? AbmTokens.brandSoft : Colors.transparent,
            borderRadius: AbmTokens.br8,
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: active ? AbmTokens.brand : AbmTokens.muted),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AbmType.name.copyWith(color: active ? AbmTokens.brand : AbmTokens.ink, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
  Size get preferredSize => const Size.fromHeight(AbmTokens.topBar);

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
    return SizedBox(
      height: AbmTokens.topBar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
        child: Row(
          children: [
            if (showBack)
              AbmIconButton(icon: LucideIcons.arrowLeft, tooltip: 'Back', onTap: onBack ?? () => Navigator.of(context).maybePop())
            else
              const SizedBox(width: AbmTokens.s8),
            Expanded(child: centerTitle ? Center(child: titleCol) : titleCol),
            ...actions,
          ],
        ),
      ),
    );
  }
}
