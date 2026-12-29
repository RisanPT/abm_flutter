import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/hifz/data/hifz_repository.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

const _qualityOptions = ['Excellent', 'Good', 'Average', 'Needs work'];

/// Maps a Hifz quality rating to its semantic design-token colour.
Color qualityColor(String q) {
  switch (q) {
    case 'Excellent':
      return AbmTokens.success;
    case 'Good':
      return AbmTokens.brand;
    case 'Average':
      return AbmTokens.warning;
    case 'Needs work':
      return AbmTokens.danger;
    default:
      return AbmTokens.muted;
  }
}

// Roster for a class (for the teacher logging view).
final _hifzRosterProvider =
    FutureProvider.autoDispose.family<List<StudentModel>, String>((ref, classroom) {
  final inst = ref.watch(selectedInstituteProvider).id;
  return ref.read(studentRepositoryProvider).getStudents(
        instituteId: inst,
        classroom: classroom == 'All' ? null : classroom,
      );
});

class HifzScreen extends ConsumerWidget {
  const HifzScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user?.role == AppRoles.student) return const _StudentHifzView();
    return const _TeacherHifzView();
  }
}

// ─── Student / parent view ───────────────────────────────────────────────────

class _StudentHifzView extends ConsumerWidget {
  const _StudentHifzView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myHifzProvider);
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const AbmTopBar(
              title: 'My Hifz',
              subtitle: 'Quran memorization progress',
            ),
            Expanded(
              child: async.when(
                data: (h) => _historyList(context, h, ownerLabel: 'You'),
                loading: () => const AbmListSkeleton(rows: 6),
                error: (e, _) => AbmError(
                  message: friendlyErrorMessage(e),
                  onRetry: () => ref.invalidate(myHifzProvider),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _historyList(BuildContext context, HifzHistory h, {required String ownerLabel}) {
  if (h.records.isEmpty) {
    return const AbmEmpty(
      icon: LucideIcons.bookOpen,
      title: 'No Hifz entries yet',
      message: 'Daily memorization progress will appear here once the teacher logs it.',
    );
  }
  return ListView(
    padding: EdgeInsets.fromLTRB(
        AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, context.isMobile ? 100 : AbmTokens.s32),
    children: [
      _ProgressCard(history: h),
      const SizedBox(height: AbmTokens.s16),
      Text('History', style: AbmType.section),
      const SizedBox(height: AbmTokens.s12),
      for (final r in h.records) ...[
        _HifzEntryCard(record: r),
        const SizedBox(height: AbmTokens.s12),
      ],
    ],
  );
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.history});
  final HifzHistory history;

  @override
  Widget build(BuildContext context) {
    final last = history.lastEntry;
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
            children: [
              const Icon(LucideIcons.bookOpen, color: AbmTokens.brand, size: 20),
              const SizedBox(width: AbmTokens.s8),
              Text('Memorization progress', style: AbmType.name),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          Row(
            children: [
              Expanded(child: _stat('${history.daysLogged}', 'Days logged')),
              Expanded(child: _stat(last?.sabaqLabel ?? '—', 'Latest Hifz')),
            ],
          ),
          if (last?.quality.isNotEmpty == true) ...[
            const SizedBox(height: AbmTokens.s12),
            Row(children: [
              Text('Last rating: ', style: AbmType.secondary),
              AbmStatusPill(label: last!.quality, color: qualityColor(last.quality)),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(label, style: AbmType.secondary),
        ],
      );
}

class _HifzEntryCard extends StatelessWidget {
  const _HifzEntryCard({required this.record});
  final HifzRecord record;

  @override
  Widget build(BuildContext context) {
    Widget line(String label, String value) => value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AbmTokens.s4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 62, child: Text(label, style: AbmType.secondary)),
                Expanded(child: Text(value, style: AbmType.body)),
              ],
            ),
          );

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
            children: [
              const Icon(LucideIcons.calendar, size: 15, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s4),
              Text(
                record.date != null ? DateFormat('EEE, dd MMM yyyy').format(record.date!.toLocal()) : '',
                style: AbmType.name,
              ),
              const Spacer(),
              if (record.quality.isNotEmpty)
                AbmStatusPill(label: record.quality, color: qualityColor(record.quality)),
            ],
          ),
          line('Hifz', record.sabaqLabel == '—' ? '' : record.sabaqLabel),
          line("Muraja'ah", record.murajaLabel == '—' ? '' : record.murajaLabel),
          line('Notes', record.notes),
          line('Remarks', record.lastRemarks),
        ],
      ),
    );
  }
}

