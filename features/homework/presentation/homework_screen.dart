import 'dart:convert';
import 'dart:typed_data';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/homework/data/homework_repository.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart' show AbmPaginationBar;
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

class HomeworkScreen extends ConsumerStatefulWidget {
  const HomeworkScreen({super.key});

  @override
  ConsumerState<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends ConsumerState<HomeworkScreen> {
  final ScrollController _scrollController = ScrollController();
  String _classFilter = 'All';
  String _shiftFilter = 'All'; // 'All', 'Shift-1', 'Shift-2' — split two-batch classes
  String _searchQuery = '';
  String _statusFilter = 'All'; // 'All', 'Active', 'Overdue'
  int _page = 1;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _canManage(String? role) => role != null &&
      role != AppRoles.student &&
      [
        AppRoles.teacher,
        AppRoles.headMaster,
        AppRoles.principal,
        AppRoles.itAdmin,
        AppRoles.superAdmin,
        AppRoles.staff,
      ].contains(role);

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).value;
    final isStudent = user?.role == AppRoles.student;
    final canManage = _canManage(user?.role);
    // Students always see their own class (backend scopes it); staff can filter.
    final listKey = isStudent ? '' : _classFilter;
    final hwQuery = HomeworkQuery(classroom: listKey, shift: isStudent ? null : _shiftFilter, page: _page, instituteId: ref.watch(selectedInstituteProvider).id);
    final hwAsync = ref.watch(homeworkPageProvider(hwQuery));

