import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/student_leave/data/student_leave_repository.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

class StudentLeaveScreen extends ConsumerWidget {
  const StudentLeaveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user?.role == AppRoles.student) return const _StudentLeaveView();
    return const _StaffLeaveView();
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

String _range(StudentLeave l) {
  if (l.fromDate == null) return '';
  final from = l.fromDate!.toLocal();
  final to = l.toDate?.toLocal() ?? from;
  final f = DateFormat('dd MMM yyyy').format(from);
  final t = DateFormat('dd MMM yyyy').format(to);
  if (from.year == to.year && from.month == to.month && from.day == to.day) {
    return f;
  }
  return '$f  –  $t';
}

int _durationDays(StudentLeave l) {
  if (l.fromDate == null) return 0;
  final from = DateUtils.dateOnly(l.fromDate!.toLocal());
  final to = DateUtils.dateOnly((l.toDate ?? l.fromDate!).toLocal());
  final diff = to.difference(from).inDays + 1;
  return diff > 0 ? diff : 1;
}

/// Flat top bar for the leave screens (title + subtitle), with a bottom hairline.
Widget _leaveHeader(String title, String subtitle) => Container(
      color: AbmTokens.canvas,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AbmTopBar(title: title, subtitle: subtitle),
            const AbmHairline(),
          ],
        ),
      ),
    );

/// Semantic status pill for a leave's status.
Widget _leaveStatusPill(String status) {
  switch (status) {
    case 'Approved':
      return const AbmStatusPill(
          label: 'Approved', color: AbmTokens.success, icon: LucideIcons.checkCircle2);
    case 'Rejected':
      return const AbmStatusPill(
          label: 'Rejected', color: AbmTokens.danger, icon: LucideIcons.xCircle);
    default:
      return const AbmStatusPill(
          label: 'Pending Review', color: AbmTokens.warning, icon: LucideIcons.clock);
  }
}

// ─── Staff View ──────────────────────────────────────────────────────────────

class _StaffLeaveView extends ConsumerStatefulWidget {
  const _StaffLeaveView();

  @override
  ConsumerState<_StaffLeaveView> createState() => _StaffLeaveViewState();
}

class _StaffLeaveViewState extends ConsumerState<_StaffLeaveView> {
  String _status = 'Pending';
  String? _selectedClassroom;
  String _searchQuery = '';
  int _page = 1;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;
    final leaveQuery = StudentLeaveQuery(
      status: _status,
      classroom: _selectedClassroom == 'All' ? null : _selectedClassroom,
      page: _page,
    );
    final async = ref.watch(staffLeavesPageProvider(leaveQuery));
    final allLeavesAsync = ref.watch(staffLeavesProvider('All'));
    final classroomsAsync = ref.watch(classroomControllerProvider);