// ─── Teacher / admin view ────────────────────────────────────────────────────

class _TeacherHifzView extends ConsumerStatefulWidget {
  const _TeacherHifzView();
  @override
  ConsumerState<_TeacherHifzView> createState() => _TeacherHifzViewState();
}

class _TeacherHifzViewState extends ConsumerState<_TeacherHifzView> {
  final ScrollController _scrollController = ScrollController();
  String _class = 'All';
  String _shift = 'All'; // 'All', 'Shift-1', 'Shift-2' — split two-batch classes
  String _searchQuery = '';
  String _statusFilter = 'All'; // 'All', 'Logged', 'Pending'
  int _page = 1;
  static const int _pageSize = 10;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final classesAsync = ref.watch(classroomControllerProvider);
    final options = classesAsync.maybeWhen(
      data: (c) => ['All', ...c.map((e) => e.name)],
      orElse: () => <String>['All'],
    );
    final rosterAsync = ref.watch(_hifzRosterProvider(_class));
    final todayAsync = ref.watch(classHifzTodayProvider(_class));

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AbmTopBar(
              title: 'Hifz Tracker',
              subtitle: "Log daily Hifz and Muraja'ah",
              actions: [
                AbmIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh Roster',
                  onTap: () {
                    ref.invalidate(_hifzRosterProvider(_class));
                    ref.invalidate(classHifzTodayProvider(_class));
                  },
                ),
              ],
            ),
            Expanded(
              child: rosterAsync.when(
                data: (allStudents) {
                  final today = todayAsync.value ?? const <HifzRecord>[];
                  final byStudent = {for (final r in today) r.studentId: r};

                  final loggedCount = allStudents.where((s) => byStudent.containsKey(s.id)).length;
                  final pendingCount = allStudents.length - loggedCount;
                  final completionRate = allStudents.isNotEmpty ? ((loggedCount / allStudents.length) * 100).toInt() : 0;

                  // Apply Search & Status filters
                  final filtered = allStudents.where((s) {
                    final matchesSearch = _searchQuery.isEmpty ||
                        s.fullName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                        s.admissionNumber.toLowerCase().contains(_searchQuery.toLowerCase());

                    final matchesShift = _shift == 'All' || s.shift == _shift;

                    final isLogged = byStudent.containsKey(s.id);
                    final matchesStatus = _statusFilter == 'All' ||
                        (_statusFilter == 'Logged' && isLogged) ||
                        (_statusFilter == 'Pending' && !isLogged);

                    return matchesSearch && matchesShift && matchesStatus;
                  }).toList();

                  // Pagination
                  final totalCount = filtered.length;
                  final totalPages = totalCount == 0 ? 1 : (totalCount / _pageSize).ceil();
                  final effectivePage = _page.clamp(1, totalPages);
                  final startIndex = totalCount == 0 ? 0 : (effectivePage - 1) * _pageSize;
                  final endIndex = (startIndex + _pageSize).clamp(0, totalCount);
                  final pagedStudents = totalCount == 0 ? <StudentModel>[] : filtered.sublist(startIndex, endIndex);

                  return Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: true,
                    trackVisibility: true,
                    child: ListView(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 100),
                      children: [
                        // Top KPI Stat Cards
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth > 700;
                            final kpis = [
                              _HifzKpiCard(
                                title: 'Total Enrolled',
                                value: '${allStudents.length}',
                                subtext: _class == 'All' ? 'All Classes' : 'Class $_class',
                                icon: LucideIcons.users,
                                color: AbmTokens.brand,
                                badge: 'Class Roster',
                              ),
                              _HifzKpiCard(
                                title: 'Logged Today',
                                value: '$loggedCount',
                                subtext: '$completionRate% completed today',
                                icon: LucideIcons.checkCircle2,
                                color: AbmTokens.success,
                                badge: '$completionRate% Done',
                              ),
                              _HifzKpiCard(
                                title: 'Pending Log',
                                value: '$pendingCount',
                                subtext: pendingCount == 0 ? 'All students logged' : 'Awaiting today recitation',
                                icon: LucideIcons.clock,
                                color: pendingCount == 0 ? AbmTokens.success : AbmTokens.warning,
                                badge: pendingCount == 0 ? 'Complete' : '$pendingCount Remaining',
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

                        const SizedBox(height: AbmTokens.s16),

                        // Filter & Search Toolbar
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
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        color: AbmTokens.fill,
                                        borderRadius: AbmTokens.br8,
                                      ),
                                      child: TextField(
                                        onChanged: (val) => setState(() {
                                          _searchQuery = val.trim();
                                          _page = 1;
                                        }),
                                        style: AbmType.body,
                                        decoration: InputDecoration(
                                          isDense: true,
                                          hintText: 'Search by student name or admission ID...',
                                          hintStyle: AbmType.secondary,
                                          prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                                          border: InputBorder.none,
                                          contentPadding: const EdgeInsets.symmetric(
                                              horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_searchQuery.isNotEmpty || _class != 'All' || _shift != 'All' || _statusFilter != 'All') ...[
                                    const SizedBox(width: AbmTokens.s8),
                                    AbmPressable(
                                      onTap: () {
                                        setState(() {
                                          _searchQuery = '';
                                          _class = 'All';
                                          _shift = 'All';
                                          _statusFilter = 'All';
                                          _page = 1;
                                        });
                                      },
                                      semanticLabel: 'Reset filters',
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                            horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(LucideIcons.rotateCcw, size: 14, color: AbmTokens.brand),
                                            SizedBox(width: AbmTokens.s4),
                                            _ResetLabel(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: AbmTokens.s12),
                              Wrap(
                                spacing: AbmTokens.s12,
                                runSpacing: AbmTokens.s8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  // Class dropdown
                                  SizedBox(
                                    width: 170,
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _class,
                                      isDense: true,
                                      style: AbmType.body.copyWith(color: AbmTokens.ink),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        labelText: 'Class / Grade',
                                        labelStyle: AbmType.secondary,
                                        filled: true,
                                        fillColor: AbmTokens.fill,
                                        prefixIcon: const Icon(LucideIcons.graduationCap, size: 16, color: AbmTokens.muted),
                                        contentPadding: const EdgeInsets.symmetric(
                                            horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
                                        border: const OutlineInputBorder(
                                          borderRadius: AbmTokens.br8,
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: const OutlineInputBorder(
                                          borderRadius: AbmTokens.br8,
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                      items: options
                                          .map((c) => DropdownMenuItem(
                                              value: c,
                                              child: Text(c, style: AbmType.secondary.copyWith(color: AbmTokens.ink))))
                                          .toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() {
                                            _class = val;
                                            _page = 1;
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                  // Shift filter — splits a two-batch class (e.g. Evening / Morning)
                                  _HifzSegmented(
                                    options: const [
                                      ('All', 'All Shifts'),
                                      ('Shift-1', 'Shift-1'),
                                      ('Shift-2', 'Shift-2'),
                                    ],
                                    selected: _shift,
                                    onSelected: (v) => setState(() {
                                      _shift = v;
                                      _page = 1;
                                    }),
                                  ),
                                  // Status filter
                                  _HifzSegmented(
                                    options: const [
                                      ('All', 'All Students'),
                                      ('Logged', 'Logged'),
                                      ('Pending', 'Pending'),
                                    ],
                                    selected: _statusFilter,
                                    onSelected: (v) => setState(() {
                                      _statusFilter = v;
                                      _page = 1;
                                    }),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: AbmTokens.s16),

                        // Results header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                totalCount == 0
                                    ? 'No students found'
                                    : 'Showing ${startIndex + 1}–$endIndex of $totalCount Students',
                                style: AbmType.name,
                              ),
                            ),
                            if (_class != 'All') ...[
                              const SizedBox(width: AbmTokens.s8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                                decoration: const BoxDecoration(
                                  color: AbmTokens.brandSoft,
                                  borderRadius: AbmTokens.br8,
                                ),
                                child: Text(
                                  'Class: $_class',
                                  style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: AbmTokens.s12),

                        if (filtered.isEmpty)
                          const AbmEmpty(
                            icon: LucideIcons.users,
                            title: 'No matching students',
                            message: 'Try clearing search or picking another class filter.',
                          )
                        else ...[
                          for (final s in pagedStudents) ...[
                            _RosterRow(
                              student: s,
                              record: byStudent[s.id],
                              onTap: () => _openLogSheet(s, byStudent[s.id]),
                            ),
                            const SizedBox(height: AbmTokens.s12),
                          ],
                          if (totalPages > 1) ...[
                            const SizedBox(height: AbmTokens.s12),
                            Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: _HifzPaginationBar(
                                  page: effectivePage,
                                  totalPages: totalPages,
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
                                'Showing ${startIndex + 1}–$endIndex of $totalCount students · $_pageSize per page',
                                style: AbmType.secondary,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  );
                },
                loading: () => const AbmListSkeleton(rows: 8),
                error: (e, _) => AbmError(
                  message: friendlyErrorMessage(e),
                  onRetry: () => ref.invalidate(_hifzRosterProvider(_class)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLogSheet(StudentModel student, HifzRecord? existing) async {
    final saved = await showAbmSheet<bool>(
      context,
      title: "Today's entry — ${student.fullName}",
      child: _HifzLogSheet(student: student, existing: existing),
    );
    if (saved == true) {
      ref.invalidate(classHifzTodayProvider(_class));
      ref.invalidate(studentHifzProvider(student.id));
    }
  }
}

/// A compact, brand-tinted "Reset" label used beside the search field.
class _ResetLabel extends StatelessWidget {
  const _ResetLabel();
  @override
  Widget build(BuildContext context) =>
      Text('Reset', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600));
}

/// A small token segmented control: pill buttons sharing a filled track.
/// [options] are (value, label) pairs; [onSelected] fires with the value.
class _HifzSegmented extends StatelessWidget {
  const _HifzSegmented({required this.options, required this.selected, required this.onSelected});
  final List<(String, String)> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options)
            AbmPressable(
              onTap: () => onSelected(value),
              haptic: true,
              semanticLabel: label,
              borderRadius: AbmTokens.br8,
              child: AnimatedContainer(
                duration: AbmTokens.fast,
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 6),
                decoration: BoxDecoration(
                  color: value == selected ? AbmTokens.brand : Colors.transparent,
                  borderRadius: AbmTokens.br8,
                ),
                child: Text(
                  label,
                  style: AbmType.tiny.copyWith(
                    color: value == selected ? AbmTokens.onBrand : AbmTokens.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Token-pure page navigation: first · prev · "Page X of Y" · next · last.
class _HifzPaginationBar extends StatelessWidget {
  const _HifzPaginationBar({required this.page, required this.totalPages, required this.onPage});
  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;

  Widget _btn(IconData icon, bool enabled, int target, String tip) {
    final color = enabled ? AbmTokens.brand : AbmTokens.muted.withValues(alpha: 0.35);
    return Tooltip(
      message: tip,
      child: AbmPressable(
        onTap: enabled ? () => onPage(target) : null,
        semanticLabel: enabled ? tip : null,
        borderRadius: AbmTokens.br8,
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: color)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPrev = page > 1;
    final canNext = page < totalPages;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _btn(LucideIcons.chevronsLeft, canPrev, 1, 'First page'),
          _btn(LucideIcons.chevronLeft, canPrev, page - 1, 'Previous'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
            child: Text('Page $page of ${totalPages < 1 ? 1 : totalPages}', style: AbmType.name),
          ),
          _btn(LucideIcons.chevronRight, canNext, page + 1, 'Next'),
          _btn(LucideIcons.chevronsRight, canNext, totalPages, 'Last page'),
        ],
      ),
    );
  }
}

class _HifzKpiCard extends StatelessWidget {
  const _HifzKpiCard({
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
                  color: color.withValues(alpha: 0.1),
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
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

class _RosterRow extends StatelessWidget {
  const _RosterRow({required this.student, required this.record, required this.onTap});
  final StudentModel student;
  final HifzRecord? record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final logged = record != null;

    return AbmPressable(
      onTap: onTap,
      semanticLabel: student.fullName,
      borderRadius: AbmTokens.br12,
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s12),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(
              color: logged ? AbmTokens.success.withValues(alpha: 0.3) : AbmTokens.hairline),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          // Tighten: cluster the row content so the status/Log-entry action
          // doesn't strand far from the student's name on wide monitors.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
            child: Row(
          children: [
            AbmAvatar(
              name: student.fullName,
              radius: 20,
              tint: logged ? AbmTokens.success : AbmTokens.brand,
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          student.fullName,
                          style: AbmType.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (student.classroom.isNotEmpty) ...[
                        const SizedBox(width: AbmTokens.s4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brandSoft,
                            borderRadius: AbmTokens.br8,
                          ),
                          child: Text(
                            student.classroom,
                            style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AbmTokens.s4),
                  if (logged)
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                          decoration: const BoxDecoration(
                            color: AbmTokens.successSoft,
                            borderRadius: AbmTokens.br8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.bookOpen, size: 11, color: AbmTokens.success),
                              const SizedBox(width: AbmTokens.s4),
                              Text(
                                record!.sabaqLabel == '—' ? 'Entry recorded' : record!.sabaqLabel,
                                style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                        if (record!.murajaLabel != '—')
                          Text("Muraja'ah: ${record!.murajaLabel}", style: AbmType.secondary),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(color: AbmTokens.warning, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Text('Not logged today', style: AbmType.secondary),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(width: AbmTokens.s8),
            if (logged) ...[
              if (record!.quality.isNotEmpty)
                AbmStatusPill(label: record!.quality, color: qualityColor(record!.quality)),
              const SizedBox(width: AbmTokens.s4),
              AbmIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit Today Entry',
                onTap: onTap,
              ),
            ] else
              AbmPressable(
                onTap: onTap,
                haptic: true,
                semanticLabel: 'Log entry',
                borderRadius: AbmTokens.br8,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.plus, size: 14, color: AbmTokens.brand),
                      const SizedBox(width: AbmTokens.s4),
                      Text('Log entry', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
          ],
        ),
          ),
        ),
      ),
    );
  }
}

class _HifzLogSheet extends ConsumerStatefulWidget {
  const _HifzLogSheet({required this.student, this.existing});
  final StudentModel student;
  final HifzRecord? existing;

  @override
  ConsumerState<_HifzLogSheet> createState() => _HifzLogSheetState();
}

class _HifzLogSheetState extends ConsumerState<_HifzLogSheet> {
  late final _surah = TextEditingController(text: widget.existing?.sabaqSurah ?? '');
  late final _from = TextEditingController(text: widget.existing?.sabaqFrom ?? '');
  late final _to = TextEditingController(text: widget.existing?.sabaqTo ?? '');
  late final _mSurah = TextEditingController(text: widget.existing?.murajaSurah ?? '');
  late final _mFrom = TextEditingController(text: widget.existing?.murajaFrom ?? '');
  late final _mTo = TextEditingController(text: widget.existing?.murajaTo ?? '');
  late final _sabqi = TextEditingController(text: widget.existing?.sabqi ?? '');
  late final _manzil = TextEditingController(text: widget.existing?.manzil ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes ?? '');
  late final _remarks = TextEditingController(text: widget.existing?.lastRemarks ?? '');
  late String _quality = widget.existing?.quality ?? '';
  late String _mQuality = widget.existing?.murajaQuality ?? '';
  bool _saving = false;

  @override
  void dispose() {
    _surah.dispose();
    _from.dispose();
    _to.dispose();
    _mSurah.dispose();
    _mFrom.dispose();
    _mTo.dispose();
    _sabqi.dispose();
    _manzil.dispose();
    _notes.dispose();
    _remarks.dispose();
    super.dispose();
  }

  // Taqdeer (التقدير) chips, reused for Hifz and Muraja'ah.
  Widget _taqdeerChips(String current, ValueChanged<String> onPick) {
    return Wrap(
      spacing: AbmTokens.s8,
      runSpacing: AbmTokens.s8,
      children: _qualityOptions.map((q) {
        final sel = current == q;
        final c = qualityColor(q);
        return AbmPressable(
          onTap: () => onPick(sel ? '' : q),
          semanticLabel: q,
          borderRadius: AbmTokens.brFull,
          child: AnimatedContainer(
            duration: AbmTokens.fast,
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
            decoration: BoxDecoration(
              color: sel ? c.withValues(alpha: 0.15) : AbmTokens.fill,
              borderRadius: AbmTokens.brFull,
              border: Border.all(color: sel ? c.withValues(alpha: 0.5) : Colors.transparent),
            ),
            child: Text(
              q,
              style: AbmType.tiny.copyWith(
                color: sel ? c : AbmTokens.muted,
                fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(hifzRepositoryProvider).upsert(
            studentId: widget.student.id,
            sabaqSurah: _surah.text.trim(),
            sabaqFrom: _from.text.trim(),
            sabaqTo: _to.text.trim(),
            murajaSurah: _mSurah.text.trim(),
            murajaFrom: _mFrom.text.trim(),
            murajaTo: _mTo.text.trim(),
            murajaQuality: _mQuality,
            sabqi: _sabqi.text.trim(),
            manzil: _manzil.text.trim(),
            quality: _quality,
            notes: _notes.text.trim(),
            lastRemarks: _remarks.text.trim(),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Hifz (new memorization) ──────────────────────────────────────
          Text('الحفظ · New memorization', style: AbmType.name.copyWith(color: AbmTokens.brand)),
          const SizedBox(height: AbmTokens.s8),
          ABMTextField(label: 'Surah', hint: 'e.g. Al-Baqarah', controller: _surah),
          const SizedBox(height: AbmTokens.s12),
          Row(children: [
            Expanded(child: ABMTextField(label: 'From ayah', hint: 'e.g. 1', controller: _from)),
            const SizedBox(width: AbmTokens.s12),
            Expanded(child: ABMTextField(label: 'To ayah', hint: 'e.g. 20', controller: _to)),
          ]),
          const SizedBox(height: AbmTokens.s12),
          Text('Taqdeer (grade)', style: AbmType.secondary),
          const SizedBox(height: AbmTokens.s8),
          _taqdeerChips(_quality, (v) => setState(() => _quality = v)),
          const SizedBox(height: AbmTokens.s16),

          // ── Muraja'ah (revision) — now structured, not just a Juz ─────────
          Text("المراجعة · Revision", style: AbmType.name.copyWith(color: AbmTokens.brand)),
          const SizedBox(height: AbmTokens.s8),
          ABMTextField(label: 'Surah', hint: 'e.g. Al-Baqarah', controller: _mSurah),
          const SizedBox(height: AbmTokens.s12),
          Row(children: [
            Expanded(child: ABMTextField(label: 'From ayah', hint: 'e.g. 1', controller: _mFrom)),
            const SizedBox(width: AbmTokens.s12),
            Expanded(child: ABMTextField(label: 'To ayah', hint: 'e.g. 48', controller: _mTo)),
          ]),
          const SizedBox(height: AbmTokens.s12),
          Text('Taqdeer (grade)', style: AbmType.secondary),
          const SizedBox(height: AbmTokens.s8),
          _taqdeerChips(_mQuality, (v) => setState(() => _mQuality = v)),
          const SizedBox(height: AbmTokens.s8),

          // Legacy Juz-style revision, optional and collapsed by default.
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AbmTokens.s8),
              title: Text('Juz-style revision (optional)', style: AbmType.secondary),
              children: [
                ABMTextField(label: 'Sabqi (recent)', hint: 'e.g. Juz 3–4', controller: _sabqi),
                const SizedBox(height: AbmTokens.s12),
                ABMTextField(label: 'Manzil (old)', hint: 'e.g. Juz 1–2', controller: _manzil),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s8),
          ABMTextField(label: 'Notes', hint: 'e.g. absent, needs repeat…', controller: _notes, maxLines: 2),
          const SizedBox(height: AbmTokens.s12),
          ABMTextField(label: 'Last remarks', hint: 'Closing remarks for the day…', controller: _remarks, maxLines: 2),
          const SizedBox(height: AbmTokens.s24),
          AbmButton(
            label: _saving ? 'Saving…' : 'Save entry',
            onPressed: _saving ? null : _save,
            expand: true,
          ),
          const SizedBox(height: AbmTokens.s8),
        ],
      ),
    );
  }
}
