import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

class InstituteManagementScreen extends ConsumerStatefulWidget {
  const InstituteManagementScreen({super.key});

  @override
  ConsumerState<InstituteManagementScreen> createState() => _InstituteManagementScreenState();
}

class _InstituteManagementScreenState extends ConsumerState<InstituteManagementScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final institutesAsync = ref.watch(instituteListProvider);
    final activeInstitute = ref.watch(selectedInstituteProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Institute Management',
        subtitle: 'Manage madrasa branches, campuses, and locations',
        showBack: true,
        actions: [
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh Institutes',
            onTap: () => ref.invalidate(instituteListProvider),
          ),
          AbmIconButton(
            icon: LucideIcons.plus,
            tooltip: 'Add Institute',
            onTap: () => showInstituteFormDialog(context, ref),
          ),
        ],
      ),
      body: institutesAsync.when(
        data: (institutes) {
          final filtered = institutes.where((i) {
            if (_searchQuery.isEmpty) return true;
            final q = _searchQuery.toLowerCase();
            return i.name.toLowerCase().contains(q) ||
                i.location.toLowerCase().contains(q) ||
                (i.address ?? '').toLowerCase().contains(q) ||
                (i.contactNumber ?? '').toLowerCase().contains(q) ||
                (i.email ?? '').toLowerCase().contains(q);
          }).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s32),
            children: [
              // Search bar
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                style: AbmType.body,
                decoration: InputDecoration(
                  hintText: 'Search branches by name, location, or contact...',
                  hintStyle: AbmType.secondary,
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          tooltip: 'Clear search',
                          onPressed: () => setState(() => _searchQuery = ''),
                        )
                      : null,
                  filled: true,
                  fillColor: AbmTokens.fill,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                  border: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
                  enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
                  focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.brand)),
                ),
              ),
              const SizedBox(height: AbmTokens.s16),

              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AbmTokens.s32),
                  child: AbmEmpty(
                    icon: LucideIcons.building2,
                    title: _searchQuery.isNotEmpty ? 'No institutes matching "$_searchQuery"' : 'No Institutes Registered',
                    message: _searchQuery.isNotEmpty
                        ? 'Try adjusting your search terms or register a new campus.'
                        : 'Add an institute to register and configure your first madrasa campus.',
                    actionLabel: _searchQuery.isEmpty ? 'Add Institute' : null,
                    onAction: _searchQuery.isEmpty ? () => showInstituteFormDialog(context, ref) : null,
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AbmTokens.s8),
                  child: Text('Registered Institutes (${filtered.length})', style: AbmType.section),
                ),
                for (final inst in filtered) ...[
                  _InstituteCard(
                    institute: inst,
                    isActive: inst.id == activeInstitute.id,
                    onSelectActive: () {
                      ref.read(selectedInstituteProvider.notifier).setInstitute(inst);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Switched active campus to ${inst.name}')),
                      );
                    },
                    onEdit: () => showInstituteFormDialog(context, ref, institute: inst),
                    onDelete: () => _confirmDelete(context, ref, inst),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                ],
              ],
            ],
          );
        },
        loading: () => const AbmListSkeleton(),
        error: (err, _) => AbmError(
          message: friendlyErrorMessage(err),
          onRetry: () => ref.invalidate(instituteListProvider),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, Institute institute) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmActionDialog(
      context,
      title: 'Deactivate Institute',
      message: 'Are you sure you want to deactivate "${institute.name}"? Active students and data will remain preserved.',
      icon: LucideIcons.trash2,
      confirmLabel: 'Deactivate',
      destructive: true,
    );
    if (!ok) return;

    try {
      await ref.read(instituteListProvider.notifier).deleteInstitute(institute.id);
      messenger.showSnackBar(SnackBar(content: Text('"${institute.name}" has been deactivated.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }
}

// ─── Institute Card Component ────────────────────────────────────────────────

class _InstituteCard extends StatelessWidget {
  const _InstituteCard({
    required this.institute,
    required this.isActive,
    required this.onSelectActive,
    required this.onEdit,
    required this.onDelete,
  });

  final Institute institute;
  final bool isActive;
  final VoidCallback onSelectActive;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(
          color: isActive ? AbmTokens.brand : AbmTokens.hairline,
          width: isActive ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon avatar
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isActive ? AbmTokens.brand : AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(
                  institute.icon,
                  color: isActive ? AbmTokens.onBrand : AbmTokens.brand,
                  size: 22,
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            institute.name,
                            style: AbmType.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: AbmTokens.s8),
                          const AbmStatusPill(
                            label: 'Active Campus',
                            color: AbmTokens.success,
                            icon: LucideIcons.check,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s4),
                    Row(
                      children: [
                        const Icon(LucideIcons.mapPin, size: 12, color: AbmTokens.muted),
                        const SizedBox(width: AbmTokens.s4),
                        Flexible(
                          child: Text(
                            institute.location,
                            style: AbmType.secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (institute.contactNumber != null && institute.contactNumber!.isNotEmpty) ...[
                          const SizedBox(width: AbmTokens.s12),
                          const Icon(LucideIcons.phone, size: 12, color: AbmTokens.muted),
                          const SizedBox(width: AbmTokens.s4),
                          Flexible(
                            child: Text(
                              institute.contactNumber!,
                              style: AbmType.secondary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (institute.address != null && institute.address!.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s8),
            Text(
              'Address: ${institute.address}',
              style: AbmType.secondary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          const SizedBox(height: AbmTokens.s12),
          const AbmHairline(),
          const SizedBox(height: AbmTokens.s8),

          // Action strip
          Row(
            children: [
              if (!isActive)
                AbmButton(
                  label: 'Switch To',
                  kind: AbmButtonKind.secondary,
                  icon: LucideIcons.checkCircle2,
                  onPressed: onSelectActive,
                ),
              const Spacer(),
              AbmIconButton(icon: LucideIcons.pencil, tooltip: 'Edit Institute', onTap: onEdit),
              const SizedBox(width: AbmTokens.s4),
              AbmIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Deactivate Institute',
                onTap: onDelete,
                color: AbmTokens.danger,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Reusable Add/Edit Institute Dialog ───────────────────────────────────────

// Token-styled input decoration shared by every field in the institute form.
InputDecoration _instituteFieldDecoration(String label, {String? hint, IconData? prefixIcon}) => InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: AbmTokens.muted) : null,
      filled: true,
      fillColor: AbmTokens.fill,
      isDense: true,
      border: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
      enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.hairline)),
      focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br12, borderSide: const BorderSide(color: AbmTokens.brand)),
    );

Future<void> showInstituteFormDialog(
  BuildContext context,
  WidgetRef ref, {
  Institute? institute,
}) async {
  final nameController = TextEditingController(text: institute?.name);
  final locationController = TextEditingController(text: institute?.location);
  final addressController = TextEditingController(text: institute?.address);
  final contactController = TextEditingController(text: institute?.contactNumber);
  final emailController = TextEditingController(text: institute?.email);
  String selectedIcon = institute?.iconName ?? 'school';

  final formKey = GlobalKey<FormState>();
  bool isSaving = false;

  final availableIcons = <({IconData icon, String key, String label})>[
    (icon: LucideIcons.school, key: 'school', label: 'School'),
    (icon: LucideIcons.building2, key: 'building', label: 'Campus'),
    (icon: LucideIcons.landmark, key: 'landmark', label: 'Madrasa'),
    (icon: LucideIcons.bookOpen, key: 'book', label: 'Academy'),
    (icon: LucideIcons.globe, key: 'globe', label: 'Online'),
    (icon: LucideIcons.graduationCap, key: 'graduationCap', label: 'College'),
  ];

  await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (context, setDialogState) {
        return AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
          titlePadding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s24, AbmTokens.s24, AbmTokens.s12),
          contentPadding: const EdgeInsets.fromLTRB(AbmTokens.s24, 0, AbmTokens.s24, AbmTokens.s16),
          actionsPadding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s8, AbmTokens.s24, AbmTokens.s16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: const BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(
                  institute == null ? LucideIcons.plus : LucideIcons.pencil,
                  color: AbmTokens.brand,
                  size: 20,
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      institute == null ? 'Add New Institute' : 'Edit Institute',
                      style: AbmType.section,
                    ),
                    Text(
                      'Configure campus name, location, and contact',
                      style: AbmType.secondary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AbmTokens.s8),
                    TextFormField(
                      controller: nameController,
                      decoration: _instituteFieldDecoration(
                        'Institute / Branch Name *',
                        hint: 'e.g. Anas Bin Malik Central Campus',
                        prefixIcon: LucideIcons.building,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter institute name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    TextFormField(
                      controller: locationController,
                      decoration: _instituteFieldDecoration(
                        'City / Region *',
                        hint: 'e.g. Al Ain, Kuala Lumpur, Malappuram',
                        prefixIcon: LucideIcons.mapPin,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please enter location';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    TextFormField(
                      controller: addressController,
                      maxLines: 2,
                      decoration: _instituteFieldDecoration(
                        'Full Address',
                        hint: 'Physical address of the campus...',
                        prefixIcon: LucideIcons.home,
                      ),
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: contactController,
                            keyboardType: TextInputType.phone,
                            decoration: _instituteFieldDecoration(
                              'Phone',
                              hint: '+971...',
                              prefixIcon: LucideIcons.phone,
                            ),
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          child: TextFormField(
                            controller: emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: _instituteFieldDecoration(
                              'Email',
                              hint: 'admin@...',
                              prefixIcon: LucideIcons.mail,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    Text(
                      'Campus Icon',
                      style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s8,
                      children: availableIcons.map((item) {
                        final isSel = selectedIcon == item.key;
                        return InkWell(
                          onTap: () => setDialogState(() => selectedIcon = item.key),
                          borderRadius: AbmTokens.br8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
                            decoration: BoxDecoration(
                              color: isSel ? AbmTokens.brandSoft : AbmTokens.fill,
                              borderRadius: AbmTokens.br8,
                              border: Border.all(
                                color: isSel ? AbmTokens.brand : AbmTokens.hairline,
                                width: isSel ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.icon,
                                  size: 16,
                                  color: isSel ? AbmTokens.brand : AbmTokens.muted,
                                ),
                                const SizedBox(width: AbmTokens.s4),
                                Text(
                                  item.label,
                                  style: AbmType.tiny.copyWith(
                                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                    color: isSel ? AbmTokens.brand : AbmTokens.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            AbmButton(
              label: isSaving
                  ? 'Saving…'
                  : (institute == null ? 'Create Institute' : 'Save Changes'),
              icon: isSaving ? null : (institute == null ? LucideIcons.plus : LucideIcons.check),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => isSaving = true);

                      final data = {
                        'name': nameController.text.trim(),
                        'location': locationController.text.trim(),
                        'address': addressController.text.trim(),
                        'contactNumber': contactController.text.trim(),
                        'email': emailController.text.trim(),
                        'iconName': selectedIcon,
                      };

                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        if (institute == null) {
                          await ref.read(instituteListProvider.notifier).addInstitute(data);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Institute "${data['name']}" created successfully.')),
                          );
                        } else {
                          await ref.read(instituteListProvider.notifier).updateInstitute(institute.id, data);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Institute "${data['name']}" updated successfully.')),
                          );
                        }
                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop(true);
                      } catch (err) {
                        setDialogState(() => isSaving = false);
                        messenger.showSnackBar(
                          SnackBar(content: Text(friendlyErrorMessage(err))),
                        );
                      }
                    },
            ),
          ],
        );
      },
    ),
  );

  nameController.dispose();
  locationController.dispose();
  addressController.dispose();
  contactController.dispose();
  emailController.dispose();
}