    // Compute summary metrics from allLeavesAsync
    final allList = allLeavesAsync.value ?? [];
    final pendingCount = allList.where((l) => l.status == 'Pending').length;
    final approvedCount = allList.where((l) => l.status == 'Approved').length;
    final rejectedCount = allList.where((l) => l.status == 'Rejected').length;
    final totalCount = allList.length;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          _leaveHeader(
            'Student Leave',
            'Review, approve, and track student leave requests',
          ),
          Expanded(
            child: RefreshIndicator(
              color: AbmTokens.brand,
              onRefresh: () async {
                ref.invalidate(staffLeavesPageProvider);
                ref.invalidate(staffLeavesProvider);
              },
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? AbmTokens.s24 : AbmTokens.s16,
                  vertical: AbmTokens.s16,
                ),
                children: [
                  // ─── Stats KPI Overview ─────────────────────────────
                  _buildStatCardsRow(
                    context,
                    pending: pendingCount,
                    approved: approvedCount,
                    rejected: rejectedCount,
                    total: totalCount,
                  ),
                  const SizedBox(height: AbmTokens.s16),

                  // ─── Filters & Search Toolbar ───────────────────────
                  _buildFilterBar(
                    context,
                    pendingCount: pendingCount,
                    approvedCount: approvedCount,
                    rejectedCount: rejectedCount,
                    totalCount: totalCount,
                    classrooms: classroomsAsync.value ?? [],
                  ),
                  const SizedBox(height: AbmTokens.s16),

                  // ─── Leave Requests List ────────────────────────────
                  async.when(
                    data: (pagedResult) {
                      var items = pagedResult.items;

                      // Client-side search filtering by student name or reason
                      if (_searchQuery.isNotEmpty) {
                        final q = _searchQuery.toLowerCase();
                        items = items.where((l) {
                          return l.studentName.toLowerCase().contains(q) ||
                              l.reason.toLowerCase().contains(q) ||
                              l.classroom.toLowerCase().contains(q);
                        }).toList();
                      }

                      if (items.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: AbmTokens.s32),
                          child: AbmEmpty(
                            icon: LucideIcons.calendarCheck2,
                            title: _searchQuery.isNotEmpty
                                ? 'No matching leave requests'
                                : 'No $_status leave requests',
                            message: _searchQuery.isNotEmpty
                                ? 'Try searching with a different name or keyword.'
                                : 'All clear! No student leave requests in this category.',
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AbmTokens.s12),
                            itemBuilder: (_, i) => _LeaveCard(
                              leave: items[i],
                              staff: true,
                              onDecide: (status) => _decide(items[i], status),
                            ),
                          ),
                          if (pagedResult.totalPages > 1 && _searchQuery.isEmpty) ...[
                            const SizedBox(height: AbmTokens.s24),
                            _PaginationBar(
                              page: pagedResult.page,
                              totalPages: pagedResult.totalPages,
                              onPage: (p) => setState(() => _page = p),
                            ),
                          ],
                        ],
                      );
                    },
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: AbmTokens.s24),
                      child: AbmListSkeleton(),
                    ),
                    error: (e, _) => AbmError(
                      message: friendlyErrorMessage(e),
                      onRetry: () {
                        ref.invalidate(staffLeavesPageProvider);
                        ref.invalidate(staffLeavesProvider);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCardsRow(
    BuildContext context, {
    required int pending,
    required int approved,
    required int rejected,
    required int total,
  }) {
    final isDesktop = context.isDesktop;

    final cards = [
      _StatCard(
        label: 'Pending Review',
        count: pending,
        icon: LucideIcons.clock,
        accentColor: AbmTokens.warning,
        isSelected: _status == 'Pending',
        onTap: () => setState(() {
          _status = 'Pending';
          _page = 1;
        }),
      ),
      _StatCard(
        label: 'Approved',
        count: approved,
        icon: LucideIcons.checkCircle2,
        accentColor: AbmTokens.success,
        isSelected: _status == 'Approved',
        onTap: () => setState(() {
          _status = 'Approved';
          _page = 1;
        }),
      ),
      _StatCard(
        label: 'Rejected',
        count: rejected,
        icon: LucideIcons.xCircle,
        accentColor: AbmTokens.danger,
        isSelected: _status == 'Rejected',
        onTap: () => setState(() {
          _status = 'Rejected';
          _page = 1;
        }),
      ),
      _StatCard(
        label: 'Total Requests',
        count: total,
        icon: LucideIcons.calendarCheck,
        accentColor: AbmTokens.brand,
        isSelected: _status == 'All',
        onTap: () => setState(() {
          _status = 'All';
          _page = 1;
        }),
      ),
    ];

    if (isDesktop) {
      return Row(
        children: cards
            .map((card) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4),
                    child: card,
                  ),
                ))
            .toList(),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: cards
            .map((card) => Padding(
                  padding: const EdgeInsets.only(right: AbmTokens.s8),
                  child: SizedBox(width: 150, child: card),
                ))
            .toList(),
      ),
    );
  }

  Widget _buildFilterBar(
    BuildContext context, {
    required int pendingCount,
    required int approvedCount,
    required int rejectedCount,
    required int totalCount,
    required List<dynamic> classrooms,
  }) {
    final isDesktop = context.isDesktop;

    int countFor(String s) {
      switch (s) {
        case 'Pending':
          return pendingCount;
        case 'Approved':
          return approvedCount;
        case 'Rejected':
          return rejectedCount;
        default:
          return totalCount;
      }
    }

    Widget statusChip(String s) {
      final sel = s == _status;
      final count = countFor(s);
      return Padding(
        padding: const EdgeInsets.only(right: AbmTokens.s8),
        child: AbmPressable(
          onTap: () => setState(() {
            _status = s;
            _page = 1;
          }),
          haptic: true,
          semanticLabel: s,
          borderRadius: AbmTokens.brFull,
          child: AnimatedContainer(
            duration: AbmTokens.fast,
            padding: const EdgeInsets.symmetric(
                horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
            decoration: BoxDecoration(
              color: sel ? AbmTokens.brand : AbmTokens.fill,
              borderRadius: AbmTokens.brFull,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s,
                  style: AbmType.tiny.copyWith(
                    color: sel ? AbmTokens.onBrand : AbmTokens.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: AbmTokens.s4),
                  Text(
                    '$count',
                    style: AbmType.tiny.copyWith(
                      color: sel ? AbmTokens.onBrand : AbmTokens.brand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final chips = ['Pending', 'Approved', 'Rejected', 'All'].map(statusChip).toList();

    final searchField = Container(
      width: isDesktop ? 220 : double.infinity,
      height: 44,
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br8,
      ),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
        style: AbmType.body,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search student or reason...',
          hintStyle: AbmType.secondary,
          prefixIcon:
              const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
              horizontal: AbmTokens.s12, vertical: 12),
        ),
      ),
    );

    final classroomDropdown = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 165),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
        decoration: const BoxDecoration(
          color: AbmTokens.fill,
          borderRadius: AbmTokens.br8,
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _selectedClassroom ?? 'All',
            isDense: true,
            isExpanded: true,
            icon: const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
            style: AbmType.body,
            dropdownColor: AbmTokens.canvas,
            items: [
              const DropdownMenuItem(value: 'All', child: Text('All Classes', maxLines: 1, overflow: TextOverflow.ellipsis)),
              ...classrooms.map((c) {
                final name = c.name as String;
                return DropdownMenuItem(value: name, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis));
              }),
            ],
            onChanged: (val) => setState(() {
              _selectedClassroom = val == 'All' ? null : val;
              _page = 1;
            }),
          ),
        ),
      ),
    );

    if (isDesktop) {
      return Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 800) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: chips),
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  Row(
                    children: [
                      Expanded(child: searchField),
                      const SizedBox(width: AbmTokens.s8),
                      classroomDropdown,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                ...chips,
                const Spacer(),
                classroomDropdown,
                const SizedBox(width: AbmTokens.s8),
                Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: searchField)),
              ],
            );
          },
        ),
      );
    }

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: chips),
        ),
        const SizedBox(height: AbmTokens.s12),
        Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: AbmTokens.s8),
            classroomDropdown,
          ],
        ),
      ],
    );
  }

  Future<void> _decide(StudentLeave leave, String status) async {
    final messenger = ScaffoldMessenger.of(context);
    final noteCtrl = TextEditingController();
    final isApprove = status == 'Approved';
    final accent = isApprove ? AbmTokens.success : AbmTokens.danger;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AbmTokens.r20)),
        titlePadding: const EdgeInsets.fromLTRB(
            AbmTokens.s24, AbmTokens.s24, AbmTokens.s24, AbmTokens.s12),
        contentPadding: const EdgeInsets.fromLTRB(
            AbmTokens.s24, AbmTokens.s12, AbmTokens.s24, AbmTokens.s16),
        actionsPadding: const EdgeInsets.fromLTRB(
            AbmTokens.s24, 0, AbmTokens.s24, AbmTokens.s16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isApprove ? LucideIcons.checkCircle2 : LucideIcons.xCircle,
                size: 20,
                color: accent,
              ),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Text('$status Leave Request', style: AbmType.section),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: const BoxDecoration(
                  color: AbmTokens.fill,
                  borderRadius: AbmTokens.br12,
                ),
                child: Row(
                  children: [
                    AbmAvatar(name: leave.studentName, radius: 18),
                    const SizedBox(width: AbmTokens.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(leave.studentName, style: AbmType.name),
                          Text(
                            '${leave.classroom.isNotEmpty ? '${leave.classroom} • ' : ''}${_range(leave)} (${_durationDays(leave)} ${_durationDays(leave) == 1 ? 'day' : 'days'})',
                            style: AbmType.tiny,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AbmTokens.s12),
              TextField(
                controller: noteCtrl,
              style: AbmType.body,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Decision remark / note (optional)',
                labelStyle: AbmType.secondary,
                hintText: isApprove
                    ? 'e.g. Approved by Principal'
                    : 'e.g. Medical certificate required',
                hintStyle: AbmType.secondary,
                isDense: true,
                filled: true,
                fillColor: AbmTokens.fill,
                border: const OutlineInputBorder(
                    borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: AbmTokens.s8),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: [
                if (isApprove) ...[
                  _quickChip(noteCtrl, 'Approved'),
                  _quickChip(noteCtrl, 'Medical leave noted'),
                  _quickChip(noteCtrl, 'Family leave granted'),
                ] else ...[
                  _quickChip(noteCtrl, 'Insufficient reason'),
                  _quickChip(noteCtrl, 'Exam period - leave denied'),
                  _quickChip(noteCtrl, 'Exceeded leave allowance'),
                ],
              ],
            ),
          ],
        ),
        ),
        actions: [
          AbmButton(
            label: 'Cancel',
            kind: AbmButtonKind.text,
            onPressed: () => Navigator.pop(ctx, false),
          ),
          AbmButton(
            label: isApprove ? 'Approve' : 'Reject',
            danger: !isApprove,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();
    if (confirmed != true) return;

    try {
      await ref.read(studentLeaveRepositoryProvider).decide(leave.id, status: status, note: note);
      ref.invalidate(staffLeavesPageProvider);
      ref.invalidate(staffLeavesProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isApprove ? LucideIcons.checkCircle2 : LucideIcons.alertCircle,
                color: AbmTokens.onBrand,
                size: 16,
              ),
              const SizedBox(width: AbmTokens.s8),
              Text('Leave request marked as $status.'),
            ],
          ),
          backgroundColor: accent,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Widget _quickChip(TextEditingController ctrl, String text) =>
      AbmChip(label: text, onTap: () => ctrl.text = text);
}

