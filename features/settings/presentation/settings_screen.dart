import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:abm_madrasa/features/user_admin/presentation/user_management_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/attendance_cutoff_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/evaluation_terms_screen.dart';
import 'package:abm_madrasa/features/settings/presentation/attendance_geofence_screen.dart';
import 'package:abm_madrasa/features/notifications/presentation/bug_report.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/shared/widgets/abm_button.dart';
import 'package:go_router/go_router.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final typography = context.typography;
    final userAsync = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          AbmGradientHeader(title: 'Settings', leading: const SizedBox(width: 40)),
          Expanded(
            child: userAsync.when(
        data: (user) {
          if (user == null) return const Center(child: Text('User not found'));

          final isAdmin = user.role == AppRoles.itAdmin ||
              user.role == AppRoles.superAdmin ||
              user.role == AppRoles.headMaster ||
              user.role == AppRoles.principal;
          final isItAdmin = user.role == AppRoles.itAdmin || user.role == AppRoles.superAdmin;

          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              _ProfileSection(user: user),
              const Gap(32),
              if (isAdmin) ...[
                Text('User Administration', style: typography.h4.copyWith(color: colors.textPrimary)),
                const Gap(16),
                _SettingsTile(
                  icon: Icons.person_add_outlined,
                  title: 'Role Assignment',
                  subtitle: 'Manage user roles and permissions',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const UserManagementScreen()),
                    );
                  },
                ),
                const Gap(12),
                _SettingsTile(
                  icon: Icons.admin_panel_settings_outlined,
                  title: 'Module Permissions',
                  subtitle: 'Configure module access per role',
                  onTap: () => context.push(RouteNames.permissions),
                ),
                const Gap(12),
                _SettingsTile(
                  icon: Icons.timer_outlined,
                  title: 'Attendance Cut-off Times',
                  subtitle: 'Auto-absent time per shift & weekday',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const AttendanceCutoffScreen()),
                    );
                  },
                ),
                const Gap(12),
                _SettingsTile(
                  icon: Icons.location_on_outlined,
                  title: 'Attendance Location',
                  subtitle: 'Restrict check-in to the madrasa premises',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const AttendanceGeofenceScreen()),
                    );
                  },
                ),
                const Gap(12),
                _SettingsTile(
                  icon: Icons.checklist_outlined,
                  title: 'Evaluation Terms',
                  subtitle: 'Customize progress-report term options',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => const EvaluationTermsScreen()),
                    );
                  },
                ),
                if (isItAdmin) ...[
                  const Gap(12),
                  _SettingsTile(
                    icon: Icons.backup_outlined,
                    title: 'Data Backup',
                    subtitle: 'Export all data as JSON · automatic monthly',
                    onTap: () => context.push(RouteNames.dataBackup),
                  ),
                ],
                const Gap(32),
              ],
              Text('App Settings', style: typography.h4.copyWith(color: colors.textPrimary)),
              const Gap(16),
              _SettingsTile(
                icon: Icons.notifications_none_outlined,
                title: 'Notifications',
                subtitle: 'View your inbox and send notices',
                onTap: () => context.push(RouteNames.notifications),
              ),
              const Gap(12),
              _SettingsTile(
                icon: Icons.security_outlined,
                title: 'Change Password & Security',
                subtitle: 'Update your login password and username',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (context) => const ProfileSettingsScreen()),
                  );
                },
              ),
              const Gap(12),
              _SettingsTile(
                icon: Icons.bug_report_outlined,
                title: 'Report a Bug',
                subtitle: 'Tell the IT team about an issue',
                onTap: () => showBugReportDialog(context, ref),
              ),
              const Gap(12),
              _SettingsTile(
                icon: Icons.help_outline,
                title: 'Help & Support',
                subtitle: 'Get help or contact support',
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Help & Support'),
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
              const Gap(32),
              ElevatedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    barrierDismissible: true,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      contentPadding: EdgeInsets.zero,
                      content: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.logout_rounded, color: Colors.red, size: 28),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Logout',
                              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Are you sure you want to logout? You will need to sign in again to continue.',
                              textAlign: TextAlign.center,
                              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    child: const Text('Cancel'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 0,
                                    ),
                                    child: const Text('Logout'),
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
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Logout'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.red.withValues(alpha: 0.1),
                  foregroundColor: colors.red,
                  elevation: 0,
                ),
              ),
            ],
          );
        },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text(friendlyErrorMessage(err))),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final UserModel user;
  const _ProfileSection({required this.user});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.primary.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 35,
            backgroundColor: colors.primary.withValues(alpha: 0.1),
            backgroundImage: user.photoUrl != null ? NetworkImage(user.photoUrl!) : null,
            child: user.photoUrl == null 
              ? Icon(Icons.person, size: 35, color: colors.primary)
              : null,
          ),
          const Gap(20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.username, style: typography.h4.copyWith(color: colors.textPrimary)),
                const Gap(4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    user.role.toUpperCase(),
                    style: typography.caption.copyWith(color: colors.primary, fontWeight: FontWeight.bold),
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
    final colors = context.colors;
    final typography = context.typography;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.primary.withValues(alpha: 0.05)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: colors.primary),
            ),
            const Gap(16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: typography.bodySemiBold.copyWith(color: colors.textPrimary)),
                  Text(subtitle, style: typography.bodySmall.copyWith(color: colors.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colors.textSecondary),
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
            backgroundColor: Colors.green,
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text('Change Password & Security', style: typography.h3.copyWith(color: colors.primary)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Update Credentials', style: typography.h4),
              const Gap(16),
              TextFormField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'Username',
                  filled: true,
                  fillColor: colors.cardBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                validator: (val) => val == null || val.isEmpty ? 'Username required' : null,
              ),
              const Gap(16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'New Password',
                  hintText: 'Leave blank to keep current (min 6 chars)',
                  filled: true,
                  fillColor: colors.cardBackground,
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                validator: (val) {
                  if (val != null && val.isNotEmpty && val.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const Gap(16),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Confirm New Password',
                  hintText: 'Re-enter new password',
                  filled: true,
                  fillColor: colors.cardBackground,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                validator: (val) {
                  if (_passwordController.text.isNotEmpty && val != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
              const Gap(32),
              ABMButton(
                text: 'Save Changes',
                isLoading: _isSaving,
                onPressed: _isSaving ? null : _saveProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
