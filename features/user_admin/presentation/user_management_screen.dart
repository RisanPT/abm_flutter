import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/user_admin/data/admin_service.dart';
import 'package:abm_madrasa/features/user_admin/domain/admin_user_model.dart';
import 'package:abm_madrasa/features/user_admin/presentation/admin_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersState = ref.watch(adminControllerProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Role Assignment',
        showBack: true,
        actions: [
          AbmIconButton(
            icon: LucideIcons.userPlus,
            tooltip: 'Add User',
            onTap: () => _showUserDialog(context, ref),
          ),
        ],
      ),
      body: usersState.when(
        data: (users) {
          if (users.isEmpty) {
            return AbmEmpty(
              icon: LucideIcons.users,
              title: 'No users yet',
              message: 'Add a user to assign roles and access.',
              actionLabel: 'Add User',
              onAction: () => _showUserDialog(context, ref),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(AbmTokens.s16),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
            itemBuilder: (context, index) => _UserTile(user: users[index]),
          );
        },
        loading: () => const AbmListSkeleton(),
        error: (error, _) => AbmError(
          message: friendlyErrorMessage(error),
          onRetry: () => ref.invalidate(adminControllerProvider),
        ),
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
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          AbmAvatar(name: user.username, radius: 20),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.username, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: AbmTokens.s4),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s4,
                  children: [
                    AbmStatusPill(label: user.role.toUpperCase(), color: AbmTokens.brand),
                    if (instituteName.isNotEmpty)
                      AbmStatusPill(label: instituteName, color: AbmTokens.muted),
                  ],
                ),
              ],
            ),
          ),
          AbmIconButton(
            icon: LucideIcons.moreVertical,
            tooltip: 'User actions',
            onTap: () => _openActions(context, ref),
          ),
        ],
      ),
    );
  }

  void _openActions(BuildContext context, WidgetRef ref) {
    showAbmSheet(
      context,
      title: user.username,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AbmListRow(
            leading: const Icon(LucideIcons.keyRound, size: 22, color: AbmTokens.ink),
            title: 'Change / reset password',
            onTap: () {
              Navigator.pop(context);
              _showResetPasswordDialog(context, ref);
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.pencil, size: 22, color: AbmTokens.ink),
            title: 'Edit user & role',
            onTap: () {
              Navigator.pop(context);
              showDialog(
                context: context,
                builder: (context) => _UserDialog(existingUser: user),
              );
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.trash2, size: 22, color: AbmTokens.danger),
            title: 'Delete user',
            onTap: () {
              Navigator.pop(context);
              _confirmDelete(context, ref);
            },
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
            const SizedBox(width: AbmTokens.s8),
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
              const SizedBox(height: AbmTokens.s12),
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
            style: TextButton.styleFrom(foregroundColor: AbmTokens.danger),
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

  // Token-styled input decoration shared by every field in this dialog.
  InputDecoration _dec(String label, {String? hint, String? prefixText}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefixText,
        filled: true,
        fillColor: AbmTokens.fill,
        border: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.brand)),
      );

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
            const SizedBox(height: AbmTokens.s12),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: [
                for (final p in presets)
                  ActionChip(
                    label: Text(p, style: AbmType.tiny),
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
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      title: Text(isEdit ? 'Edit User' : 'Add User', style: AbmType.section),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _usernameController,
                decoration: _dec('Username'),
                validator: (v) => v!.isEmpty ? 'Required' : null,
              ),
              if (isITAdmin) ...[
                const SizedBox(height: AbmTokens.s16),
                if (_selectedRole == AppRoles.superAdmin || _selectedRole == AppRoles.itAdmin)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
                    decoration: BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: BorderRadius.circular(AbmTokens.r12),
                      border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.globe, size: 20, color: AbmTokens.brand),
                        const SizedBox(width: AbmTokens.s12),
                        Text(
                          'Global Access (All Institutes)',
                          style: AbmType.name.copyWith(color: AbmTokens.brand),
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
                        decoration: _dec('Institute'),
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
                    loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
                    error: (_, _) => Text('Error loading institutes', style: AbmType.secondary),
                  ),
              ],
              const SizedBox(height: AbmTokens.s16),
              DropdownButtonFormField<String>(
                initialValue: _selectedRole,
                isExpanded: true,
                decoration: _dec('Role'),
                items: [
                  ...availableRoles.map((role) {
                    return DropdownMenuItem(
                      value: role,
                      child: Text(role.toUpperCase(), overflow: TextOverflow.ellipsis),
                    );
                  }),
                  DropdownMenuItem(
                    value: '+ Add New Role...',
                    child: Text('+ Add New Role...', style: AbmType.body.copyWith(color: AbmTokens.brand)),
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
              const SizedBox(height: AbmTokens.s16),
              TextFormField(
                controller: _passwordController,
                decoration: _dec(isEdit ? 'New Password (Optional)' : 'Password'),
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
                const SizedBox(height: AbmTokens.s16),
                TextFormField(
                  controller: _salaryController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: _dec(
                    'Monthly Salary (SAR) — optional',
                    hint: isEdit ? 'Leave blank to keep unchanged' : 'e.g. 6000',
                    prefixText: 'SAR ',
                  ),
                ),
              ],
              if (rolesAsync.isLoading)
                const Padding(
                  padding: EdgeInsets.only(top: AbmTokens.s8),
                  child: LinearProgressIndicator(color: AbmTokens.brand),
                ),
            ],
          ),
        ),
      ),
      actions: [
        AbmButton(
          label: 'Cancel',
          kind: AbmButtonKind.text,
          onPressed: _isLoading ? null : () => Navigator.pop(context),
        ),
        AbmButton(
          label: _isLoading ? 'Saving…' : 'Save',
          onPressed: _isLoading ? null : _submit,
        ),
      ],
    );
  }
}