// ─── Stat Card Widget ────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.accentColor,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br12,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
        decoration: BoxDecoration(
          color: isSelected ? accentColor.withValues(alpha: 0.08) : AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(
            color: isSelected ? accentColor : AbmTokens.hairline,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: AbmTokens.br8,
              ),
              child: Icon(icon, size: 18, color: accentColor),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count',
                    style: AbmType.section
                        .copyWith(color: isSelected ? accentColor : AbmTokens.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: AbmType.tiny,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Leave Card Widget ───────────────────────────────────────────────────────

class _LeaveCard extends StatelessWidget {
  const _LeaveCard({
    required this.leave,
    required this.staff,
    this.onDecide,
  });

  final StudentLeave leave;
  final bool staff;
  final ValueChanged<String>? onDecide;

  @override
  Widget build(BuildContext context) {
    final isPending = leave.status == 'Pending';
    final isApproved = leave.status == 'Approved';
    final days = _durationDays(leave);

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(
          color: isPending
              ? AbmTokens.warning.withValues(alpha: 0.35)
              : AbmTokens.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Card Header ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (staff) ...[
                  AbmAvatar(name: leave.studentName, radius: 20),
                  const SizedBox(width: AbmTokens.s12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        staff ? leave.studentName : 'Leave Request',
                        style: AbmType.name.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: AbmTokens.s8,
                        runSpacing: AbmTokens.s4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (staff && leave.classroom.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AbmTokens.s8, vertical: 2),
                              decoration: const BoxDecoration(
                                color: AbmTokens.brandSoft,
                                borderRadius: AbmTokens.br8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.graduationCap,
                                      size: 11, color: AbmTokens.brand),
                                  const SizedBox(width: AbmTokens.s4),
                                  Text(
                                    leave.classroom,
                                    style: AbmType.tiny.copyWith(
                                        color: AbmTokens.brand,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                            ),
                          if (leave.createdAt != null)
                            Text(
                              'Applied ${DateFormat('dd MMM yyyy').format(leave.createdAt!.toLocal())}',
                              style: AbmType.tiny,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
                _leaveStatusPill(leave.status),
              ],
            ),
          ),

          // ─── Leave Dates & Duration Strip ─────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
              decoration: const BoxDecoration(
                color: AbmTokens.fill,
                borderRadius: AbmTokens.br8,
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.calendar, size: 14, color: AbmTokens.muted),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(child: Text(_range(leave), style: AbmType.name)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AbmTokens.s8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AbmTokens.canvas,
                      borderRadius: AbmTokens.br8,
                      border: Border.all(color: AbmTokens.hairline),
                    ),
                    child: Text(
                      '$days ${days == 1 ? 'Day' : 'Days'}',
                      style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ─── Reason Section ───────────────────────────────────────
          if (leave.reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                decoration: const BoxDecoration(
                  color: AbmTokens.fill,
                  borderRadius: AbmTokens.br8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(LucideIcons.messageSquare,
                        size: 13, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(child: Text(leave.reason, style: AbmType.body)),
                  ],
                ),
              ),
            ),

          // ─── Decision Note Section (if reviewed) ──────────────────
          if (leave.decisionNote.isNotEmpty || leave.decidedByName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, 0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                decoration: BoxDecoration(
                  color: isApproved ? AbmTokens.successSoft : AbmTokens.dangerSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(
                    color: (isApproved ? AbmTokens.success : AbmTokens.danger)
                        .withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isApproved ? LucideIcons.checkCheck : LucideIcons.alertCircle,
                      size: 14,
                      color: isApproved ? AbmTokens.success : AbmTokens.danger,
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (leave.decidedByName.isNotEmpty)
                            Text(
                              'Reviewed by ${leave.decidedByName}',
                              style: AbmType.tiny.copyWith(
                                color: isApproved
                                    ? AbmTokens.success
                                    : AbmTokens.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (leave.decisionNote.isNotEmpty)
                            Text(
                              leave.decisionNote,
                              style: AbmType.secondary.copyWith(color: AbmTokens.ink),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ─── Staff Action Buttons (when Pending) ──────────────────
          if (staff && isPending && onDecide != null) ...[
            const SizedBox(height: AbmTokens.s12),
            Container(
              padding: const EdgeInsets.fromLTRB(
                  AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s12),
              decoration: const BoxDecoration(border: AbmTokens.hairTop),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AbmButton(
                    label: 'Reject',
                    kind: AbmButtonKind.secondary,
                    danger: true,
                    icon: LucideIcons.x,
                    onPressed: () => onDecide!('Rejected'),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  AbmButton(
                    label: 'Approve',
                    icon: LucideIcons.check,
                    onPressed: () => onDecide!('Approved'),
                  ),
                ],
              ),
            ),
          ] else
            const SizedBox(height: AbmTokens.s12),
        ],
      ),
    );
  }
}

// ─── Pagination Bar ────────────────────────────────────────────────────────

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.page,
    required this.totalPages,
    required this.onPage,
  });

  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final canPrev = page > 1;
    final canNext = page < totalPages;

    Widget btn(IconData icon, bool enabled, int target, String tip) => Tooltip(
          message: tip,
          child: AbmPressable(
            onTap: enabled ? () => onPage(target) : null,
            semanticLabel: tip,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Icon(
                  icon,
                  size: 20,
                  color: enabled
                      ? AbmTokens.brand
                      : AbmTokens.muted.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          btn(LucideIcons.chevronsLeft, canPrev, 1, 'First page'),
          btn(LucideIcons.chevronLeft, canPrev, page - 1, 'Previous'),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Page $page of ${totalPages < 1 ? 1 : totalPages}',
                  style: AbmType.name,
                ),
              ),
            ),
          ),
          btn(LucideIcons.chevronRight, canNext, page + 1, 'Next'),
          btn(LucideIcons.chevronsRight, canNext, totalPages, 'Last page'),
        ],
      ),
    );
  }
}

