import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/features/assistant/presentation/erp_assistant_chat_modal.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Profile — name, role, institute, and the actions that used to be scattered in
/// the shell: settings, AI assistant, report a bug, and logout. Logout calls the
/// same `AuthController.logout()` as before; the router then redirects to login.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final name = user?.username ?? 'Signed in';
    final roleLabel = (user?.role ?? '').label;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AbmTopBar(title: 'Profile'),
            const SizedBox(height: AbmTokens.s16),
            Center(child: AbmAvatar(name: name, photoUrl: user?.photoUrl, radius: 44)),
            const SizedBox(height: AbmTokens.s12),
            Center(child: Text(name, style: AbmType.title)),
            const SizedBox(height: 2),
            Center(child: Text(roleLabel.isEmpty ? '—' : roleLabel, style: AbmType.secondary)),
            const SizedBox(height: AbmTokens.s24),
            const AbmHairline(),
            Expanded(
              child: ListView(
                children: [
                  AbmListRow(
                    leading: const _Leading(LucideIcons.settings),
                    title: 'Settings',
                    trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.muted),
                    onTap: () => context.go(RouteNames.settings),
                  ),
                  const AbmHairline(indent: AbmTokens.s16),
                  AbmListRow(
                    leading: const _Leading(LucideIcons.sparkles),
                    title: 'AI Assistant',
                    subtitle: 'Ask about the madrasa',
                    trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.muted),
                    onTap: () => showErpAssistantModal(context),
                  ),
                  const AbmHairline(indent: AbmTokens.s16),
                  AbmListRow(
                    leading: const _Leading(LucideIcons.bug),
                    title: 'Report a bug',
                    trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.muted),
                    onTap: () => context.go(RouteNames.settings),
                  ),
                  const AbmHairline(indent: AbmTokens.s16),
                  AbmListRow(
                    leading: const _Leading(LucideIcons.logOut, danger: true),
                    title: 'Log out',
                    onTap: () => _confirmLogout(context, ref),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showAbmSheet<bool>(
      context,
      title: 'Log out?',
      child: Padding(
        padding: AbmTokens.screenPad,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('You can sign back in any time.', style: AbmType.secondary),
            const SizedBox(height: AbmTokens.s24),
            Row(
              children: [
                Expanded(child: AbmButton(label: 'Cancel', kind: AbmButtonKind.secondary, expand: true, onPressed: () => Navigator.of(context).pop(false))),
                const SizedBox(width: AbmTokens.s12),
                Expanded(child: AbmButton(label: 'Log out', danger: true, expand: true, onPressed: () => Navigator.of(context).pop(true))),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }
}

class _Leading extends StatelessWidget {
  const _Leading(this.icon, {this.danger = false});
  final IconData icon;
  final bool danger;
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 40, height: 40, child: Icon(icon, size: 22, color: danger ? AbmTokens.danger : AbmTokens.brand));
}
