import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart' show AbmPaginationBar;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

final progressReportsProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final instituteId = ref.watch(selectedInstituteProvider).id;
  final res = await dio.get('/progress-reports', queryParameters: {
    'instituteId': instituteId,
  });
  return res.data as List<dynamic>;
});

class ProgressReportListScreen extends ConsumerStatefulWidget {
  const ProgressReportListScreen({super.key});

  @override
  ConsumerState<ProgressReportListScreen> createState() => _ProgressReportListScreenState();
}

class _ProgressReportListScreenState extends ConsumerState<ProgressReportListScreen> {
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  String? _selectedGrade;
  String? _selectedTerm;
  String _selectedShift = 'All'; // 'All', 'Shift-1', 'Shift-2'
  String _selectedStatus = 'All'; // 'All', 'Passed', 'Failed'
  int _page = 1;
  static const int _pageSize = 8;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(progressReportsProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Progress Reports',
        subtitle: 'View, filter, and manage student academic progress records',
        actions: [
          AbmIconButton(
            icon: LucideIcons.plus,
            tooltip: 'New Report',
            onTap: () {
              context.push(RouteNames.addProgressReport).then((_) {
                ref.invalidate(progressReportsProvider);
              });
            },
          ),
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh Reports',
            onTap: () => ref.invalidate(progressReportsProvider),
          ),
        ],
      ),
      body: reportsAsync.when(
        loading: () => const AbmListSkeleton(rows: 6),
        error: (e, _) => AbmError(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(progressReportsProvider),
        ),
        data: (allReports) {
          // Collect distinct classrooms and terms for filter dropdowns
          final gradesSet = <String>{};
          final termsSet = <String>{};
          int passedCount = 0;
          int failedCount = 0;
          int shift1Count = 0;
          int shift2Count = 0;

          for (final item in allReports) {
            final r = item as Map<String, dynamic>;
            final studentData = r['studentId'];
            if (studentData is Map && studentData['grade'] != null) {
              final g = studentData['grade'].toString().trim();
              if (g.isNotEmpty) gradesSet.add(g);
            }
            if (r['term'] != null && r['term'].toString().trim().isNotEmpty) {
              termsSet.add(r['term'].toString().trim());
            }

            final shiftRaw = (studentData is Map ? studentData['shift'] : null)?.toString() ?? (r['shift']?.toString() ?? '');
            final normalizedShift = shiftRaw.replaceAll(' ', '-').toLowerCase();
            if (normalizedShift.contains('1')) {
              shift1Count++;
            } else if (normalizedShift.contains('2')) {
              shift2Count++;
            }

            // Determine status
            final status = (r['evaluationStatus'] ?? 'Passed').toString().toLowerCase();
            if (status == 'passed') {
              passedCount++;
            } else {
              failedCount++;
            }
          }

          final distinctGrades = gradesSet.toList()..sort();
          final distinctTerms = termsSet.toList()..sort();

          // Apply live search & filters
          final filtered = allReports.where((item) {
            final r = item as Map<String, dynamic>;
            final studentData = r['studentId'];
            final studentName = (studentData is Map ? studentData['fullName'] : null)?.toString() ?? '';
            final admNo = (studentData is Map ? studentData['studentId'] : null)?.toString() ?? '';
            final grade = (studentData is Map ? studentData['grade'] : null)?.toString() ?? '';
            final term = (r['term'] ?? '').toString();
            final remarks = (r['remarks'] ?? '').toString();
            final gradesList = (r['grades'] as List?) ?? [];
            final subjectsText = gradesList.map((g) => (g['subject'] ?? '').toString()).join(' ');

            // Search match
            final matchesSearch = _searchQuery.isEmpty ||
                studentName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                admNo.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                remarks.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                subjectsText.toLowerCase().contains(_searchQuery.toLowerCase());

            // Grade filter
            final matchesGrade = _selectedGrade == null || grade.toLowerCase() == _selectedGrade!.toLowerCase();

            // Shift filter
            final studentShift = (studentData is Map ? studentData['shift'] : null)?.toString() ?? (r['shift']?.toString() ?? '');
            final matchesShift = _selectedShift == 'All' ||
                studentShift.toLowerCase() == _selectedShift.toLowerCase() ||
                studentShift.replaceAll(' ', '-').toLowerCase() == _selectedShift.replaceAll(' ', '-').toLowerCase();

            // Term filter
            final matchesTerm = _selectedTerm == null || term.toLowerCase() == _selectedTerm!.toLowerCase();

            // Status filter
            final status = (r['evaluationStatus'] ?? 'Passed').toString().toLowerCase();
            final matchesStatus = _selectedStatus == 'All' ||
                (_selectedStatus == 'Passed' && status == 'passed') ||
                (_selectedStatus == 'Failed' && status != 'passed');

            return matchesSearch && matchesGrade && matchesShift && matchesTerm && matchesStatus;
          }).toList();

          final passRate = allReports.isNotEmpty ? ((passedCount / allReports.length) * 100).toInt() : 0;

          // Pagination calculations
          final totalCount = filtered.length;
          final totalPages = totalCount == 0 ? 1 : (totalCount / _pageSize).ceil();
          final effectivePage = _page.clamp(1, totalPages);
          final startIndex = totalCount == 0 ? 0 : (effectivePage - 1) * _pageSize;
          final endIndex = (startIndex + _pageSize).clamp(0, totalCount);
          final pagedItems = totalCount == 0 ? <dynamic>[] : filtered.sublist(startIndex, endIndex);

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
                      _ProgressKpiCard(
                        title: 'Total Reports Filed',
                        value: '${allReports.length}',
                        subtext: '${distinctGrades.length} classes evaluated',
                        icon: LucideIcons.fileText,
                        color: AbmTokens.brand,
                        badge: 'Shift-1: $shift1Count · Shift-2: $shift2Count',
                      ),
                      _ProgressKpiCard(
                        title: 'Passed Evaluations',
                        value: '$passedCount',
                        subtext: '$passRate% overall success rate',
                        icon: LucideIcons.checkCircle2,
                        color: AbmTokens.success,
                        badge: '$passRate% Pass Rate',
                      ),
                      _ProgressKpiCard(
                        title: 'Needs Attention',
                        value: '$failedCount',
                        subtext: 'Requires remedial follow-up',
                        icon: LucideIcons.alertCircle,
                        color: AbmTokens.danger,
                        badge: failedCount == 0 ? 'Zero Backlogs' : '$failedCount Retakes',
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

                // Filter & Search Toolbar
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: BoxDecoration(
                    color: AbmTokens.canvas,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Search row
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 44,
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
                                  hintText: 'Search by student name, admission ID, subject, or remarks...',
                                  hintStyle: AbmType.secondary,
                                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 12),
                                ),
                              ),
                            ),
                          ),
                          if (_searchQuery.isNotEmpty || _selectedGrade != null || _selectedShift != 'All' || _selectedTerm != null || _selectedStatus != 'All') ...[
                            const SizedBox(width: AbmTokens.s8),
                            AbmButton(
                              label: 'Reset',
                              kind: AbmButtonKind.text,
                              icon: LucideIcons.rotateCcw,
                              onPressed: () {
                                setState(() {
                                  _searchQuery = '';
                                  _selectedGrade = null;
                                  _selectedShift = 'All';
                                  _selectedTerm = null;
                                  _selectedStatus = 'All';
                                  _page = 1;
                                });
                              },
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: AbmTokens.s12),

                      // Dropdown filters row
                      Wrap(
                        spacing: AbmTokens.s12,
                        runSpacing: AbmTokens.s8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Class / Grade filter
                          SizedBox(
                            width: 175,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _selectedGrade,
                              isExpanded: true,
                              decoration: _filterDec('Class / Grade', LucideIcons.graduationCap),
                              items: [
                                DropdownMenuItem(value: null, child: Text('All Classes', style: AbmType.secondary, overflow: TextOverflow.ellipsis)),
                                ...distinctGrades.map((g) => DropdownMenuItem(value: g, child: Text(g, style: AbmType.secondary, overflow: TextOverflow.ellipsis))),
                              ],
                              onChanged: (val) => setState(() {
                                _selectedGrade = val;
                                _page = 1;
                              }),
                            ),
                          ),

                          // Shift filter
                          SizedBox(
                            width: 190,
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedShift,
                              isExpanded: true,
                              decoration: _filterDec('Shift', LucideIcons.clock),
                              items: [
                                DropdownMenuItem(value: 'All', child: Text('All Shifts', style: AbmType.secondary, overflow: TextOverflow.ellipsis)),
                                DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1 (Morning)', style: AbmType.secondary, overflow: TextOverflow.ellipsis)),
                                DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2 (Evening)', style: AbmType.secondary, overflow: TextOverflow.ellipsis)),
                              ],
                              onChanged: (val) => setState(() {
                                _selectedShift = val ?? 'All';
                                _page = 1;
                              }),
                            ),
                          ),

                          // Term filter
                          SizedBox(
                            width: 170,
                            child: DropdownButtonFormField<String?>(
                              initialValue: _selectedTerm,
                              isExpanded: true,
                              decoration: _filterDec('Evaluation Term', LucideIcons.calendar),
                              items: [
                                DropdownMenuItem(value: null, child: Text('All Terms', style: AbmType.secondary, overflow: TextOverflow.ellipsis)),
                                ...distinctTerms.map((t) => DropdownMenuItem(value: t, child: Text(t, style: AbmType.secondary, overflow: TextOverflow.ellipsis))),
                              ],
                              onChanged: (val) => setState(() {
                                _selectedTerm = val;
                                _page = 1;
                              }),
                            ),
                          ),

                          // Status filter pills
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: [
                              AbmChip(
                                label: 'All Results',
                                selected: _selectedStatus == 'All',
                                onTap: () => setState(() {
                                  _selectedStatus = 'All';
                                  _page = 1;
                                }),
                              ),
                              AbmChip(
                                label: 'Passed',
                                selected: _selectedStatus == 'Passed',
                                onTap: () => setState(() {
                                  _selectedStatus = 'Passed';
                                  _page = 1;
                                }),
                              ),
                              AbmChip(
                                label: 'Failed',
                                selected: _selectedStatus == 'Failed',
                                onTap: () => setState(() {
                                  _selectedStatus = 'Failed';
                                  _page = 1;
                                }),
                              ),
                            ],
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
                            ? 'Progress Records (0)'
                            : 'Progress Records ($totalCount) · Showing ${startIndex + 1}–$endIndex',
                        style: AbmType.name,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Wrap(
                      spacing: AbmTokens.s8,
                      children: [
                        if (_selectedGrade != null)
                          AbmStatusPill(label: 'Class: $_selectedGrade', color: AbmTokens.brand),
                        if (_selectedShift != 'All')
                          AbmStatusPill(
                            label: _selectedShift == 'Shift-1' ? 'Shift-1 (Morning)' : 'Shift-2 (Evening)',
                            color: AbmTokens.warning,
                          ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: AbmTokens.s12),

                if (filtered.isEmpty)
                  AbmEmpty(
                    icon: LucideIcons.fileSearch,
                    title: 'No matching progress reports',
                    message: 'Try adjusting your search query, class, or term filters.',
                    actionLabel: 'Add Progress Report',
                    onAction: () {
                      context.push(RouteNames.addProgressReport).then((_) {
                        ref.invalidate(progressReportsProvider);
                      });
                    },
                  )
                else ...[
                  for (final item in pagedItems) ...[
                    _buildReportCard(context, ref, item as Map<String, dynamic>),
                    const SizedBox(height: AbmTokens.s12),
                  ],
                  if (totalPages > 1) ...[
                    const SizedBox(height: AbmTokens.s12),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: AbmPaginationBar(
                          page: effectivePage,
                          totalPages: totalPages,
                          total: totalCount,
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
                        'Showing ${startIndex + 1}–$endIndex of $totalCount reports · $_pageSize per page',
                        style: AbmType.secondary,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          context.push(RouteNames.addProgressReport).then((_) {
            ref.invalidate(progressReportsProvider);
          });
        },
        backgroundColor: AbmTokens.brand,
        foregroundColor: AbmTokens.onBrand,
        icon: const Icon(LucideIcons.plus),
        label: Text('Add Report', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
      ),
    );
  }

  InputDecoration _filterDec(String label, IconData icon) => InputDecoration(
        isDense: true,
        labelText: label,
        labelStyle: AbmType.secondary,
        filled: true,
        fillColor: AbmTokens.fill,
        prefixIcon: Icon(icon, size: 16, color: AbmTokens.muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
        border: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: const BorderSide(color: AbmTokens.brand),
        ),
      );

  Widget _buildReportCard(BuildContext context, WidgetRef ref, Map<String, dynamic> report) {
    final studentData = report['studentId'];

    // Resolve student info safely
    String studentName = 'Student';
    String studentGrade = 'No Class';
    String studentAdm = '';
    String studentShift = '';

    if (studentData is Map) {
      studentName = studentData['fullName']?.toString() ?? 'Student';
      studentGrade = studentData['grade']?.toString() ?? 'Class';
      studentAdm = studentData['studentId']?.toString() ?? '';
      studentShift = studentData['shift']?.toString() ?? '';
    }
    if (studentShift.isEmpty && report['shift'] != null) {
      studentShift = report['shift'].toString();
    }

    final term = (report['term'] ?? 'Term').toString();
    final academicYear = (report['academicYear'] ?? '').toString();
    final remarks = (report['remarks'] ?? '').toString().trim();
    final grades = (report['grades'] as List?) ?? [];

    // Calculate marks summary
    double totalMark = 0;
    for (final g in grades) {
      totalMark += ((g['mark'] as num?) ?? 0).toDouble();
    }
    final avgMark = grades.isNotEmpty ? (totalMark / grades.length) : 0.0;
    final isPassed = avgMark >= 50;
    final statusText = isPassed ? 'PASSED' : 'FAILED';

    final reportId = report['_id']?.toString() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AbmTokens.br12,
          onTap: () {
            context.push(RouteNames.editProgressReport, extra: report).then((_) {
              ref.invalidate(progressReportsProvider);
            });
          },
          child: Padding(
            padding: const EdgeInsets.all(AbmTokens.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: Student avatar, name, grade badge, status pill & popup
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 460;
                    final resultPill = AbmStatusPill(
                      label: '$statusText · ${avgMark.toStringAsFixed(1)}%',
                      color: isPassed ? AbmTokens.success : AbmTokens.danger,
                      icon: isPassed ? LucideIcons.check : LucideIcons.x,
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AbmAvatar(name: studentName, radius: 22),
                        const SizedBox(width: AbmTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(studentName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: AbmTokens.s4),
                              Wrap(
                                spacing: AbmTokens.s8,
                                runSpacing: AbmTokens.s4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  AbmStatusPill(label: studentGrade, color: AbmTokens.brand),
                                  if (studentShift.isNotEmpty)
                                    AbmStatusPill(
                                      label: studentShift,
                                      color: studentShift.toLowerCase().contains('1') ? AbmTokens.warning : AbmTokens.brand,
                                      icon: LucideIcons.clock,
                                    ),
                                  if (compact) resultPill,
                                  if (studentAdm.isNotEmpty)
                                    Text('Adm: $studentAdm', style: AbmType.secondary),
                                  if (academicYear.isNotEmpty)
                                    Text('· $academicYear', style: AbmType.secondary),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (!compact) ...[
                          const SizedBox(width: AbmTokens.s8),
                          resultPill,
                        ],
                        PopupMenuButton<String>(
                          icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                          onSelected: (val) {
                            if (val == 'edit') {
                              context.push(RouteNames.editProgressReport, extra: report).then((_) {
                                ref.invalidate(progressReportsProvider);
                              });
                            } else if (val == 'delete' && reportId.isNotEmpty) {
                              _deleteReport(context, ref, reportId, studentName);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'edit', child: Text('Edit Report', style: AbmType.body)),
                            PopupMenuItem(value: 'delete', child: Text('Delete Report', style: AbmType.body.copyWith(color: AbmTokens.danger))),
                          ],
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: AbmTokens.s12),
                const AbmHairline(),
                const SizedBox(height: AbmTokens.s12),

                // Evaluation Term & Subject Chips row
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AbmStatusPill(label: term, color: AbmTokens.muted, icon: LucideIcons.calendar),
                    Text('${grades.length} Subjects Evaluated', style: AbmType.tiny),
                  ],
                ),

                const SizedBox(height: AbmTokens.s8),

                // Subject Scores visual chips
                if (grades.isNotEmpty)
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: grades.map((g) {
                      final sName = (g['subject'] ?? '').toString();
                      final sMark = (g['mark'] ?? 0).toString();
                      final sGrade = (g['grade'] ?? '').toString();
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                        decoration: const BoxDecoration(
                          color: AbmTokens.fill,
                          borderRadius: AbmTokens.br8,
                        ),
                        child: Text(
                          '$sName: $sMark ${sGrade.isNotEmpty ? "($sGrade)" : ""}',
                          style: AbmType.tiny.copyWith(color: AbmTokens.ink),
                        ),
                      );
                    }).toList(),
                  ),

                if (remarks.isNotEmpty) ...[
                  const SizedBox(height: AbmTokens.s12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                    decoration: const BoxDecoration(
                      color: AbmTokens.fill,
                      borderRadius: AbmTokens.br8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.quote, size: 12, color: AbmTokens.muted),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          child: Text(
                            remarks,
                            style: AbmType.secondary.copyWith(fontStyle: FontStyle.italic),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteReport(BuildContext context, WidgetRef ref, String id, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r12)),
        title: Text('Delete Progress Report?', style: AbmType.section),
        content: Text('Delete progress report for "$name"? This cannot be undone.', style: AbmType.body),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          AbmButton(label: 'Delete', danger: true, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(dioProvider).delete('/progress-reports/$id');
        ref.invalidate(progressReportsProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report deleted successfully')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
        }
      }
    }
  }
}

class _ProgressKpiCard extends StatelessWidget {
  const _ProgressKpiCard({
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
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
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
                child: Icon(icon, color: color, size: 16),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: AbmTokens.brFull,
                  ),
                  child: Text(
                    badge,
                    style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Text(value, style: AbmType.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(title, style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 1),
          Text(subtext, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