    final classesAsync = ref.watch(classroomControllerProvider);
    final classOptions = classesAsync.maybeWhen(
      data: (classes) => ['All', ...classes.map((c) => c.name)],
      orElse: () => <String>['All'],
    );

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Homework',
        subtitle: isStudent ? 'Assignments for your class' : 'Post and track class assignments',
        actions: [
          if (canManage && !context.isMobile)
            AbmIconButton(
              icon: LucideIcons.plus,
              tooltip: 'New Homework',
              onTap: () => _showForm(context),
            ),
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh Homework',
            onTap: () {
              ref.invalidate(homeworkPageProvider);
              ref.invalidate(homeworkListProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AbmTokens.brand,
        onRefresh: () async {
          ref.invalidate(homeworkPageProvider);
          ref.invalidate(homeworkListProvider);
        },
        child: hwAsync.when(
          data: (pagedResult) {
            final allItems = pagedResult.items;

            // Compute KPIs
            final now = DateTime.now();
            int dueThisWeek = 0;
            int overdueCount = 0;
            final subjectSet = <String>{};

            for (final item in allItems) {
              if (item.subject.isNotEmpty) subjectSet.add(item.subject);
              if (item.dueDate != null) {
                final diff = item.dueDate!.difference(DateTime(now.year, now.month, now.day)).inDays;
                if (diff < 0) {
                  overdueCount++;
                } else if (diff <= 7) {
                  dueThisWeek++;
                }
              }
            }

            // Apply client-side search & status filtering
            final filtered = allItems.where((hw) {
              final matchesSearch = _searchQuery.isEmpty ||
                  hw.title.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                  hw.subject.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                  hw.description.toLowerCase().contains(_searchQuery.toLowerCase());

              bool matchesStatus = true;
              if (_statusFilter == 'Active' && hw.dueDate != null) {
                matchesStatus = hw.dueDate!.difference(DateTime(now.year, now.month, now.day)).inDays >= 0;
              } else if (_statusFilter == 'Overdue' && hw.dueDate != null) {
                matchesStatus = hw.dueDate!.difference(DateTime(now.year, now.month, now.day)).inDays < 0;
              }

              return matchesSearch && matchesStatus;
            }).toList();

            return Scrollbar(
              controller: _scrollController,
              thumbVisibility: true,
              trackVisibility: true,
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 100),
                children: [
                  // Top KPI stats
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth > 700;
                      final kpis = [
                        _HomeworkKpiCard(
                          title: 'Total Tasks',
                          value: '${pagedResult.total}',
                          subtext: '${subjectSet.length} subjects covered',
                          icon: LucideIcons.bookMarked,
                          color: AbmTokens.brand,
                          badge: 'Assignments',
                        ),
                        _HomeworkKpiCard(
                          title: 'Due This Week',
                          value: '$dueThisWeek',
                          subtext: 'Upcoming deadlines',
                          icon: LucideIcons.calendarCheck,
                          color: AbmTokens.success,
                          badge: '$dueThisWeek Priority',
                        ),
                        _HomeworkKpiCard(
                          title: 'Past Deadline',
                          value: '$overdueCount',
                          subtext: overdueCount == 0 ? 'No overdue tasks' : 'Requires follow-up',
                          icon: LucideIcons.alertTriangle,
                          color: overdueCount == 0 ? AbmTokens.success : AbmTokens.danger,
                          badge: overdueCount == 0 ? 'Clear' : '$overdueCount Overdue',
                        ),
                      ];

                      if (isWide) {
                        return Row(
                          children: [
                            for (int i = 0; i < kpis.length; i++) ...[
                              if (i > 0) const SizedBox(width: AbmTokens.s12),
                              Expanded(child: kpis[i]),
                            ],
                          ],
                        );
                      }
                      return Column(
                        children: [
                          for (int i = 0; i < kpis.length; i++) ...[
                            if (i > 0) const SizedBox(height: AbmTokens.s8),
                            kpis[i],
                          ],
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: AbmTokens.s12),

                  // Search and Filter Toolbar
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s12),
                    decoration: BoxDecoration(
                      color: AbmTokens.canvas,
                      borderRadius: AbmTokens.br12,
                      border: AbmTokens.hairAll,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                                style: AbmType.body,
                                decoration: InputDecoration(
                                  hintText: 'Search by title, subject, or description...',
                                  hintStyle: AbmType.secondary,
                                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                                  filled: true,
                                  fillColor: AbmTokens.fill,
                                  border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                  enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                  focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 10),
                                ),
                              ),
                            ),
                            if (_searchQuery.isNotEmpty || _classFilter != 'All' || _shiftFilter != 'All' || _statusFilter != 'All') ...[
                              const SizedBox(width: AbmTokens.s8),
                              AbmButton(
                                label: 'Reset',
                                kind: AbmButtonKind.text,
                                icon: LucideIcons.rotateCcw,
                                onPressed: () {
                                  setState(() {
                                    _searchQuery = '';
                                    _classFilter = 'All';
                                    _shiftFilter = 'All';
                                    _statusFilter = 'All';
                                    _page = 1;
                                  });
                                },
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),
                        Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (canManage)
                              SizedBox(
                                width: 170,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _classFilter,
                                  style: AbmType.body,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    labelText: 'Class / Grade',
                                    labelStyle: AbmType.secondary,
                                    filled: true,
                                    fillColor: AbmTokens.fill,
                                    prefixIcon: const Icon(LucideIcons.graduationCap, size: 16, color: AbmTokens.muted),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                                    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                    focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand)),
                                  ),
                                  items: classOptions
                                      .map((c) => DropdownMenuItem(value: c, child: Text(c, style: AbmType.secondary)))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() {
                                        _classFilter = val;
                                        _page = 1;
                                      });
                                    }
                                  },
                                ),
                              ),
                            if (canManage)
                              _FilterChipGroup(
                                options: const [('All Shifts', 'All'), ('Shift-1', 'Shift-1'), ('Shift-2', 'Shift-2')],
                                selected: _shiftFilter,
                                onSelected: (v) => setState(() {
                                  _shiftFilter = v;
                                  _page = 1;
                                }),
                              ),
                            _FilterChipGroup(
                              options: const [('All Tasks', 'All'), ('Active', 'Active'), ('Overdue', 'Overdue')],
                              selected: _statusFilter,
                              onSelected: (v) => setState(() => _statusFilter = v),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AbmTokens.s16),

                  // Header counts
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        filtered.isEmpty
                            ? 'No homework assignments'
                            : 'Assignments (${filtered.length})',
                        style: AbmType.name,
                      ),
                      if (_classFilter != 'All')
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brandSoft,
                            borderRadius: AbmTokens.br8,
                          ),
                          child: Text(
                            'Class: $_classFilter',
                            style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: AbmTokens.s12),

                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s24),
                      child: AbmEmpty(
                        icon: LucideIcons.bookMarked,
                        title: 'No assignments found',
                        message: isStudent
                            ? 'No homework has been assigned for your selection.'
                            : 'Try adjusting filters or tap "New Homework" to post one.',
                      ),
                    )
                  else ...[
                    for (final hw in filtered) ...[
                      _HomeworkCard(
                        hw: hw,
                        canManage: canManage,
                        isStudent: isStudent,
                        onToggleDone: (done) => _toggleDone(hw, done),
                        onEdit: () => _showForm(context, existing: hw),
                        onDelete: () => _delete(hw),
                      ),
                      const SizedBox(height: AbmTokens.s12),
                    ],
                    if (pagedResult.totalPages > 1) ...[
                      const SizedBox(height: AbmTokens.s8),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: AbmPaginationBar(
                            page: pagedResult.page,
                            totalPages: pagedResult.totalPages,
                            total: pagedResult.total,
                            onPage: (p) {
                              setState(() => _page = p);
                              _scrollController.animateTo(
                                0,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: AbmTokens.s8),
                      Center(
                        child: Text(
                          'Page ${pagedResult.page} of ${pagedResult.totalPages} · ${pagedResult.total} total items',
                          style: AbmType.secondary,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            );
          },
          loading: () => const AbmListSkeleton(rows: 6),
          error: (e, _) => AbmError(
            message: friendlyErrorMessage(e),
            onRetry: () => ref.invalidate(homeworkPageProvider(hwQuery)),
          ),
        ),
      ),
      floatingActionButton: canManage
          ? (context.isMobile
              ? FloatingActionButton(
                  heroTag: 'addHomeworkFab',
                  onPressed: () => _showForm(context),
                  backgroundColor: AbmTokens.brand,
                  child: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
                )
              : FloatingActionButton.extended(
                  heroTag: 'addHomeworkFab',
                  onPressed: () => _showForm(context),
                  backgroundColor: AbmTokens.brand,
                  icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
                  label: Text('Add homework', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
                ))
          : null,
    );
  }

  Future<void> _toggleDone(Homework hw, bool done) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(homeworkRepositoryProvider).toggleComplete(hw.id, done);
      ref.invalidate(homeworkPageProvider);
      ref.invalidate(homeworkListProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _delete(Homework hw) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmActionDialog(
      context,
      title: 'Delete homework',
      message: 'Delete "${hw.title}"? This cannot be undone.',
      icon: LucideIcons.trash2,
    );
    if (!ok) return;
    try {
      await ref.read(homeworkRepositoryProvider).delete(hw.id);
      ref.invalidate(homeworkPageProvider);
      ref.invalidate(homeworkListProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Homework deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _showForm(BuildContext context, {Homework? existing}) async {
    final classesAsync = ref.read(classroomControllerProvider);
    final classes = classesAsync.maybeWhen(data: (c) => c.map((e) => e.name).toList(), orElse: () => <String>[]);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
      builder: (_) => _HomeworkForm(existing: existing, classes: classes),
    );
    if (saved == true) {
      ref.invalidate(homeworkPageProvider);
      ref.invalidate(homeworkListProvider);
    }
  }
}

/// A group of single-select filter chips laid out in a tight row.
class _FilterChipGroup extends StatelessWidget {
  const _FilterChipGroup({required this.options, required this.selected, required this.onSelected});

  /// Each option is (display label, state value).
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: AbmTokens.s8),
          AbmChip(
            label: options[i].$1,
            selected: options[i].$2 == selected,
            onTap: () => onSelected(options[i].$2),
          ),
        ],
      ],
    );
  }
}

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard({
    required this.hw,
    required this.canManage,
    required this.isStudent,
    required this.onToggleDone,
    required this.onEdit,
    required this.onDelete,
  });

  final Homework hw;
  final bool canManage;
  final bool isStudent;
  final ValueChanged<bool> onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    // Due-date chip colour: overdue = red, due within 2 days = amber, else muted.
    Widget? dueChip;
    if (hw.dueDate != null) {
      final now = DateTime.now();
      final due = hw.dueDate!;
      final days = due.difference(DateTime(now.year, now.month, now.day)).inDays;
      Color c;
      String label;
      if (days < 0) {
        c = AbmTokens.danger;
        label = 'Overdue · ${DateFormat('dd MMM').format(due)}';
      } else if (days <= 2) {
        c = AbmTokens.warning;
        label = 'Due ${DateFormat('dd MMM').format(due)}';
      } else {
        c = AbmTokens.muted;
        label = 'Due ${DateFormat('dd MMM').format(due)}';
      }
      dueChip = AbmStatusPill(label: label, color: c, icon: LucideIcons.calendar);
    }

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (hw.subject.isNotEmpty) ...[
                          _Tag(text: hw.subject, color: AbmTokens.brand),
                          const SizedBox(width: AbmTokens.s8),
                        ],
                        _Tag(text: hw.classroom, color: AbmTokens.gold),
                        if (hw.shift.isNotEmpty && hw.shift != 'All') ...[
                          const SizedBox(width: AbmTokens.s8),
                          _Tag(text: hw.shift, color: AbmTokens.brand),
                        ],
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    Text(hw.title, style: AbmType.name),
                  ],
                ),
              ),
              if (canManage)
                PopupMenuButton<String>(
                  icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                  onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
            ],
          ),
          if (hw.description.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s8),
            Text(hw.description, style: AbmType.secondary),
          ],
          const SizedBox(height: AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ?dueChip,
              if (hw.assignedByName.isNotEmpty)
                Text('by ${hw.assignedByName}', style: AbmType.secondary),
              if (hw.hasAttachment)
                AbmPressable(
                  onTap: () => launchUrl(Uri.parse(hw.attachmentUrl), mode: LaunchMode.externalApplication),
                  semanticLabel: 'Attachment',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.paperclip, size: 15, color: AbmTokens.brand),
                      const SizedBox(width: AbmTokens.s4),
                      Text('Attachment', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              if (canManage && !isStudent)
                Text('${hw.completedCount} done', style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w600)),
            ],
          ),
          if (isStudent) ...[
            const SizedBox(height: AbmTokens.s12),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s12),
            AbmPressable(
              onTap: () => onToggleDone(!hw.completed),
              semanticLabel: hw.completed ? 'Done' : 'Mark as done',
              child: Row(
                children: [
                  Icon(hw.completed ? LucideIcons.checkCircle2 : LucideIcons.circle,
                      color: hw.completed ? AbmTokens.success : AbmTokens.muted, size: 20),
                  const SizedBox(width: AbmTokens.s8),
                  Text(hw.completed ? 'Done' : 'Mark as done',
                      style: AbmType.name.copyWith(color: hw.completed ? AbmTokens.success : AbmTokens.ink)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
        child: Text(text, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600)),
      );
}

class _HomeworkKpiCard extends StatelessWidget {
  const _HomeworkKpiCard({
    required this.title,
    required this.value,
    required this.subtext,
    required this.icon,
    required this.color,
    required this.badge,
  });

  final String title;
  final String value;
  final String subtext;
  final IconData icon;
  final Color color;
  final String badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: AbmTokens.br8,
                ),
                child: Text(
                  badge,
                  style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Text(value, style: AbmType.stat),
          const SizedBox(height: 2),
          Text(title, style: AbmType.name),
          Text(subtext, style: AbmType.secondary),
        ],
      ),
    );
  }
}

