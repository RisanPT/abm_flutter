import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/user_admin/presentation/user_management_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/attendance_cutoff_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/evaluation_terms_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/attendance_geofence_screen.dart';
import 'package:abm_madrasa/features/notifications/presentation/bug_report.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(title: 'Settings', showBack: true),
      body: userAsync.when(
        data: (user) {
          if (user == null) return const Center(child: Text('User not found'));

          final isAdmin = user.role == AppRoles.itAdmin ||
              user.role == AppRoles.superAdmin ||
              user.role == AppRoles.headMaster ||
              user.role == AppRoles.principal;
          final isItAdmin = user.role == AppRoles.itAdmin || user.role == AppRoles.superAdmin;

          return ListView(
            padding: const EdgeInsets.all(AbmTokens.s16),
            children: [
              _ProfileSection(user: user),
              const SizedBox(height: AbmTokens.s24),
              if (isAdmin) ...[
                const AbmSectionHeader(title: 'User administration'),
                const SizedBox(height: AbmTokens.s12),
                _SettingsTile(
                  icon: LucideIcons.userPlus,
                  title: 'Role assignment',
                  subtitle: 'Manage user roles and permissions',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const UserManagementScreen()),
                    );
                  },
                ),
                const SizedBox(height: AbmTokens.s8),
                _SettingsTile(
                  icon: LucideIcons.shieldCheck,
                  title: 'Module permissions',
                  subtitle: 'Configure module access per role',
                  onTap: () => context.push(RouteNames.permissions),
                ),
                const SizedBox(height: AbmTokens.s8),
                _SettingsTile(
                  icon: LucideIcons.timer,
                  title: 'Attendance cut-off times',
                  subtitle: 'Auto-absent time per shift & weekday',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const AttendanceCutoffScreen()),
                    );
                  },
                ),
                const SizedBox(height: AbmTokens.s8),
                _SettingsTile(
                  icon: LucideIcons.mapPin,
                  title: 'Attendance location',
                  subtitle: 'Restrict check-in to the madrasa premises',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const AttendanceGeofenceScreen()),
                    );
                  },
                ),
                const SizedBox(height: AbmTokens.s8),
                _SettingsTile(
                  icon: LucideIcons.listChecks,
                  title: 'Evaluation terms',
                  subtitle: 'Customize progress-report term options',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const EvaluationTermsScreen()),
                    );
                  },
                ),
                if (isItAdmin) ...[
                  const SizedBox(height: AbmTokens.s8),
                  _SettingsTile(
                    icon: LucideIcons.database,
                    title: 'Data backup',
                    subtitle: 'Export all data as JSON · automatic monthly',
                    onTap: () => context.push(RouteNames.dataBackup),
                  ),
                ],
                const SizedBox(height: AbmTokens.s24),
              ],
              const AbmSectionHeader(title: 'App settings'),
              const SizedBox(height: AbmTokens.s12),
              _SettingsTile(
                icon: LucideIcons.bell,
                title: 'Notifications',
                subtitle: 'View your inbox and send notices',
                onTap: () => context.push(RouteNames.notifications),
              ),
              const SizedBox(height: AbmTokens.s8),
              _SettingsTile(
                icon: LucideIcons.lock,
                title: 'Change password & security',
                subtitle: 'Update your login password and username',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const ProfileSettingsScreen()),
                  );
                },
              ),
              const SizedBox(height: AbmTokens.s8),
              _SettingsTile(
                icon: LucideIcons.bug,
                title: 'Report a bug',
                subtitle: 'Tell the IT team about an issue',
                onTap: () => showBugReportDialog(context, ref),
              ),
              const SizedBox(height: AbmTokens.s8),
              _SettingsTile(
                icon: LucideIcons.helpCircle,
                title: 'Help & support',
                subtitle: 'Get help or contact support',
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Help & support'),
                    content: const Text(
                      'Need help using the app?\n\n'
                      '• For account or password issues, contact your madrasa office.\n'
                      '• Found a problem? Use "Report a Bug" to notify the IT team directly.\n'
                      '• For anything else, reach out to your administrator.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          showBugReportDialog(context, ref);
                        },
                        child: const Text('Report a Bug'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AbmTokens.s24),
              AbmButton(
                label: 'Log out',
                icon: LucideIcons.logOut,
                danger: true,
                expand: true,
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    barrierDismissible: true,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AbmTokens.r20)),
                      contentPadding: EdgeInsets.zero,
                      content: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: const BoxDecoration(
                                color: AbmTokens.dangerSoft,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(LucideIcons.logOut,
                                  color: AbmTokens.danger, size: 26),
                            ),
                            const SizedBox(height: AbmTokens.s16),
                            Text('Log out', style: AbmType.title),
                            const SizedBox(height: AbmTokens.s8),
                            Text(
                              'Are you sure you want to log out? You will need to sign in again to continue.',
                              textAlign: TextAlign.center,
                              style: AbmType.secondary,
                            ),
                            const SizedBox(height: AbmTokens.s24),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(AbmTokens.r12),
                                      ),
                                    ),
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                const SizedBox(width: AbmTokens.s12),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AbmTokens.danger,
                                      foregroundColor: AbmTokens.onBrand,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(AbmTokens.r12),
                                      ),
                                      elevation: 0,
                                    ),
                                    child: const Text('Log out'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                  if (confirmed == true) {
                    await ref.read(authControllerProvider.notifier).logout();
                  }
                },
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => AbmError(message: friendlyErrorMessage(err)),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final UserModel user;
  const _ProfileSection({required this.user});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          AbmAvatar(name: user.username, photoUrl: user.photoUrl, radius: 30),
          const SizedBox(width: AbmTokens.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.username, style: AbmType.section),
                const SizedBox(height: AbmTokens.s4),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AbmTokens.s8, vertical: 2),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Text(
                    user.role.toUpperCase(),
                    style: AbmType.tiny.copyWith(
                        color: AbmTokens.brand, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      borderRadius: AbmTokens.br12,
      semanticLabel: title,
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
              decoration: const BoxDecoration(
                color: AbmTokens.brandSoft,
                borderRadius: AbmTokens.br8,
              ),
              child: Icon(icon, color: AbmTokens.brand, size: 20),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AbmType.name),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AbmType.secondary),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight,
                color: AbmTokens.muted, size: 20),
          ],
        ),
      ),
    );
  }
}