// ─── Student View ────────────────────────────────────────────────────────────

class _StudentLeaveView extends ConsumerWidget {
  const _StudentLeaveView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myLeavesProvider);
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          _leaveHeader('My Leave', 'Request and track your leave history'),
          Expanded(
            child: async.when(
              data: (items) => items.isEmpty
                  ? const Center(
                      child: AbmEmpty(
                        icon: LucideIcons.calendarOff,
                        title: 'No leave requests yet',
                        message:
                            'Need time off? Tap "Request leave" below to submit a request.',
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        isDesktop ? AbmTokens.s24 : AbmTokens.s16,
                        AbmTokens.s16,
                        isDesktop ? AbmTokens.s24 : AbmTokens.s16,
                        AbmTokens.s32 * 3,
                      ),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AbmTokens.s12),
                      itemBuilder: (_, i) =>
                          _LeaveCard(leave: items[i], staff: false),
                    ),
              loading: () => const AbmListSkeleton(),
              error: (e, _) => AbmError(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(myLeavesProvider),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _request(context, ref),
        backgroundColor: AbmTokens.brand,
        icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
        label: Text(
          'Request leave',
          style: AbmType.name.copyWith(color: AbmTokens.onBrand),
        ),
      ),
    );
  }

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
      ),
      builder: (_) => const _RequestLeaveSheet(),
    );
    if (ok == true) ref.invalidate(myLeavesProvider);
  }
}

