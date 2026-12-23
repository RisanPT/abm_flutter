import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Explore — replaces the drawer. A search field + grouped module rows, built
/// entirely from the existing permission logic (`navigationItems`), so it can
/// never show a module the user cannot open.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(authControllerProvider).value?.role ?? AppRoles.staff;
    final allowed = ref.read(permissionControllerProvider.notifier).getPermissionsForRole(role);
    final items = role.navigationItems(allowed);
    final q = _query.trim().toLowerCase();

    // Flatten to (groupLabel, leafItem) honouring the search query.
    final groups = <_Group>[];
    for (final item in items) {
      final leaves = (item.children != null && item.children!.isNotEmpty) ? item.children! : [item];
      final matching = q.isEmpty ? leaves : leaves.where((l) => l.label.toLowerCase().contains(q)).toList();
      if (matching.isNotEmpty) groups.add(_Group(item.label, matching));
    }

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AbmTopBar(title: 'Explore'),
            Padding(
              padding: AbmTokens.screenPad,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                decoration: BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                child: Row(
                  children: [
                    const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        style: AbmType.body,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: 'Search modules',
                          hintStyle: AbmType.body.copyWith(color: AbmTokens.muted),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: groups.isEmpty
                  ? const AbmEmpty(icon: LucideIcons.searchX, title: 'Nothing found', message: 'Try a different search.')
                  : ListView(
                      children: [
                        for (final g in groups) ...[
                          AbmSectionHeader(title: g.label),
                          for (final leaf in g.items)
                            AbmListRow(
                              leading: _IconBadge(icon: leaf.icon),
                              title: leaf.label,
                              trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.muted),
                              onTap: () => context.go(leaf.route),
                            ),
                        ],
                        const SizedBox(height: AbmTokens.s24),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Group {
  _Group(this.label, this.items);
  final String label;
  final List<AppNavItem> items;
}

/// A plain Lucide icon (no tinted square) in a fixed box, as a row leading.
class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});
  final IconData icon;
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 40, height: 40, child: Icon(icon, size: 22, color: AbmTokens.brand));
}