class ProfileSettingsScreen extends ConsumerStatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  ConsumerState<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends ConsumerState<ProfileSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).value;
    if (user != null) {
      _usernameController.text = user.username;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final dio = ref.read(dioProvider);
    try {
      final payload = <String, dynamic>{
        'username': _usernameController.text,
      };
      if (_passwordController.text.isNotEmpty) {
        payload['password'] = _passwordController.text;
      }

      await dio.put('/auth/profile', data: payload);

      ref.invalidate(authControllerProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully!'),
            backgroundColor: AbmTokens.success,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed. ${friendlyErrorMessage(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _dec(String label, {String? hint, Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AbmTokens.fill,
        suffixIcon: suffix,
        border: OutlineInputBorder(
            borderRadius: AbmTokens.br12,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br12,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br12,
            borderSide: const BorderSide(color: AbmTokens.brand)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(
          title: 'Change password & security', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AbmTokens.s16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AbmSectionHeader(title: 'Update credentials'),
              const SizedBox(height: AbmTokens.s16),
              TextFormField(
                controller: _usernameController,
                decoration: _dec('Username'),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Username required' : null,
              ),
              const SizedBox(height: AbmTokens.s16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: _dec(
                  'New password',
                  hint: 'Leave blank to keep current (min 6 chars)',
                  suffix: IconButton(
                    icon: Icon(
                        _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                        size: 20),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (val) {
                  if (val != null && val.isNotEmpty && val.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AbmTokens.s16),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscurePassword,
                decoration: _dec('Confirm new password',
                    hint: 'Re-enter new password'),
                validator: (val) {
                  if (_passwordController.text.isNotEmpty &&
                      val != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AbmTokens.s24),
              AbmButton(
                label: _isSaving ? 'Saving…' : 'Save changes',
                expand: true,
                onPressed: _isSaving ? null : _saveProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