class _RequestLeaveSheet extends ConsumerStatefulWidget {
  const _RequestLeaveSheet();

  @override
  ConsumerState<_RequestLeaveSheet> createState() => _RequestLeaveSheetState();
}

class _RequestLeaveSheetState extends ConsumerState<_RequestLeaveSheet> {
  DateTime? _from;
  DateTime? _to;
  final _reason = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? now,
      firstDate: now.subtract(const Duration(days: 7)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        if (from) {
          _from = picked;
          if (_to != null && _to!.isBefore(picked)) _to = picked;
        } else {
          _to = picked;
        }
      });
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_from == null || _to == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Please pick both from and to dates.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(studentLeaveRepositoryProvider).submit(
            fromDate: _from!,
            toDate: _to!,
            reason: _reason.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final int days = (_from != null && _to != null)
        ? _to!.difference(_from!).inDays + 1
        : 0;

    Widget dateField(String label, DateTime? value, bool from) => Expanded(
          child: InkWell(
            onTap: () => _pick(from),
            borderRadius: AbmTokens.br8,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                labelStyle: AbmType.secondary,
                filled: true,
                fillColor: AbmTokens.fill,
                border: const OutlineInputBorder(
                    borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                prefixIcon:
                    const Icon(LucideIcons.calendar, size: 16, color: AbmTokens.muted),
                isDense: true,
              ),
              child: Text(
                value == null ? 'Select Date' : DateFormat('dd MMM yyyy').format(value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: value == null
                    ? AbmType.body.copyWith(color: AbmTokens.muted)
                    : AbmType.name,
              ),
            ),
          ),
        );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: AbmTokens.s16,
          right: AbmTokens.s16,
          top: AbmTokens.s16,
          bottom: MediaQuery.of(context).viewInsets.bottom + AbmTokens.s24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AbmTokens.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: const BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: const Icon(LucideIcons.calendarPlus, size: 18, color: AbmTokens.brand),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text('Request Student Leave', style: AbmType.section),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          Row(
            children: [
              dateField('From Date', _from, true),
              const SizedBox(width: AbmTokens.s12),
              dateField('To Date', _to, false),
            ],
          ),
          if (days > 0) ...[
            const SizedBox(height: AbmTokens.s12),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
              decoration: const BoxDecoration(
                color: AbmTokens.brandSoft,
                borderRadius: AbmTokens.br8,
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.info, size: 14, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s8),
                  Text(
                    'Selected duration: $days ${days == 1 ? 'day' : 'days'}',
                    style: AbmType.tiny.copyWith(
                        color: AbmTokens.brand, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AbmTokens.s16),
          ABMTextField(
            label: 'Reason for leave',
            hint: 'e.g. Family function, medical rest, travel...',
            controller: _reason,
            maxLines: 2,
          ),
          const SizedBox(height: AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            children: [
              'Medical / Illness',
              'Family Function',
              'Out of Town',
              'Personal Emergency',
            ].map((preset) {
              return AbmChip(label: preset, onTap: () => _reason.text = preset);
            }).toList(),
          ),
          const SizedBox(height: AbmTokens.s24),
          SizedBox(
            width: double.infinity,
            child: AbmButton(
              label: _saving ? 'Submitting…' : 'Submit leave request',
              onPressed: _saving ? null : _save,
              expand: true,
            ),
          ),
          const SizedBox(height: AbmTokens.s8),
        ],
      ),
      ),
    );
  }
}
