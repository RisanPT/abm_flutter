import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/settings/domain/permission_model.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/user_admin/data/admin_service.dart';
import 'package:abm_madrasa/features/user_admin/presentation/admin_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

// Friendly labels + grouping for every module toggle.
const Map<AppModule, (String, IconData)> _moduleMeta = {
  AppModule.dashboard: ('Dashboard', LucideIcons.layoutDashboard),
  AppModule.students: ('Students', LucideIcons.users),
  AppModule.classrooms: ('Classrooms', LucideIcons.layers),
  AppModule.attendance: ('Attendance', LucideIcons.clipboardCheck),
  AppModule.timetable: ('Timetable', LucideIcons.calendarDays),
  AppModule.progressReports: ('Progress Reports', LucideIcons.fileBarChart),
  AppModule.teacherCheckIn: ('Staff Check-in', LucideIcons.userCheck),
  AppModule.homework: ('Homework', LucideIcons.bookMarked),
  AppModule.hifz: ('Hifz Tracker', LucideIcons.bookOpen),
  AppModule.exams: ('Exams & Results', LucideIcons.award),
  AppModule.studentLeave: ('Student Leave', LucideIcons.calendarOff),
  AppModule.studyMaterials: ('Study Materials', LucideIcons.folderOpen),
  AppModule.accounts: ('Accounts', LucideIcons.banknote),
  AppModule.outstandingDues: ('Outstanding Dues', LucideIcons.alertCircle),
  AppModule.incomeEntry: ('Income Entry', LucideIcons.trendingUp),
  AppModule.feeSetup: ('Fee Setup', LucideIcons.receipt),
  AppModule.expenditure: ('Expenditure', LucideIcons.wallet),
  AppModule.finance: ('Finance', LucideIcons.lineChart),
  AppModule.teachers: ('Teachers', LucideIcons.graduationCap),
  AppModule.transport: ('Transport', LucideIcons.bus),
  AppModule.administration: ('Administration', LucideIcons.settings2),
  AppModule.settings: ('Settings', LucideIcons.settings),
  AppModule.institutes: ('Institutes', LucideIcons.building2),
  AppModule.websiteManagement: ('Website', LucideIcons.globe),
};

const List<(String, List<AppModule>)> _groups = [
  ('Academics', [
    AppModule.dashboard, AppModule.students, AppModule.classrooms,
    AppModule.attendance, AppModule.timetable, AppModule.progressReports, AppModule.teacherCheckIn,
  ]),
  ('Student features', [
    AppModule.homework, AppModule.hifz, AppModule.exams,
    AppModule.studentLeave, AppModule.studyMaterials,
  ]),
  ('Finance', [
    AppModule.accounts, AppModule.outstandingDues, AppModule.incomeEntry,
    AppModule.feeSetup, AppModule.expenditure, AppModule.finance,
  ]),
  ('People & Admin', [
    AppModule.teachers, AppModule.transport, AppModule.administration,
    AppModule.settings, AppModule.institutes, AppModule.websiteManagement,
  ]),
];

class RolePermissionsScreen extends ConsumerStatefulWidget {
  const RolePermissionsScreen({super.key});
  @override
  ConsumerState<RolePermissionsScreen> createState() => _RolePermissionsScreenState();
}

class _RolePermissionsScreenState extends ConsumerState<RolePermissionsScreen> {
  // Base editable roles; custom roles fetched dynamically from /api/roles and
  // saved RolePermission rows are appended cleanly.
  static const _baseRoles = [
    AppRoles.principal,
    AppRoles.headMaster,
    AppRoles.teacher,
    AppRoles.treasurer,
    AppRoles.staff,
    AppRoles.student,
  ];
  String _role = AppRoles.headMaster;

