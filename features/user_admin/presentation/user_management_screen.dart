import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/user_admin/domain/admin_user_model.dart';
import 'package:abm_madrasa/features/user_admin/presentation/admin_controller.dart';
import 'package:abm_madrasa/features/user_admin/data/admin_service.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:lucide_icons/lucide_icons.dart';

class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final typography = context.typography;
    final usersState = ref.watch(adminControllerProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text('Role Assignment', style: typography.h3.copyWith(color: colors.primary)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showUserDialog(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Add User'),
        backgroundColor: colors.primary,
        foregroundColor: colors.white,
      ),
      body: usersState.when(
        data: (users) {
          if (users.isEmpty) {
            return const Center(child: Text('No users found.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: users.length,
            separatorBuilder: (_, _) => const Gap(16),
            itemBuilder: (context, index) {
              final user = users[index];
              return _UserTile(user: user);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(friendlyErrorMessage(error), style: TextStyle(color: colors.red))),
      ),
    );
  }

  void _showUserDialog(BuildContext context, WidgetRef ref, [AdminUser? existingUser]) {
    showDialog(
      context: context,
      builder: (context) => _UserDialog(existingUser: existingUser),
    );
  }
}

class _UserTile extends ConsumerWidget {
  final AdminUser user;
  const _UserTile({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final typography = context.typography;

    final institutesAsync = ref.watch(instituteListProvider);
    String instituteName = '';
    if (institutesAsync.hasValue) {
      final inst = institutesAsync.value!.firstWhere(
        (i) => i.id == user.instituteId,
        orElse: () => const Institute(id: '', name: '', location: ''),
      );
      if (inst.name.isNotEmpty) {
        instituteName = inst.name;
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primary.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: colors.primary.withValues(alpha: 0.1),
            child: Icon(Icons.person, color: colors.primary),
          ),
          const Gap(16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.username, style: typography.bodySemiBold.copyWith(color: colors.textPrimary)),
                const Gap(4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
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
                    if (instituteName.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.textSecondary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          instituteName,
                          style: typography.caption.copyWith(color: colors.textSecondary, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(LucideIcons.keyRound, color: Colors.orange.shade700, size: 18),
            tooltip: 'Change / Reset Password',
            onPressed: () => _showResetPasswordDialog(context, ref),
          ),
          IconButton(
            icon: Icon(Icons.edit_outlined, color: colors.primary),
            tooltip: 'Edit User & Role',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => _UserDialog(existingUser: user),
              );
            },
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, color: colors.red),
            tooltip: 'Delete User',
            onPressed: () => _confirmDelete(context, ref),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetPasswordDialog(BuildContext context, WidgetRef ref) async {
    final pwdCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final newPwd = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(LucideIcons.keyRound, size: 18),
            const Gap(8),
            Expanded(child: Text('Change Password · ${user.username}', overflow: TextOverflow.ellipsis)),
          ],
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New Password', border: OutlineInputBorder(), isDense: true),
                validator: (v) => (v == null || v.length < 6) ? 'Minimum 6 characters' : null,
              ),
              const Gap(12),
              TextFormField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm Password', border: OutlineInputBorder(), isDense: true),
                validator: (v) => v != pwdCtrl.text ? 'Passwords do not match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, pwdCtrl.text);
            },
            child: const Text('Update Password'),
          ),
        ],
      ),
    );
    pwdCtrl.dispose();
    confirmCtrl.dispose();
    if (newPwd == null || newPwd.isEmpty) return;
    try {
      await ref.read(adminControllerProvider.notifier).updateUser(id: user.id, password: newPwd);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Password updated for ${user.username}')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete User'),
        content: Text('Are you sure you want to delete ${user.username}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(adminControllerProvider.notifier).deleteUser(user.id).catchError((e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                }
              });
            },
            style: TextButton.styleFrom(foregroundColor: context.colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _UserDialog extends ConsumerStatefulWidget {
  final AdminUser? existingUser;

  const _UserDialog({this.existingUser});

  @override
  ConsumerState<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends ConsumerState<_UserDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _usernameController;
  late TextEditingController _passwordController;
  late TextEditingController _salaryController;
  String _selectedRole = AppRoles.staff;
  String? _selectedInstituteId;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _usernameController = TextEditingController(text: widget.existingUser?.username ?? '');
    _passwordController = TextEditingController();
    _salaryController = TextEditingController();
    if (widget.existingUser != null) {
      _selectedRole = widget.existingUser!.role;
      _selectedInstituteId = widget.existingUser!.instituteId;
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _salaryController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final roleStr = _selectedRole;
      final authState = ref.read(authControllerProvider);
      final currentUser = authState.value;
      final isITAdmin = currentUser?.role == AppRoles.itAdmin || currentUser?.role == AppRoles.superAdmin;
      final isGlobalRole = roleStr == AppRoles.itAdmin || roleStr == AppRoles.superAdmin;
      // Salary only applies to non-teaching payable staff (teachers use the
      // Teachers screen). Null when blank → leaves any existing salary unchanged.
      final salary = roleStr == AppRoles.teacher ? null : num.tryParse(_salaryController.text.trim());

      if (widget.existingUser == null) {
        await ref.read(adminControllerProvider.notifier).createUser(
          username: _usernameController.text,
          password: _passwordController.text,
          role: roleStr,
          instituteId: (isITAdmin && !isGlobalRole) ? _selectedInstituteId : null,
          monthlySalary: salary,
        );
      } else {
        await ref.read(adminControllerProvider.notifier).updateUser(
          id: widget.existingUser!.id,
          username: _usernameController.text,
          password: _passwordController.text.isNotEmpty ? _passwordController.text : null,
          role: roleStr,
          instituteId: (isITAdmin && !isGlobalRole) ? _selectedInstituteId : null,
          monthlySalary: salary,
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showCreateRoleDialog() async {
    final controller = TextEditingController();
    const presets = ['Office Admin', 'Organisation Bearer', 'Accountant', 'Coordinator'];
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Custom Role'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Role Name',
                hintText: 'e.g. Office Admin, Organisation Bearer',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              autofocus: true,
            ),
            const Gap(10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in presets)
                  ActionChip(
                    label: Text(p, style: const TextStyle(fontSize: 11)),
                    onPressed: () => controller.text = p,
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name != null && name.isNotEmpty) {
      setState(() => _isLoading = true);
      try {
        await ref.read(adminServiceProvider).createRole(name);
        ref.invalidate(rolesProvider);
        if (!mounted) return;
        setState(() {
          _selectedRole = name;
        });
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else {
      // Revert if cancelled and "Add Custom..." was somehow selected, though it shouldn't be the assigned value.
      setState(() {
         // Reset to previously selected or default
         if (!AppRoles.coreRoles.contains(_selectedRole)) {
             _selectedRole = AppRoles.staff;
         }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isEdit = widget.existingUser != null;
    
    // Fetch logged in user and institutes
    final authState = ref.watch(authControllerProvider);
    final currentUser = authState.value;
    final isITAdmin = currentUser?.role == AppRoles.itAdmin || currentUser?.role == AppRoles.superAdmin;
    final institutesAsync = ref.watch(instituteListProvider);

    // Fetch dynamic roles
    final rolesAsync = ref.watch(rolesProvider);
    List<String> availableRoles = [...AppRoles.coreRoles];
    if (rolesAsync.hasValue) {
      for (final r in rolesAsync.value!) {
        if (!availableRoles.contains(r)) availableRoles.add(r);
      }
    }
    
    // Ensure selected role is in the list (e.g. if a user has a custom role that isn't fetched yet)
    if (!availableRoles.contains(_selectedRole) && _selectedRole != '+ Add New Role...') {
      availableRoles.add(_selectedRole);
    }

    return AlertDialog(
      title: Text(isEdit ? 'Edit User' : 'Add User'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'Username',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              if (isITAdmin) ...[
                const Gap(16),
                if (_selectedRole == AppRoles.superAdmin || _selectedRole == AppRoles.itAdmin)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.globe, size: 20, color: colors.primary),
                        const SizedBox(width: 12),
                        Text(
                          'Global Access (All Institutes)',
                          style: TextStyle(fontWeight: FontWeight.w600, color: colors.primary),
                        ),
                      ],
                    ),
                  )
                else
                  institutesAsync.when(
                    data: (institutes) {
                      if (institutes.isEmpty) return const SizedBox.shrink();
                      final effectiveValue = (_selectedInstituteId != null && institutes.any((i) => i.id == _selectedInstituteId))
                          ? _selectedInstituteId
                          : (institutes.isNotEmpty ? institutes.first.id : null);
                      if (effectiveValue != _selectedInstituteId && effectiveValue != null) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) setState(() => _selectedInstituteId = effectiveValue);
                        });
                      }

                      return DropdownButtonFormField<String>(
                        value: effectiveValue,
                        decoration: InputDecoration(
                          labelText: 'Institute',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        items: institutes.map((inst) {
                          return DropdownMenuItem(
                            value: inst.id,
                            child: Text(inst.name),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _selectedInstituteId = val);
                          }
                        },
                      );
                    },
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (_, _) => const Text('Error loading institutes'),
                  ),
              ],
              const Gap(16),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                decoration: InputDecoration(
                  labelText: 'Role',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: [
                  ...availableRoles.map((role) {
                    return DropdownMenuItem(
                      value: role,
                      child: Text(role.toUpperCase()),
                    );
                  }),
                  const DropdownMenuItem(
                    value: '+ Add New Role...',
                    child: Text('+ Add New Role...', style: TextStyle(color: Colors.blue)),
                  ),
                ],
                onChanged: (val) {
                  if (val == '+ Add New Role...') {
                    _showCreateRoleDialog();
                  } else if (val != null) {
                    setState(() => _selectedRole = val);
                  }
                },
              ),
              const Gap(16),
              TextFormField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: isEdit ? 'New Password (Optional)' : 'Password',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                obscureText: true,
                validator: (v) {
                  if (!isEdit && (v == null || v.isEmpty)) return 'Required';
                  if (v != null && v.isNotEmpty && v.length < 6) return 'Minimum 6 characters';
                  return null;
                },
              ),
              // Monthly salary — for non-teaching payable staff (Head Master,
              // Principal, Treasurer, Staff…). Teachers set salary on the
              // Teachers screen. Adding a salary here makes the user appear in
              // Payroll with their self check-in attendance.
              if (_selectedRole != AppRoles.teacher && _selectedRole != '+ Add New Role...') ...[
                const Gap(16),
                TextFormField(
                  controller: _salaryController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Monthly Salary (SAR) — optional',
                    hintText: isEdit ? 'Leave blank to keep unchanged' : 'e.g. 6000',
                    prefixText: 'SAR ',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
              if (rolesAsync.isLoading) const Padding(
                padding: EdgeInsets.only(top: 8.0),
                child: LinearProgressIndicator(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primary,
            foregroundColor: colors.white,
          ),
          child: _isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
        ),
      ],
    );
  }
}