/// Add / edit homework form (bottom sheet).
class _HomeworkForm extends ConsumerStatefulWidget {
  const _HomeworkForm({this.existing, required this.classes});
  final Homework? existing;
  final List<String> classes;

  @override
  ConsumerState<_HomeworkForm> createState() => _HomeworkFormState();
}

class _HomeworkFormState extends ConsumerState<_HomeworkForm> {
  late final TextEditingController _title = TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _subject = TextEditingController(text: widget.existing?.subject ?? '');
  late final TextEditingController _desc = TextEditingController(text: widget.existing?.description ?? '');
  late String? _classroom = widget.existing?.classroom;
  late String _shift = widget.existing?.shift ?? 'All'; // target batch
  late DateTime? _dueDate = widget.existing?.dueDate;
  Uint8List? _imageBytes;
  String _imageName = '';
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1400);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (mounted) setState(() { _imageBytes = bytes; _imageName = f.name; });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if ((_classroom == null || _classroom!.isEmpty)) {
      messenger.showSnackBar(const SnackBar(content: Text('Please choose a class.')));
      return;
    }
    if (_title.text.trim().isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Please add a title.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(homeworkRepositoryProvider);
      if (widget.existing == null) {
        String? attachment;
        if (_imageBytes != null) {
          final mime = _imageName.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
          attachment = 'data:$mime;base64,${base64Encode(_imageBytes!)}';
        }
        await repo.create(
          classroom: _classroom!,
          shift: _shift,
          title: _title.text.trim(),
          subject: _subject.text.trim(),
          description: _desc.text.trim(),
          dueDate: _dueDate,
          attachment: attachment,
          instituteId: ref.read(selectedInstituteProvider).id,
        );
      } else {
        await repo.update(
          widget.existing!.id,
          classroom: _classroom,
          shift: _shift,
          title: _title.text.trim(),
          subject: _subject.text.trim(),
          description: _desc.text.trim(),
          dueDate: _dueDate,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  InputDecoration _fieldDecoration(String label) => InputDecoration(
        labelText: label,
        labelStyle: AbmType.secondary,
        filled: true,
        fillColor: AbmTokens.fill,
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
        border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
        enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
        focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand)),
      );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(
        left: AbmTokens.s16, right: AbmTokens.s16, top: AbmTokens.s16,
        bottom: MediaQuery.of(context).viewInsets.bottom + AbmTokens.s16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: AbmTokens.s12),
            Text(isEdit ? 'Edit homework' : 'Add homework', style: AbmType.section),
            const SizedBox(height: AbmTokens.s16),
            DropdownButtonFormField<String>(
              initialValue: (_classroom != null && widget.classes.contains(_classroom)) ? _classroom : null,
              style: AbmType.body,
              decoration: _fieldDecoration('Class'),
              items: widget.classes.map((c) => DropdownMenuItem(value: c, child: Text(c, style: AbmType.body))).toList(),
              onChanged: (v) => setState(() => _classroom = v),
            ),
            const SizedBox(height: AbmTokens.s12),
            DropdownButtonFormField<String>(
              initialValue: _shift,
              style: AbmType.body,
              decoration: _fieldDecoration('For (batch / shift)'),
              items: const [
                DropdownMenuItem(value: 'All', child: Text('Whole class (all shifts)')),
                DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1 only')),
                DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2 only')),
              ],
              onChanged: (v) => setState(() => _shift = v ?? 'All'),
            ),
            const SizedBox(height: AbmTokens.s12),
            ABMTextField(label: 'Title', hint: 'e.g. Read Surah Al-Mulk', controller: _title),
            const SizedBox(height: AbmTokens.s12),
            ABMTextField(label: 'Subject (optional)', hint: 'e.g. Hifz', controller: _subject),
            const SizedBox(height: AbmTokens.s12),
            ABMTextField(label: 'Details (optional)', hint: 'Instructions…', controller: _desc, maxLines: 3),
            const SizedBox(height: AbmTokens.s12),
            InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now().subtract(const Duration(days: 1)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) setState(() => _dueDate = picked);
              },
              borderRadius: AbmTokens.br8,
              child: InputDecorator(
                decoration: _fieldDecoration('Due date'),
                child: Text(_dueDate == null ? 'Pick a date' : DateFormat('EEE, dd MMM yyyy').format(_dueDate!),
                    style: AbmType.body),
              ),
            ),
            if (!isEdit) ...[
              const SizedBox(height: AbmTokens.s12),
              if (_imageBytes == null)
                AbmButton(
                  label: 'Attach a photo (optional)',
                  icon: LucideIcons.imagePlus,
                  kind: AbmButtonKind.secondary,
                  expand: true,
                  onPressed: _pickImage,
                )
              else
                Row(children: [
                  ClipRRect(borderRadius: AbmTokens.br8,
                      child: Image.memory(_imageBytes!, width: 48, height: 48, fit: BoxFit.cover)),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(child: Text(_imageName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AbmType.secondary)),
                  IconButton(onPressed: () => setState(() { _imageBytes = null; _imageName = ''; }),
                      icon: const Icon(LucideIcons.x, size: 18, color: AbmTokens.danger)),
                ]),
            ],
            const SizedBox(height: AbmTokens.s24),
            AbmButton(
              label: _saving ? 'Saving…' : (isEdit ? 'Save changes' : 'Post homework'),
              expand: true,
              onPressed: _saving ? null : _save,
            ),
            const SizedBox(height: AbmTokens.s8),
          ],
        ),
      ),
    );
  }
}