  Future<void> _createCustomRole() async {
    final ctrl = TextEditingController();
    const presets = ['Office Admin', 'Organisation Bearer', 'Accountant', 'Coordinator'];
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Role'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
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
                    onPressed: () => ctrl.text = p,
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref.read(adminServiceProvider).createRole(name);
      ref.invalidate(rolesProvider);
      ref.invalidate(permissionControllerProvider);
      if (mounted) setState(() => _role = created);
      messenger.showSnackBar(SnackBar(content: Text('Role "$created" created — choose its modules below.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Set<String> _permsFor(List<PermissionModel> all, String role) {
    final match = all.where((p) => p.role == role);
    if (match.isNotEmpty) return match.first.permissions.toSet();
    return (kDefaultRolePermissions[role] ?? const <String>{}).toSet();
  }

  Future<void> _toggle(String role, AppModule m, bool on, Set<String> current) async {
    final next = Set<String>.from(current);
    if (on) {
      next.add(m.name);
    } else {
      next.remove(m.name);
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(permissionControllerProvider.notifier).updatePermissions(role, next.toList());
      messenger.showSnackBar(const SnackBar(content: Text('Access updated.'), duration: Duration(milliseconds: 800)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(permissionControllerProvider);
    final isStudent = _role == AppRoles.student;

    // For the Student role only show the toggles admins are meant to control.
    final groups = isStudent
        ? [('Student features', kStudentControllableModules)]
        : _groups;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(
        title: 'Role Permissions',
        subtitle: 'Control what each role can access',
        showBack: true,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
        error: (e, _) => AbmError(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(permissionControllerProvider),
        ),
        data: (permissions) {
          final dynamicRoles = ref.watch(rolesProvider).value ?? const <String>[];
          final roles = <String>[..._baseRoles];
          for (final r in [
            ...dynamicRoles,
            ...permissions.map((p) => p.role),
          ]) {
            if (r == AppRoles.itAdmin || r == AppRoles.superAdmin || r == 'Parent') continue;
            if (!roles.contains(r)) roles.add(r);
          }
          if (!roles.contains(_role)) roles.add(_role);

          final current = _permsFor(permissions, _role);
          final allForRole = groups.expand((g) => g.$2).toList();
          final enabledCount = allForRole.where((m) => current.contains(m.name)).length;

          return CustomScrollView(
            slivers: [
              // Role selector.
              SliverToBoxAdapter(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                      AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s4),
                  child: Row(
                    children: [
                      for (final r in roles) ...[
                        AbmChip(
                          label: r,
                          selected: r == _role,
                          onTap: () => setState(() => _role = r),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                      ],
                      AbmPressable(
                        onTap: _createCustomRole,
                        semanticLabel: 'New Role',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brandSoft,
                            borderRadius: AbmTokens.brFull,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.plus, size: 14, color: AbmTokens.brand),
                              const SizedBox(width: AbmTokens.s4),
                              Text('New Role',
                                  style: AbmType.tiny.copyWith(
                                      color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Summary + hint.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s4),
                  child: Row(
                    children: [
                      Icon(isStudent ? LucideIcons.userCog : LucideIcons.shieldCheck,
                          size: 16, color: AbmTokens.muted),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: Text(
                          isStudent
                              ? 'Features students see in their portal · $enabledCount of ${allForRole.length} on'
                              : '$_role · $enabledCount of ${allForRole.length} modules enabled',
                          style: AbmType.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                    AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s32),
                sliver: SliverList.list(
                  children: [
                    for (final g in groups) ...[
                      _GroupCard(
                        title: g.$1,
                        modules: g.$2,
                        enabled: current,
                        onToggle: (m, on) => _toggle(_role, m, on, current),
                      ),
                      const SizedBox(height: AbmTokens.s12),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.title, required this.modules, required this.enabled, required this.onToggle});
  final String title;
  final List<AppModule> modules;
  final Set<String> enabled;
  final void Function(AppModule, bool) onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      padding: const EdgeInsets.fromLTRB(
          AbmTokens.s16, AbmTokens.s12, AbmTokens.s8, AbmTokens.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: AbmTokens.s8, bottom: AbmTokens.s4),
            child: Text(title, style: AbmType.name.copyWith(color: AbmTokens.brand)),
          ),
          for (final m in modules) _row(m),
        ],
      ),
    );
  }

  Widget _row(AppModule m) {
    final meta = _moduleMeta[m] ?? (m.name, LucideIcons.square);
    final on = enabled.contains(m.name);
    return SwitchListTile(
      contentPadding: const EdgeInsets.only(right: AbmTokens.s4),
      dense: true,
      activeThumbColor: AbmTokens.brand,
      secondary: Container(
        width: 34, height: 34,
        decoration: BoxDecoration(
          color: (on ? AbmTokens.brand : AbmTokens.muted).withValues(alpha: 0.12),
          borderRadius: AbmTokens.br8,
        ),
        child: Icon(meta.$2, size: 18, color: on ? AbmTokens.brand : AbmTokens.muted),
      ),
      title: Text(meta.$1, style: AbmType.body),
      value: on,
      onChanged: (v) => onToggle(m, v),
    );
  }
}
