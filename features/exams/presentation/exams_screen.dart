import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/utils/file_export_helper.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/exams/data/exam_repository.dart';
import 'package:abm_madrasa/features/exams/presentation/report_card_pdf.dart';
import 'package:abm_madrasa/features/students/data/student_portal_repository.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/features/teachers/domain/teacher_model.dart';
import 'package:abm_madrasa/features/teachers/presentation/teacher_controller.dart';
import 'package:abm_madrasa/shared/widgets/abm_button.dart';
import 'package:abm_madrasa/shared/widgets/abm_page_header.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

Color gradeColor(BuildContext context, String g) {
  final c = context.colors;
  if (g == 'A+' || g == 'A') return c.green;
  if (g == 'B' || g == 'C') return c.primary;
  if (g == 'D') return c.warning;
  return c.red;
}

const List<String> kStandardExamHeadings = [
  'Class Test 1',
  'Half-Yearly Exams',
  'Class Test 2',
  'Final Exams',
];

Color getExamGroupColor(String groupName) {
  final lower = groupName.toLowerCase();
  if (lower.contains('test 1')) return const Color(0xFF2563EB); // Royal Blue
  if (lower.contains('half-yearly') || lower.contains('mid-term') || lower.contains('term 1')) {
    return const Color(0xFF059669); // Emerald
  }
  if (lower.contains('test 2')) return const Color(0xFF7C3AED); // Violet
  if (lower.contains('final') || lower.contains('annual') || lower.contains('term 2')) {
    return const Color(0xFFD97706); // Amber
  }
  return const Color(0xFF0D9488); // Teal
}

IconData getExamGroupIcon(String groupName) {
  final lower = groupName.toLowerCase();
  if (lower.contains('test 1')) return LucideIcons.fileCheck2;
  if (lower.contains('half-yearly') || lower.contains('mid-term')) return LucideIcons.award;
  if (lower.contains('test 2')) return LucideIcons.fileText;
  if (lower.contains('final') || lower.contains('annual')) return LucideIcons.trophy;
  return LucideIcons.bookOpen;
}

class ExamRosterQuery {
  const ExamRosterQuery({required this.classroom, this.shift});
  final String classroom;
  final String? shift;

  @override
  bool operator ==(Object other) =>
      other is ExamRosterQuery && classroom == other.classroom && shift == other.shift;

  @override
  int get hashCode => Object.hash(classroom, shift);
}

final _examRosterProvider =
    FutureProvider.autoDispose.family<List<StudentModel>, ExamRosterQuery>((ref, q) {
  final inst = ref.watch(selectedInstituteProvider).id;
  return ref.read(studentRepositoryProvider).getStudents(
        instituteId: inst,
        classroom: q.classroom,
        shift: (q.shift == null || q.shift == 'All' || q.shift!.isEmpty) ? null : q.shift,
      );
});

class ExamsScreen extends ConsumerWidget {
  const ExamsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    if (user?.role == AppRoles.student) return const _StudentResultsView();
    return const _StaffExamsView();
  }
}

// ─── Student Results View (Hierarchical) ────────────────────────────────────

bool _isHalfYearlyName(String name) {
  final n = name.toLowerCase();
  return n.contains('half') || n.contains('mid-term') || n.contains('term 1');
}

bool _isFinalName(String name) => name.toLowerCase().contains('final');

// Build the student's official card. Pairs the class's Half-Yearly + Final results
// into the combined annual marksheet; for a non-term exam (e.g. a class test) it
// falls back to the single restyled report card.
Future<void> _downloadStudentResultCard({
  required ExamResult result,
  required List<ExamResult> all,
  required String studentName,
  String admissionNumber = '',
  GradeScheme? scheme,
}) async {
  String clsOf(ExamResult r) => r.classroom.isNotEmpty ? r.classroom : (r.exam?.classroom ?? '');
  final cls = clsOf(result);
  final sameClass = all.where((r) => r.exam != null && !r.hold && clsOf(r) == cls).toList();
  ExamResult? ft;
  ExamResult? fe;
  for (final r in sameClass) {
    if (ft == null && _isHalfYearlyName(r.exam!.name)) ft = r;
    if (fe == null && _isFinalName(r.exam!.name)) fe = r;
  }
  // First Term only (no Final yet) → single-term report card; Final present → combined.
  if (fe == null) {
    final r = ft ?? result;
    await printReportCard(exam: r.exam!, result: r, studentName: studentName, admissionNumber: admissionNumber, scheme: scheme);
    return;
  }
  await printAnnualMarksheet(
    studentName: studentName,
    admissionNumber: admissionNumber,
    classroom: cls,
    shift: fe.exam?.shift ?? fe.shift,
    firstTerm: ft != null ? (ft.exam!, ft) : null,
    finalExam: (fe.exam!, fe),
    scheme: scheme,
  );
}

class _StudentResultsView extends ConsumerWidget {
  const _StudentResultsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final typography = context.typography;
    final async = ref.watch(myResultsProvider);
    final user = ref.watch(authControllerProvider).value;
    final portalProfile = ref.watch(studentPortalProvider).value?.profile;
    final studentName = (portalProfile != null && portalProfile.fullName.isNotEmpty)
        ? portalProfile.fullName
        : (user?.username ?? 'Student');
    final admissionNumber = portalProfile?.admissionNumber ?? '';
    final gradeScheme = ref.watch(gradeSchemeProvider).value;
    final passMark = gradeScheme?.passMark ?? 40;

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          ABMPageHeader(
            title: 'My Results',
            subtitle: 'Academic progress and report cards',
            height: context.isMobile ? 160 : 180,
          ),
          Expanded(
            child: async.when(
              data: (results) {
                if (results.isEmpty) {
                  return const AbmEmptyState(
                    icon: LucideIcons.award,
                    title: 'No results yet',
                    message: 'Your exam results will appear here once published by your teachers.',
                  );
                }

                // Overall calculations
                final validResults = results.where((r) => r.maxTotal > 0).toList();
                final overallPct = validResults.isNotEmpty
                    ? (validResults.map((r) => r.percentage).reduce((a, b) => a + b) / validResults.length)
                    : 0.0;

                // Group student results hierarchically by exam name / series
                final grouped = <String, List<ExamResult>>{};
                for (final r in results) {
                  final rawName = r.exam?.name.trim() ?? 'General Exams';
                  String header = rawName;
                  for (final h in kStandardExamHeadings) {
                    if (rawName.toLowerCase().startsWith(h.toLowerCase())) {
                      header = h;
                      break;
                    }
                  }
                  grouped.putIfAbsent(header, () => []).add(r);
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    // Performance Banner
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [colors.primary, colors.primary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: colors.primary.withValues(alpha: 0.25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            padding: const EdgeInsets.all(5),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Image.asset(
                              'assets/images/abm_logo.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  Icon(LucideIcons.graduationCap, color: colors.primary, size: 26),
                            ),
                          ),
                          const Gap(16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  studentName,
                                  style: typography.bodyLargeSemiBold.copyWith(color: Colors.white),
                                ),
                                const Gap(2),
                                Text(
                                  admissionNumber.isNotEmpty
                                      ? 'ID: $admissionNumber · ${results.length} evaluations published across ${grouped.length} exam cycles'
                                      : '${results.length} evaluations published across ${grouped.length} exam cycles',
                                  style: typography.bodySmall.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${overallPct.toStringAsFixed(1)}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Overall Avg',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Gap(20),

                    // Hierarchical Exam Sections
                    ...grouped.entries.map((entry) {
                      final headerTitle = entry.key;
                      final headerResults = entry.value;
                      final themeColor = getExamGroupColor(headerTitle);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 4,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: themeColor,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const Gap(8),
                              Icon(getExamGroupIcon(headerTitle), size: 16, color: themeColor),
                              const Gap(6),
                              Text(
                                headerTitle,
                                style: typography.bodyLargeSemiBold.copyWith(color: colors.textPrimary),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: themeColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${headerResults.length} Result${headerResults.length > 1 ? 's' : ''}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: themeColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Gap(10),
                          for (final r in headerResults) ...[
                            _StudentResultHierarchicalCard(
                              result: r,
                              passMark: passMark,
                              onDownload: (r.exam == null || r.hold)
                                  ? null
                                  : () async {
                                      var name = studentName;
                                      var admNo = admissionNumber;
                                      if (portalProfile == null) {
                                        try {
                                          final p = (await ref.read(studentPortalProvider.future)).profile;
                                          if (p.fullName.isNotEmpty) name = p.fullName;
                                          admNo = p.admissionNumber;
                                        } catch (_) {}
                                      }
                                      await _downloadStudentResultCard(
                                        result: r,
                                        all: results,
                                        studentName: name,
                                        admissionNumber: admNo,
                                        scheme: gradeScheme,
                                      );
                                    },
                            ),
                            const Gap(12),
                          ],
                          const Gap(12),
                        ],
                      );
                    }),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => AbmErrorView(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(myResultsProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentResultHierarchicalCard extends StatelessWidget {
  const _StudentResultHierarchicalCard({required this.result, this.passMark = 40, this.onDownload});

  final ExamResult result;
  final double passMark;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.typography;
    final exam = result.exam;
    final subjByName = {for (final s in exam?.subjects ?? const <ExamSubject>[]) s.name: s};

    // A held result: show only the hold notice + reason (marks are withheld).
    if (result.hold) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(LucideIcons.pauseCircle, size: 18, color: Color(0xFFB91C1C)),
              const Gap(8),
              Expanded(child: Text(exam?.name ?? 'Exam Evaluation', style: t.bodyLargeSemiBold.copyWith(color: const Color(0xFFB91C1C)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFB91C1C), borderRadius: BorderRadius.circular(6)),
                child: const Text('ON HOLD', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ]),
            const Gap(8),
            Text(
              result.holdReason.isNotEmpty
                  ? 'This result is on hold: ${result.holdReason}'
                  : 'This result is on hold. Please contact the madrasa office.',
              style: t.bodyMedium.copyWith(color: const Color(0xFF991B1B)),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(exam?.name ?? 'Exam Evaluation', style: t.bodyLargeSemiBold),
                    const Gap(2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (result.classroom.isNotEmpty || (exam != null && exam.classroom.isNotEmpty))
                          Text(
                            result.classroom.isNotEmpty ? result.classroom : exam!.classroom,
                            style: t.bodySmall.copyWith(color: colors.textSecondary, fontWeight: FontWeight.w600),
                          ),
                        if (result.shift.isNotEmpty || (exam != null && exam.shift.isNotEmpty))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: (result.shift == 'Shift-2' || exam?.shift == 'Shift-2')
                                  ? const Color(0xFFFAF5FF)
                                  : const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: (result.shift == 'Shift-2' || exam?.shift == 'Shift-2')
                                    ? const Color(0xFFE9D5FF)
                                    : const Color(0xFFBBF7D0),
                              ),
                            ),
                            child: Text(
                              result.shift.isNotEmpty ? result.shift : exam!.shift,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: (result.shift == 'Shift-2' || exam?.shift == 'Shift-2')
                                    ? const Color(0xFF7E22CE)
                                    : const Color(0xFF15803D),
                              ),
                            ),
                          ),
                        if (exam?.term.isNotEmpty == true)
                          Text('· ${exam!.term}', style: t.bodySmall.copyWith(color: colors.textSecondary)),
                      ],
                    ),
                  ],
                ),
              ),
              if (result.maxTotal > 0) ...[
                AbmStatusPill(
                  label: GradeScheme.resultPassed(exam, result, passMark) ? 'PASS' : 'FAIL',
                  color: GradeScheme.resultPassed(exam, result, passMark) ? colors.green : colors.red,
                ),
                const Gap(6),
              ],
              AbmStatusPill(label: result.grade, color: gradeColor(context, result.grade)),
            ],
          ),
          const Gap(14),

          // Total & Percentage row
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Score', style: t.bodySmall.copyWith(color: colors.textSecondary, fontSize: 10)),
                      Text('${result.total} / ${result.maxTotal}', style: t.bodyMediumSemiBold),
                    ],
                  ),
                ),
              ),
              const Gap(10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Percentage', style: t.bodySmall.copyWith(color: colors.textSecondary, fontSize: 10)),
                      Text('${result.percentage}%', style: t.bodyMediumSemiBold),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Subject-wise Marks Breakdown
          if (result.marks.isNotEmpty) ...[
            const Gap(14),
            Text('Subject Breakdown', style: t.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textSecondary)),
            const Gap(8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: result.marks.map((m) {
                final subj = subjByName[m.subject];
                final max = (subj != null && exam != null) ? exam.subjectMaxTotal(subj) : (subj?.maxMarks ?? 100);
                final earned = (subj != null && exam != null && exam.hasInternalFor(subj)) ? m.combined : m.score;
                final pct = max > 0 ? (earned / max) * 100 : 0;
                final subjPass = subj?.effectivePassMark(passMark) ?? passMark;
                final isPassing = pct >= subjPass;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isPassing ? const Color(0xFFF8FAFC) : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isPassing ? colors.border : const Color(0xFFFECACA),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        m.subject,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                      const Gap(6),
                      Text(
                        '$earned/$max (${pct.toStringAsFixed(0)}%)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isPassing ? colors.primary : colors.red,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          if (result.remarks.isNotEmpty) ...[
            const Gap(12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.messageSquare, size: 14, color: Color(0xFFB45309)),
                  const Gap(8),
                  Expanded(
                    child: Text(
                      result.remarks,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const Gap(14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onDownload,
              icon: const Icon(LucideIcons.download, size: 15),
              label: const Text('Download Official Report Card'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Staff Exams View (Hierarchical Exams Structure) ─────────────────────────

class _StaffExamsView extends ConsumerStatefulWidget {
  const _StaffExamsView();

  @override
  ConsumerState<_StaffExamsView> createState() => _StaffExamsViewState();
}

class _StaffExamsViewState extends ConsumerState<_StaffExamsView> {
  final ScrollController _scrollController = ScrollController();
  String _class = 'All';
  String _shift = 'All';
  String _selectedHeaderFilter = 'All';
  String _searchQuery = '';
  final Set<String> _collapsedGroups = <String>{};

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _toggleGroupCollapse(String groupName) {
    setState(() {
      if (_collapsedGroups.contains(groupName)) {
        _collapsedGroups.remove(groupName);
      } else {
        _collapsedGroups.add(groupName);
      }
    });
  }

  void _expandAll(List<String> groups) {
    setState(() => _collapsedGroups.clear());
  }

  bool get _canEditGradeScheme {
    final role = ref.read(authControllerProvider).value?.role;
    return role == AppRoles.headMaster ||
        role == AppRoles.principal ||
        role == AppRoles.itAdmin ||
        role == AppRoles.superAdmin;
  }

  Future<void> _openGradeScheme() async {
    final saved = await showDialog<bool>(context: context, builder: (_) => const _GradeSchemeDialog());
    if (saved == true && mounted) ref.invalidate(gradeSchemeProvider);
  }

  void _collapseAll(List<String> groups) {
    setState(() => _collapsedGroups.addAll(groups));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final classesAsync = ref.watch(classroomControllerProvider);
    final examsAsync = ref.watch(examsListProvider(_class));
    final gradeScheme = ref.watch(gradeSchemeProvider).value;
    final passMark = gradeScheme?.passMark ?? 40;
    final passMarkStr = passMark % 1 == 0 ? '${passMark.toInt()}' : '$passMark';
    // A teacher only manages their own classes. The backend already scopes the exam
    // list to them, so the class filter lists just the classes that appear in their
    // exams; admins/heads keep the full classroom list.
    final isTeacher = ref.watch(authControllerProvider).value?.role == AppRoles.teacher;
    final classroomOptionsRaw = isTeacher
        ? ref.watch(examsListProvider('All')).maybeWhen(
            data: (exams) {
              final names =
                  exams.map((e) => e.classroom).where((c) => c.isNotEmpty).toSet().toList()..sort();
              return <String>['All', ...names];
            },
            orElse: () => <String>['All'],
          )
        : classesAsync.maybeWhen(data: (c) => ['All', ...c.map((e) => e.name)], orElse: () => <String>['All']);
    // Keep the current selection valid even while the list is (re)loading, so the
    // Class dropdown never asserts on a value that's missing from its items.
    final classroomOptions =
        classroomOptionsRaw.contains(_class) ? classroomOptionsRaw : <String>[...classroomOptionsRaw, _class];

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          ABMPageHeader(
            title: 'Exams & Results',
            subtitle: 'Hierarchical Exam Management & Performance Center',
            showBackButton: false,
            compact: true,
            actions: [
              FilledButton.icon(
                onPressed: () => _createExam(),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('New Exam'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (_canEditGradeScheme) ...[
                const Gap(8),
                OutlinedButton.icon(
                  onPressed: _openGradeScheme,
                  icon: const Icon(LucideIcons.graduationCap, color: Colors.white, size: 15),
                  label: Text('Pass: $passMarkStr%', style: const TextStyle(fontSize: 12, color: Colors.white)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
              const Gap(8),
              OutlinedButton.icon(
                onPressed: () => _exportConsolidatedExcel(),
                icon: const Icon(LucideIcons.fileSpreadsheet, color: Colors.white, size: 15),
                label: const Text('Export All (Excel)', style: TextStyle(fontSize: 12, color: Colors.white)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const Gap(8),
              IconButton(
                onPressed: () {
                  ref.invalidate(examsListProvider);
                  ref.invalidate(examsPageProvider);
                },
                icon: const Icon(LucideIcons.refreshCw, color: Colors.white, size: 18),
                tooltip: 'Refresh Exams',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          Expanded(
            child: examsAsync.when(
              data: (allExams) {
                // Filter exams by Shift and Search Query
                final filtered = allExams.where((exam) {
                  final shiftMatch = _shift == 'All' || exam.shift == _shift || exam.shift == 'All';
                  if (!shiftMatch) return false;

                  if (_searchQuery.isEmpty) return true;
                  final q = _searchQuery.toLowerCase();
                  final subjectsStr = exam.subjects.map((s) => '${s.name} ${s.teacher}').join(' ');
                  return exam.name.toLowerCase().contains(q) ||
                      exam.classroom.toLowerCase().contains(q) ||
                      exam.shift.toLowerCase().contains(q) ||
                      exam.term.toLowerCase().contains(q) ||
                      exam.assignedTeacher.toLowerCase().contains(q) ||
                      subjectsStr.toLowerCase().contains(q);
                }).toList();

                // Group hierarchically under distinct headers
                final hierarchicalGroups = <String, List<Exam>>{};

                // First initialize standard headers in clear hierarchical order
                for (final stdHeader in kStandardExamHeadings) {
                  hierarchicalGroups[stdHeader] = [];
                }

                for (final e in filtered) {
                  final rawName = e.name.trim();
                  String matchedHeader = '';
                  for (final stdHeader in kStandardExamHeadings) {
                    if (rawName.toLowerCase().startsWith(stdHeader.toLowerCase())) {
                      matchedHeader = stdHeader;
                      break;
                    }
                  }
                  if (matchedHeader.isNotEmpty) {
                    hierarchicalGroups[matchedHeader]!.add(e);
                  } else {
                    // Custom exam group title
                    hierarchicalGroups.putIfAbsent(rawName, () => []).add(e);
                  }
                }

                // Filter out empty standard headers if not present and no filter applied,
                // but keep those that have items or match filter
                final activeGroups = <String, List<Exam>>{};
                for (final entry in hierarchicalGroups.entries) {
                  if (_selectedHeaderFilter != 'All' && entry.key != _selectedHeaderFilter) {
                    continue;
                  }
                  if (entry.value.isNotEmpty || _selectedHeaderFilter == entry.key) {
                    final sorted = [...entry.value]..sort((a, b) {
                        final clsCmp = a.classroom.compareTo(b.classroom);
                        if (clsCmp != 0) return clsCmp;
                        return a.shift.compareTo(b.shift);
                      });
                    activeGroups[entry.key] = sorted;
                  }
                }

                // KPI Calculations across all exams
                final distinctClasses = <String>{};
                int totalSubjectsCount = 0;
                for (final e in filtered) {
                  if (e.classroom.isNotEmpty) distinctClasses.add(e.classroom);
                  totalSubjectsCount += e.subjects.length;
                }

                return Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
                    children: [
                      // KPI Stat Cards Strip
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth > 700;
                          final kpis = [
                            _ExamKpiCard(
                              title: 'Exam Categories',
                              value: '${activeGroups.length}',
                              subtext: 'Organized hierarchically',
                              icon: LucideIcons.layers,
                              color: const Color(0xFF2563EB),
                              badge: 'Hierarchy',
                            ),
                            _ExamKpiCard(
                              title: 'Class Sections',
                              value: '${distinctClasses.length}',
                              subtext: '${filtered.length} total exam schedules',
                              icon: LucideIcons.graduationCap,
                              color: const Color(0xFF059669),
                              badge: 'Active Classes',
                            ),
                            _ExamKpiCard(
                              title: 'Curriculum Subjects',
                              value: '$totalSubjectsCount',
                              subtext: 'Evaluated across sections',
                              icon: LucideIcons.bookOpen,
                              color: const Color(0xFFD97706),
                              badge: 'Curriculum',
                            ),
                          ];

                          if (isWide) {
                            return Row(
                              children: [
                                for (int i = 0; i < kpis.length; i++) ...[
                                  if (i > 0) const Gap(12),
                                  Expanded(child: kpis[i]),
                                ],
                              ],
                            );
                          }
                          return Column(
                            children: [
                              for (int i = 0; i < kpis.length; i++) ...[
                                if (i > 0) const Gap(8),
                                kpis[i],
                              ],
                            ],
                          );
                        },
                      ),

                      const Gap(14),

                      // Search, Header Navigation Chips & Filters
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.cardBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: colors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Search bar
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                                    decoration: InputDecoration(
                                      hintText: 'Search by exam, class, subject, or assigned teacher...',
                                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                                      filled: true,
                                      fillColor: Colors.white,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    ),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty || _class != 'All' || _shift != 'All' || _selectedHeaderFilter != 'All') ...[
                                  const Gap(8),
                                  TextButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _searchQuery = '';
                                        _class = 'All';
                                        _shift = 'All';
                                        _selectedHeaderFilter = 'All';
                                      });
                                    },
                                    icon: const Icon(LucideIcons.rotateCcw, size: 14),
                                    label: const Text('Reset', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ],
                            ),

                            const Gap(12),

                            // Hierarchy Header Navigation Pills (e.g. Class Test 1, Half-Yearly, Class Test 2, Final Exams)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ChoiceChip(
                                    label: const Text('All Exam Groups', style: TextStyle(fontSize: 11)),
                                    selected: _selectedHeaderFilter == 'All',
                                    onSelected: (sel) {
                                      if (sel) setState(() => _selectedHeaderFilter = 'All');
                                    },
                                    selectedColor: colors.primary.withValues(alpha: 0.15),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  for (final h in kStandardExamHeadings) ...[
                                    const Gap(6),
                                    ChoiceChip(
                                      avatar: Icon(getExamGroupIcon(h), size: 13, color: getExamGroupColor(h)),
                                      label: Text(h, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                      selected: _selectedHeaderFilter == h,
                                      onSelected: (sel) {
                                        setState(() => _selectedHeaderFilter = sel ? h : 'All');
                                      },
                                      selectedColor: getExamGroupColor(h).withValues(alpha: 0.15),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            const Gap(10),

                            // Class and Shift filter row
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 170,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _class,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: 'Class / Grade',
                                      filled: true,
                                      fillColor: Colors.white,
                                      prefixIcon: const Icon(LucideIcons.graduationCap, size: 16),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                    ),
                                    items: classroomOptions
                                        .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12))))
                                        .toList(),
                                    onChanged: (val) {
                                      if (val != null) setState(() => _class = val);
                                    },
                                  ),
                                ),
                                SizedBox(
                                  width: 160,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _shift,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: 'Shift',
                                      filled: true,
                                      fillColor: Colors.white,
                                      prefixIcon: const Icon(LucideIcons.clock, size: 16),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(color: colors.border),
                                      ),
                                    ),
                                    items: const [
                                      DropdownMenuItem(value: 'All', child: Text('All Shifts', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1', style: TextStyle(fontSize: 12))),
                                      DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2', style: TextStyle(fontSize: 12))),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) setState(() => _shift = val);
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const Gap(16),

                      // Section Title & Global Expand/Collapse toolbar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                activeGroups.isEmpty
                                    ? 'No exam groups'
                                    : 'Exam Hierarchy (${activeGroups.length} Categories)',
                                style: typography.bodyMediumSemiBold,
                              ),
                            ],
                          ),
                          if (activeGroups.isNotEmpty)
                            Row(
                              children: [
                                TextButton.icon(
                                  onPressed: () => _expandAll(activeGroups.keys.toList()),
                                  icon: const Icon(LucideIcons.chevronsDown, size: 14),
                                  label: const Text('Expand All', style: TextStyle(fontSize: 11)),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                ),
                                TextButton.icon(
                                  onPressed: () => _collapseAll(activeGroups.keys.toList()),
                                  icon: const Icon(LucideIcons.chevronsUp, size: 14),
                                  label: const Text('Collapse All', style: TextStyle(fontSize: 11)),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                ),
                              ],
                            ),
                        ],
                      ),

                      const Gap(10),

                      if (activeGroups.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(40),
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(LucideIcons.award, size: 36, color: colors.primary),
                              ),
                              const Gap(12),
                              Text('No exams scheduled', style: typography.bodyLargeSemiBold),
                              const Gap(6),
                              Text(
                                'Tap "New Exam" to structure exams under Class Test 1, Half-Yearly, etc.',
                                style: typography.bodySmall.copyWith(color: colors.textSecondary),
                                textAlign: TextAlign.center,
                              ),
                              const Gap(16),
                              FilledButton.icon(
                                onPressed: () => _createExam(),
                                icon: const Icon(LucideIcons.plus, size: 16),
                                label: const Text('Create Exam'),
                                style: FilledButton.styleFrom(backgroundColor: colors.primary),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        // RENDER HIERARCHICAL EXAM GROUPS
                        for (final entry in activeGroups.entries) ...[
                          _HierarchicalExamGroupSection(
                            groupName: entry.key,
                            exams: entry.value,
                            isCollapsed: _collapsedGroups.contains(entry.key),
                            onToggleCollapse: () => _toggleGroupCollapse(entry.key),
                            onAddClassToGroup: () => _createExam(prefilledExamName: entry.key),
                            onExportGroupExcel: entry.value.isEmpty
                                ? null
                                : () => _exportConsolidatedExcel(preselectedGroup: entry.key),
                            onOpenExam: (exam) => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => _ExamMarksScreen(exam: exam)),
                            ),
                            onDeleteExam: (exam) => _deleteExam(exam),
                            onEditExam: (exam) => _editExam(exam),
                          ),
                          const Gap(16),
                        ],
                      ],
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => AbmErrorView(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(examsListProvider),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createExam(),
        backgroundColor: colors.primary,
        icon: const Icon(LucideIcons.plus, color: Colors.white),
        label: const Text('Create exam', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Future<void> _deleteExam(Exam exam) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmActionDialog(
      context,
      title: 'Delete exam',
      message: 'Delete "${exam.name}" (${exam.classroom}) and all student marks?',
      icon: LucideIcons.trash2,
    );
    if (!ok) return;
    try {
      await ref.read(examRepositoryProvider).deleteExam(exam.id);
      ref.invalidate(examsListProvider);
      ref.invalidate(examsPageProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Exam deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _createExam({String? prefilledExamName}) async {
    final classrooms = ref.read(classroomControllerProvider).maybeWhen(data: (c) => c, orElse: () => <ClassroomModel>[]);
    final res = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.cardBackground,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _CreateExamSheet(
        classrooms: classrooms,
        defaultExamName: prefilledExamName,
      ),
    );
    if (res != null && res != false) {
      ref.invalidate(examsListProvider);
      ref.invalidate(examsPageProvider);
    }
  }

  // Edit an existing exam's subjects / max marks / internal caps without
  // deleting and recreating it (which would wipe entered marks). Reuses the
  // create sheet in edit mode → PUT /exams/:id.
  Future<void> _editExam(Exam exam) async {
    final classrooms = ref.read(classroomControllerProvider).maybeWhen(data: (c) => c, orElse: () => <ClassroomModel>[]);
    final res = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.cardBackground,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _CreateExamSheet(
        classrooms: classrooms,
        examToEdit: exam,
      ),
    );
    if (res != null && res != false) {
      ref.invalidate(examsListProvider);
      ref.invalidate(examsPageProvider);
      ref.invalidate(examResultsProvider(exam.id));
    }
  }

  String _groupTitleForExam(Exam exam) {
    final raw = exam.name.trim();
    for (final h in kStandardExamHeadings) {
      if (raw.toLowerCase().startsWith(h.toLowerCase())) return h;
    }
    return raw;
  }

  Future<void> _exportConsolidatedExcel({String? preselectedGroup}) async {
    final messenger = ScaffoldMessenger.of(context);
    final allExams = ref.read(examsListProvider('All')).value ?? ref.read(examsListProvider(_class)).value ?? const <Exam>[];
    if (allExams.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('No exams available to export.')));
      return;
    }

    final availableGroups = <String>{
      for (final e in allExams) _groupTitleForExam(e),
    }.toList()
      ..sort();
    if (availableGroups.isEmpty) return;

    var selectedGroup = preselectedGroup != null && availableGroups.contains(preselectedGroup)
        ? preselectedGroup
        : (availableGroups.contains('Half-Yearly Exams') ? 'Half-Yearly Exams' : availableGroups.first);
    var selectedShift = _shift;
    var selectedStatus = 'All';

    final picked = await showDialog<({String group, String shift, String status})>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Row(
                children: [
                  Icon(LucideIcons.fileSpreadsheet, size: 20),
                  SizedBox(width: 8),
                  Expanded(child: Text('Export Multi-Class Excel Report')),
                ],
              ),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Generates one Excel workbook with Class Summary, a unified All Results sheet, and per-class result tabs. Failing marks are highlighted in red.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const Gap(14),
                    DropdownButtonFormField<String>(
                      initialValue: selectedGroup,
                      decoration: const InputDecoration(
                        labelText: 'Exam Series',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final g in availableGroups) DropdownMenuItem(value: g, child: Text(g)),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedGroup = v);
                      },
                    ),
                    const Gap(12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedShift,
                      decoration: const InputDecoration(
                        labelText: 'Shift Filter',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Shifts (Shift-1 & Shift-2)')),
                        DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1 Only')),
                        DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2 Only')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedShift = v);
                      },
                    ),
                    const Gap(12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedStatus,
                      decoration: const InputDecoration(
                        labelText: 'Student Result Filter',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'All', child: Text('All Students')),
                        DropdownMenuItem(value: 'Passed', child: Text('Passed Only')),
                        DropdownMenuItem(value: 'Failed', child: Text('Failed Only')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedStatus = v);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(
                    ctx,
                    (group: selectedGroup, shift: selectedShift, status: selectedStatus),
                  ),
                  icon: const Icon(LucideIcons.download, size: 16),
                  label: const Text('Download Excel'),
                ),
              ],
            );
          },
        );
      },
    );

    if (picked == null || !mounted) return;

    final targetExams = allExams.where((e) {
      if (_groupTitleForExam(e) != picked.group) return false;
      if (_class != 'All' && e.classroom != _class) return false;
      if (picked.shift != 'All' && e.shift != 'All' && e.shift != picked.shift) return false;
      return true;
    }).toList();

    if (targetExams.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text('No ${picked.group} exams found for ${picked.shift}.')),
      );
      return;
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('Compiling consolidated multi-class Excel report...')),
          ],
        ),
      ),
    );

    try {
      final instId = ref.read(selectedInstituteProvider).id;
      final examRepo = ref.read(examRepositoryProvider);
      final studentRepo = ref.read(studentRepositoryProvider);
      final gradeScheme = ref.read(gradeSchemeProvider).value;

      final studentsFuture = studentRepo.getStudents(
        instituteId: instId,
        shift: picked.shift == 'All' ? null : picked.shift,
      );
      final resultsFuture = Future.wait(targetExams.map((e) => examRepo.getExamResults(e.id)));

      final students = await studentsFuture;
      final resultsList = await resultsFuture;

      final entries = <ConsolidatedExamEntry>[];
      for (int i = 0; i < targetExams.length; i++) {
        final exam = targetExams[i];
        final clsStudents = students.where((s) {
          if (s.classroom != exam.classroom) return false;
          if (exam.shift != 'All' && s.shift != null && s.shift != exam.shift) return false;
          if (picked.shift != 'All' && s.shift != null && s.shift != picked.shift) return false;
          return true;
        }).toList();
        entries.add(ConsolidatedExamEntry(
          exam: exam,
          students: clsStudents,
          results: resultsList[i],
        ));
      }

      if (mounted) Navigator.of(context, rootNavigator: true).pop();

      final bytes = buildConsolidatedExamExcelBytes(
        examGroupTitle: picked.group,
        entries: entries,
        shiftFilter: picked.shift,
        statusFilter: picked.status,
        scheme: gradeScheme,
      );
      if (bytes == null || !mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Nothing to export for that selection.')));
        return;
      }

      final safeName = '${picked.group}_${picked.shift}'.replaceAll(RegExp(r'[^\w\-]+'), '_');
      await exportFileBytes(
        context: context,
        bytes: bytes,
        filename: '${safeName}_Consolidated_Results.xlsx',
        mimeType: kExcelMimeType,
        shareText: '${picked.group} (${picked.shift}) Consolidated Results',
      );
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      messenger.showSnackBar(SnackBar(content: Text('Export failed: ${friendlyErrorMessage(e)}')));
    }
  }
}

// ─── Hierarchical Exam Group Section Component ───────────────────────────────

class _HierarchicalExamGroupSection extends StatelessWidget {
  const _HierarchicalExamGroupSection({
    required this.groupName,
    required this.exams,
    required this.isCollapsed,
    required this.onToggleCollapse,
    required this.onAddClassToGroup,
    this.onExportGroupExcel,
    required this.onOpenExam,
    required this.onDeleteExam,
    this.onEditExam,
  });

  final String groupName;
  final List<Exam> exams;
  final bool isCollapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback onAddClassToGroup;
  final VoidCallback? onExportGroupExcel;
  final ValueChanged<Exam> onOpenExam;
  final ValueChanged<Exam> onDeleteExam;
  final ValueChanged<Exam>? onEditExam;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final themeColor = getExamGroupColor(groupName);
    final groupIcon = getExamGroupIcon(groupName);

    // Summary calculations
    final distinctClasses = exams.map((e) => e.classroom).toSet();
    int totalSubjects = 0;
    for (final e in exams) {
      totalSubjects += e.subjects.length;
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Distinct Main Exam Group Header Banner
          InkWell(
            onTap: onToggleCollapse,
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(18),
              bottom: isCollapsed ? const Radius.circular(18) : Radius.zero,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: themeColor.withValues(alpha: 0.06),
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(18),
                  bottom: isCollapsed ? const Radius.circular(18) : Radius.zero,
                ),
                border: Border(
                  bottom: isCollapsed ? BorderSide.none : BorderSide(color: colors.border),
                  left: BorderSide(color: themeColor, width: 5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: themeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(groupIcon, color: themeColor, size: 20),
                  ),
                  const Gap(12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              groupName,
                              style: typography.bodyLargeSemiBold.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            const Gap(8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: themeColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${exams.length} Class${exams.length == 1 ? '' : 'es'}',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: themeColor),
                              ),
                            ),
                          ],
                        ),
                        const Gap(3),
                        Text(
                          exams.isEmpty
                              ? 'No classes enrolled yet'
                              : '${distinctClasses.join(', ')} · $totalSubjects Subjects Tested',
                          style: typography.bodySmall.copyWith(color: colors.textSecondary, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (onExportGroupExcel != null)
                    IconButton(
                      onPressed: onExportGroupExcel,
                      icon: Icon(LucideIcons.fileSpreadsheet, size: 17, color: themeColor),
                      tooltip: 'Export All $groupName Classes (Excel)',
                      visualDensity: VisualDensity.compact,
                    ),
                  IconButton(
                    onPressed: onAddClassToGroup,
                    icon: Icon(LucideIcons.plus, size: 18, color: themeColor),
                    tooltip: 'Add Class to $groupName',
                    visualDensity: VisualDensity.compact,
                  ),
                  const Gap(4),
                  Icon(
                    isCollapsed ? LucideIcons.chevronDown : LucideIcons.chevronUp,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),

          // Sub-Items (Classes, Shifts, Subjects & Respective Assigned Teachers)
          if (!isCollapsed) ...[
            if (exams.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    children: [
                      Text(
                        'No classes added under $groupName yet.',
                        style: typography.bodySmall.copyWith(color: colors.textSecondary),
                      ),
                      const Gap(8),
                      TextButton.icon(
                        onPressed: onAddClassToGroup,
                        icon: const Icon(LucideIcons.plus, size: 14),
                        label: Text('Enroll a class for $groupName'),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(14),
                itemCount: exams.length,
                separatorBuilder: (_, _) => const Gap(10),
                itemBuilder: (_, i) {
                  final exam = exams[i];
                  return _ExamClassSubItemCard(
                    exam: exam,
                    themeColor: themeColor,
                    onOpen: () => onOpenExam(exam),
                    onDelete: () => onDeleteExam(exam),
                    onEdit: onEditExam == null ? null : () => onEditExam!(exam),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

// Small pill showing the annual-result workflow state of an exam.
class _ExamWorkflowPill extends StatelessWidget {
  const _ExamWorkflowPill({required this.exam});
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final (String label, Color fg, Color bg, IconData icon) = exam.published
        ? ('Visible', const Color(0xFF15803D), const Color(0xFFF0FDF4), LucideIcons.checkCircle2)
        : ('Hidden', const Color(0xFF92400E), const Color(0xFFFEF9C3), LucideIcons.eyeOff);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4), border: Border.all(color: fg.withValues(alpha: 0.25))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 10, color: fg),
        const Gap(3),
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
      ]),
    );
  }
}

// ─── Sub-Item Card for Class, Shift, Subjects & Assigned Teacher ─────────────

class _ExamClassSubItemCard extends StatelessWidget {
  const _ExamClassSubItemCard({
    required this.exam,
    required this.themeColor,
    required this.onOpen,
    required this.onDelete,
    this.onEdit,
  });

  final Exam exam;
  final Color themeColor;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Class, Shift, Assigned Teacher & Actions
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Class icon
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(LucideIcons.graduationCap, size: 18, color: colors.primary),
                    ),
                    const Gap(10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                exam.classroom.isEmpty ? 'All Classes' : exam.classroom,
                                style: typography.bodyMediumSemiBold.copyWith(fontSize: 14),
                              ),
                              const Gap(8),
                              // Shift Pill
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: exam.shift == 'Shift-2'
                                      ? const Color(0xFFFAF5FF)
                                      : const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: exam.shift == 'Shift-2'
                                        ? const Color(0xFFE9D5FF)
                                        : const Color(0xFFBBF7D0),
                                  ),
                                ),
                                child: Text(
                                  exam.shift.isEmpty ? 'Shift-1' : exam.shift,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: exam.shift == 'Shift-2'
                                        ? const Color(0xFF7E22CE)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              ),
                              if (exam.term.isNotEmpty) ...[
                                const Gap(6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    exam.term,
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF4B5563)),
                                  ),
                                ),
                              ],
                              const Gap(6),
                              _ExamWorkflowPill(exam: exam),
                            ],
                          ),
                          const Gap(4),

                          // Respective Assigned Teacher
                          Row(
                            children: [
                              Icon(LucideIcons.userCheck, size: 12, color: colors.textSecondary),
                              const Gap(5),
                              Text(
                                exam.assignedTeacher.isNotEmpty
                                    ? 'Assigned Teacher: ${exam.assignedTeacher}'
                                    : 'Teacher: Not explicitly assigned',
                                style: typography.bodySmall.copyWith(
                                  fontSize: 11,
                                  fontWeight: exam.assignedTeacher.isNotEmpty ? FontWeight.w600 : FontWeight.normal,
                                  color: exam.assignedTeacher.isNotEmpty ? colors.primary : colors.textSecondary,
                                ),
                              ),
                              if (exam.date != null) ...[
                                const Gap(10),
                                Icon(LucideIcons.calendar, size: 12, color: colors.textSecondary),
                                const Gap(4),
                                Text(
                                  DateFormat('dd MMM yyyy').format(exam.date!),
                                  style: typography.bodySmall.copyWith(fontSize: 11, color: colors.textSecondary),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: onOpen,
                      icon: const Icon(LucideIcons.pencil, size: 13),
                      label: const Text('Enter Marks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    if (onEdit != null) ...[
                      const Gap(6),
                      OutlinedButton.icon(
                        onPressed: onEdit,
                        icon: Icon(LucideIcons.settings2, size: 13, color: colors.primary),
                        label: Text('Max Marks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary)),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          visualDensity: VisualDensity.compact,
                          side: BorderSide(color: colors.primary.withValues(alpha: 0.35)),
                        ),
                      ),
                    ],
                    const Gap(2),
                    IconButton(
                      icon: Icon(LucideIcons.trash2, size: 16, color: colors.red),
                      tooltip: 'Delete Class Exam',
                      onPressed: onDelete,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),

                // Subjects Breakdown Sub-Items
                if (exam.subjects.isNotEmpty) ...[
                  const Gap(10),
                  const Divider(height: 1),
                  const Gap(8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Subjects (${exam.subjects.length}):',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: colors.textSecondary),
                      ),
                      ...exam.subjects.map((s) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(s.name, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                              const Gap(4),
                              Text('(${s.maxMarks})', style: TextStyle(fontSize: 9.5, color: colors.textSecondary)),
                              if (s.teacher.isNotEmpty) ...[
                                const Gap(4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    s.teacher,
                                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: colors.primary),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── KPI Card Widget ─────────────────────────────────────────────────────────

class _ExamKpiCard extends StatelessWidget {
  const _ExamKpiCard({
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
    final colors = context.colors;
    final typography = context.typography;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const Gap(10),
          Text(value, style: typography.h2.copyWith(fontWeight: FontWeight.bold)),
          const Gap(2),
          Text(title, style: typography.bodyMediumSemiBold),
          Text(subtext, style: typography.bodySmall.copyWith(color: colors.textSecondary)),
        ],
      ),
    );
  }
}

// ─── Create Exam Sheet (Supports Hierarchy & Assigned Teachers) ──────────────

class _CreateExamSheet extends ConsumerStatefulWidget {
  const _CreateExamSheet({required this.classrooms, this.defaultExamName, this.examToEdit});

  final List<ClassroomModel> classrooms;
  final String? defaultExamName;

  /// When set, the sheet edits this exam (PUT) instead of creating a new one.
  final Exam? examToEdit;

  @override
  ConsumerState<_CreateExamSheet> createState() => _CreateExamSheetState();
}

class _CreateExamSheetState extends ConsumerState<_CreateExamSheet> {
  late final TextEditingController _name;
  final _term = TextEditingController();
  String? _class;
  String _shift = 'Shift-1';
  String? _assignedTeacher;
  DateTime _date = DateTime.now();
  final List<({TextEditingController name, TextEditingController max, TextEditingController pass, TextEditingController teacher, bool internalEnabled})> _subjects = [
    (name: TextEditingController(), max: TextEditingController(text: '100'), pass: TextEditingController(), teacher: TextEditingController(), internalEnabled: true),
  ];
  bool _saving = false;
  bool _pulling = false;
  // Internal assessment config (per subject: Class Teacher + Subject Teacher).
  bool _internalEnabled = true;
  final _classIntCtrl = TextEditingController(text: '2');
  final _subjIntCtrl = TextEditingController(text: '3');

  bool get _isEditing => widget.examToEdit != null;

  ({TextEditingController name, TextEditingController max, TextEditingController pass, TextEditingController teacher, bool internalEnabled}) _makeRow({
    String name = '',
    int maxMarks = 100,
    double? passMark,
    String teacher = '',
    bool internalEnabled = true,
  }) {
    final passStr = passMark == null ? '' : (passMark % 1 == 0 ? '${passMark.toInt()}' : '$passMark');
    return (
      name: TextEditingController(text: name),
      max: TextEditingController(text: '$maxMarks'),
      pass: TextEditingController(text: passStr),
      teacher: TextEditingController(text: teacher),
      internalEnabled: internalEnabled,
    );
  }

  void _disposeSubjects() {
    for (final s in _subjects) {
      s.name.dispose();
      s.max.dispose();
      s.pass.dispose();
      s.teacher.dispose();
    }
  }

  @override
  void initState() {
    super.initState();
    final e = widget.examToEdit;
    if (e != null) {
      // Pre-fill every field from the exam being edited.
      _name = TextEditingController(text: e.name);
      _term.text = e.term;
      _class = e.classroom;
      _shift = e.shift.isNotEmpty ? e.shift : 'Shift-1';
      _assignedTeacher = e.assignedTeacher.isNotEmpty ? e.assignedTeacher : null;
      if (e.date != null) _date = e.date!;
      _internalEnabled = e.internalEnabled;
      _classIntCtrl.text = '${e.classInternalMax}';
      _subjIntCtrl.text = '${e.subjectInternalMax}';
      _disposeSubjects();
      _subjects
        ..clear()
        ..addAll(e.subjects.map((s) => _makeRow(
              name: s.name,
              maxMarks: s.maxMarks,
              passMark: s.passMark,
              teacher: s.teacher,
              internalEnabled: s.internalEnabled,
            )));
      if (_subjects.isEmpty) {
        _subjects.add(_makeRow());
      }
    } else {
      _name = TextEditingController(text: widget.defaultExamName ?? 'Class Test 1');
    }
  }

  // Pull the class's actual subjects AND their real per-subject teachers from the
  // timetable (ScheduledClass) and populate the subject rows. Returns true when it
  // populated at least one subject. [silent] suppresses the snackbars (used for the
  // automatic load on class/shift select).
  Future<bool> _pullFromTimetable({bool silent = false}) async {
    final cls = _class;
    final messenger = ScaffoldMessenger.of(context);
    if (cls == null || cls.isEmpty) {
      if (!silent) messenger.showSnackBar(const SnackBar(content: Text('Select a class first.')));
      return false;
    }
    setState(() => _pulling = true);
    try {
      final rows = await ref.read(examRepositoryProvider).getTimetableSubjects(classroom: cls, shift: _shift);
      if (!mounted) return false;
      if (rows.isEmpty) {
        if (!silent) {
          messenger.showSnackBar(const SnackBar(content: Text('No timetable subjects found for this class and shift.')));
        }
        return false;
      }
      setState(() {
        _disposeSubjects();
        _subjects
          ..clear()
          ..addAll(rows.map((r) => _makeRow(name: r.subject, teacher: r.teacher)));
      });
      if (!silent) {
        messenger.showSnackBar(SnackBar(content: Text('Loaded ${rows.length} subject(s) from the timetable.')));
      }
      return true;
    } catch (e) {
      if (mounted && !silent) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      return false;
    } finally {
      if (mounted) setState(() => _pulling = false);
    }
  }

  // On class select in create mode, load the real per-subject teachers from the
  // timetable by default (so each subject keeps its own teacher). Only runs while
  // the subject rows are still the untouched default, so it never clobbers edits;
  // falls back to the classroom's static subject list (names only) when the
  // timetable has nothing for this class/shift.
  Future<void> _autoLoadSubjects() async {
    if (_isEditing || _class == null) return;
    final pristine = _subjects.length == 1 && _subjects.first.name.text.trim().isEmpty;
    if (!pristine) return;
    final got = await _pullFromTimetable(silent: true);
    if (got || !mounted) return;
    final cr = widget.classrooms.where((c) => c.name == _class).firstOrNull;
    if (cr != null && cr.subjects.isNotEmpty) setState(() => _populateSubjects(cr.subjects));
  }

  ClassroomModel? get _selectedClassroom =>
      widget.classrooms.where((c) => c.name == _class).firstOrNull;

  @override
  void dispose() {
    _name.dispose();
    _term.dispose();
    _classIntCtrl.dispose();
    _subjIntCtrl.dispose();
    _disposeSubjects();
    super.dispose();
  }

  void _onClassChanged(String? v) {
    setState(() {
      _class = v;
      if (v == null) return;
      final cr = widget.classrooms.where((c) => c.name == v).firstOrNull;
      if (cr != null && cr.shift.isNotEmpty) _shift = cr.shift;
    });
    // Populate each subject with its REAL timetable teacher (static-list fallback inside).
    if (v != null) _autoLoadSubjects();
  }

  void _populateSubjects(List<String> subjects) {
    _disposeSubjects();
    _subjects.clear();
    for (final subj in subjects) {
      _subjects.add(_makeRow(name: subj));
    }
  }

  void _addSubjectIfNotExists(String subj) {
    final exists = _subjects.any((s) => s.name.text.trim().toLowerCase() == subj.trim().toLowerCase());
    if (exists) return;
    if (_subjects.length == 1 && _subjects.first.name.text.trim().isEmpty) {
      _subjects.first.name.text = subj;
    } else {
      _subjects.add(_makeRow(name: subj));
    }
    setState(() {});
  }

  double? _parsePassMark(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final parsed = double.tryParse(t);
    if (parsed == null) return null;
    return parsed.clamp(0, 100).toDouble();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_name.text.trim().isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Enter an exam name.')));
      return;
    }
    if (_class == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Choose a class.')));
      return;
    }
    final subjects = _subjects
        .where((s) => s.name.text.trim().isNotEmpty)
        .map((s) => ExamSubject(
              name: s.name.text.trim(),
              maxMarks: int.tryParse(s.max.text.trim()) ?? 100,
              passMark: _parsePassMark(s.pass.text),
              teacher: s.teacher.text.trim(),
              internalEnabled: s.internalEnabled,
            ))
        .toList();
    if (subjects.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Add at least one subject.')));
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(examRepositoryProvider);
      final classInternalMax = _internalEnabled ? (int.tryParse(_classIntCtrl.text.trim()) ?? 2) : 0;
      final subjectInternalMax = _internalEnabled ? (int.tryParse(_subjIntCtrl.text.trim()) ?? 3) : 0;
      final Exam savedExam;
      if (_isEditing) {
        savedExam = await repo.updateExam(
          widget.examToEdit!.id,
          name: _name.text.trim(),
          classroom: _class!,
          shift: _shift,
          term: _term.text.trim(),
          date: _date,
          subjects: subjects,
          assignedTeacher: _assignedTeacher ?? '',
          internalEnabled: _internalEnabled,
          classInternalMax: classInternalMax,
          subjectInternalMax: subjectInternalMax,
        );
      } else {
        savedExam = await repo.createExam(
          name: _name.text.trim(),
          classroom: _class!,
          shift: _shift,
          term: _term.text.trim(),
          date: _date,
          subjects: subjects,
          assignedTeacher: _assignedTeacher ?? '',
          internalEnabled: _internalEnabled,
          classInternalMax: classInternalMax,
          subjectInternalMax: subjectInternalMax,
        );
      }
      if (mounted) Navigator.of(context).pop(savedExam);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cr = _selectedClassroom;
    final curriculumSubjects = cr?.subjects ?? const <String>[];
    final teachersAsync = ref.watch(teacherListProvider(''));
    final teacherList = teachersAsync.maybeWhen(data: (t) => t, orElse: () => <TeacherModel>[]);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const Gap(14),
            Row(
              children: [
                Icon(LucideIcons.award, color: colors.primary, size: 22),
                const Gap(8),
                Text(_isEditing ? 'Edit Exam' : 'Create Hierarchical Exam', style: context.typography.h4),
              ],
            ),
            const Gap(16),

            // Exam Heading Preset Selector
            Text('Exam Heading / Hierarchy Level', style: context.typography.bodySmall.copyWith(fontWeight: FontWeight.bold)),
            const Gap(6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: kStandardExamHeadings.map((preset) {
                final isSelected = _name.text.trim() == preset;
                return ChoiceChip(
                  label: Text(preset, style: const TextStyle(fontSize: 11)),
                  selected: isSelected,
                  onSelected: (val) {
                    if (val) setState(() => _name.text = preset);
                  },
                  selectedColor: getExamGroupColor(preset).withValues(alpha: 0.18),
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
            const Gap(10),

            ABMTextField(
              label: 'Exam Name / Heading',
              hint: 'e.g. Class Test 1, Half-Yearly Exams, Class Test 2, Final Exams',
              controller: _name,
            ),
            const Gap(12),

            // Class and Shift Selection
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _class,
                    decoration: const InputDecoration(labelText: 'Class', border: OutlineInputBorder()),
                    items: widget.classrooms.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
                    onChanged: _onClassChanged,
                  ),
                ),
                const Gap(10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: _shift,
                    decoration: const InputDecoration(
                      labelText: 'Shift',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(LucideIcons.clock, size: 16),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1')),
                      DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2')),
                      DropdownMenuItem(value: 'All', child: Text('All Shifts')),
                    ],
                    onChanged: (v) => setState(() => _shift = v ?? 'Shift-1'),
                  ),
                ),
              ],
            ),
            const Gap(12),

            // Class Teacher / Exam In-charge Selector — grants Class Teacher internal
            // mark & sign-off access for this exam's shift, without overwriting
            // per-subject teachers unless "Apply to all subjects" is tapped.
            Builder(builder: (_) {
              final teacherNames = teacherList.map((t) => t.fullName).toSet();
              final currentVal = (_assignedTeacher ?? '').isNotEmpty ? _assignedTeacher : '';
              return DropdownButtonFormField<String>(
                initialValue: currentVal,
                decoration: const InputDecoration(
                  labelText: 'Class Teacher / In-charge (for CT internals)',
                  hintText: 'Grants Class Teacher internal mark entry for this shift',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(LucideIcons.userCheck, size: 18),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('No class teacher assigned')),
                  if (currentVal != null && currentVal.isNotEmpty && !teacherNames.contains(currentVal))
                    DropdownMenuItem(value: currentVal, child: Text(currentVal)),
                  ...teacherList.map((t) => DropdownMenuItem(
                        value: t.fullName,
                        child: Text('${t.title.isNotEmpty ? '${t.title} ' : ''}${t.fullName}'),
                      )),
                ],
                onChanged: (val) => setState(() => _assignedTeacher = (val == null || val.isEmpty) ? null : val),
              );
            }),
            if ((_assignedTeacher ?? '').isNotEmpty && _subjects.length > 1) ...[
              const Gap(6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      for (final s in _subjects) {
                        s.teacher.text = _assignedTeacher ?? '';
                      }
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Set "${_assignedTeacher!}" as the teacher for all ${_subjects.length} subjects.')),
                    );
                  },
                  icon: const Icon(LucideIcons.users, size: 15),
                  label: const Text('Apply to all subjects'),
                ),
              ),
            ],
            const Gap(12),

            // Curriculum subjects quick chips
            if (curriculumSubjects.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Class subjects:', style: context.typography.bodySmall.copyWith(color: colors.textSecondary)),
                  ...curriculumSubjects.map((s) {
                    final isIncluded = _subjects.any((sub) => sub.name.text.trim().toLowerCase() == s.toLowerCase());
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(s, style: TextStyle(fontSize: 11, color: isIncluded ? colors.primary : colors.textPrimary)),
                      avatar: Icon(
                        isIncluded ? LucideIcons.check : LucideIcons.plus,
                        size: 12,
                        color: isIncluded ? colors.primary : colors.textSecondary,
                      ),
                      onPressed: () => _addSubjectIfNotExists(s),
                    );
                  }),
                  TextButton(
                    onPressed: () => setState(() => _populateSubjects(curriculumSubjects)),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
                    child: const Text('Add all', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
              const Gap(10),
            ],

            ABMTextField(label: 'Term / Academic Year (optional)', hint: 'e.g. 2026', controller: _term),
            const Gap(16),

            // Subjects list
            Row(
              children: [
                Flexible(child: Text('Subjects & Respective Teachers', style: context.typography.bodyMediumSemiBold)),
                const Spacer(),
                TextButton.icon(
                  onPressed: _pulling ? null : () => _pullFromTimetable(),
                  icon: _pulling
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(LucideIcons.calendarClock, size: 16),
                  label: const Text('From timetable'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final ctrl = TextEditingController();
                    final v = await showDialog<int>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Set Max Mark for all subjects'),
                        content: TextField(
                          controller: ctrl,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Max Mark (e.g. 25, 50, 100)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                          FilledButton(
                            onPressed: () {
                              final parsed = int.tryParse(ctrl.text.trim());
                              if (parsed != null && parsed > 0) Navigator.pop(ctx, parsed);
                            },
                            child: const Text('Apply'),
                          ),
                        ],
                      ),
                    );
                    if (v != null && mounted) {
                      setState(() {
                        for (final s in _subjects) {
                          s.max.text = '$v';
                        }
                      });
                    }
                  },
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                  label: const Text('Set all max'),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _subjects.add(_makeRow(teacher: _assignedTeacher ?? ''))),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add subject'),
                ),
              ],
            ),
            const Gap(4),
            Builder(builder: (_) {
              final cls = _internalEnabled ? (int.tryParse(_classIntCtrl.text.trim()) ?? 2) : 0;
              final subj = _internalEnabled ? (int.tryParse(_subjIntCtrl.text.trim()) ?? 3) : 0;
              final internalTotal = cls + subj;
              return Text(
                _internalEnabled
                    ? '“Max Mark” is the external exam max per subject; “Pass %” is optional (blank uses institute default). Uncheck “Int.” to exclude internal marks ($cls + $subj = $internalTotal).'
                    : '“Max Mark” is the full marks for each subject; “Pass %” is optional (blank uses institute default).',
                style: context.typography.bodySmall.copyWith(fontSize: 10.5, color: colors.textSecondary),
              );
            }),
            const Gap(6),
            for (var i = 0; i < _subjects.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: ABMTextField(
                            label: 'Subject',
                            hint: 'e.g. Quran',
                            controller: _subjects[i].name,
                          ),
                        ),
                        const Gap(8),
                        Expanded(
                          flex: 2,
                          child: ABMTextField(
                            label: 'Max Mark',
                            hint: 'e.g. 25',
                            controller: _subjects[i].max,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const Gap(8),
                        Expanded(
                          flex: 2,
                          child: ABMTextField(
                            label: 'Pass %',
                            hint: '${(ref.watch(gradeSchemeProvider).value?.passMark ?? 40).toInt()}%',
                            controller: _subjects[i].pass,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                    const Gap(8),
                    Row(
                      children: [
                        Expanded(
                          child: ABMTextField(
                            label: 'Subject Teacher',
                            hint: 'e.g. Ustadh Ahmed',
                            controller: _subjects[i].teacher,
                          ),
                        ),
                        if (_internalEnabled && (cr?.internalMarksEnabled ?? true)) ...[
                          const Gap(8),
                          Tooltip(
                            message: _subjects[i].internalEnabled
                                ? 'Internal marks included (tap to exclude for this subject)'
                                : 'Internal marks excluded (external only — tap to include)',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => setState(() {
                                final cur = _subjects[i];
                                _subjects[i] = (
                                  name: cur.name,
                                  max: cur.max,
                                  pass: cur.pass,
                                  teacher: cur.teacher,
                                  internalEnabled: !cur.internalEnabled,
                                );
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                decoration: BoxDecoration(
                                  color: _subjects[i].internalEnabled
                                      ? colors.primary.withValues(alpha: 0.1)
                                      : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _subjects[i].internalEnabled ? colors.primary : colors.border,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _subjects[i].internalEnabled ? LucideIcons.checkSquare : LucideIcons.square,
                                      size: 14,
                                      color: _subjects[i].internalEnabled ? colors.primary : colors.textSecondary,
                                    ),
                                    const Text('Int.', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_subjects.length > 1) ...[
                          const Gap(4),
                          IconButton(
                            icon: Icon(LucideIcons.x, size: 18, color: colors.red),
                            tooltip: 'Remove subject',
                            onPressed: () => setState(() {
                              _subjects[i].name.dispose();
                              _subjects[i].max.dispose();
                              _subjects[i].pass.dispose();
                              _subjects[i].teacher.dispose();
                              _subjects.removeAt(i);
                            }),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

            const Gap(16),
            // Internal assessment config (per subject): Class Teacher + Subject Teacher.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Internal marks (per subject)', style: context.typography.bodyMediumSemiBold),
                      ),
                      // The class master switch wins: if the selected class has
                      // internals off (e.g. UKG), the toggle is forced off/disabled.
                      Switch(
                        value: _internalEnabled && (cr?.internalMarksEnabled ?? true),
                        onChanged: (cr?.internalMarksEnabled ?? true)
                            ? (v) => setState(() => _internalEnabled = v)
                            : null,
                      ),
                    ],
                  ),
                  if (!(cr?.internalMarksEnabled ?? true)) ...[
                    const Gap(6),
                    Text(
                      'Internal marks are turned off for this class (external only). Change this in Class settings.',
                      style: context.typography.caption.copyWith(color: colors.textSecondary),
                    ),
                  ] else if (_internalEnabled) ...[
                    const Gap(8),
                    Row(
                      children: [
                        Expanded(child: ABMTextField(label: 'Class Teacher max', hint: '2', controller: _classIntCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
                        const Gap(10),
                        Expanded(child: ABMTextField(label: 'Subject Teacher max', hint: '3', controller: _subjIntCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
                      ],
                    ),
                    const Gap(6),
                    Text(
                      'Each subject carries this internal split, added to its exam mark. The class teacher enters the class portion; the subject teacher enters theirs.',
                      style: context.typography.caption.copyWith(color: colors.textSecondary),
                    ),
                  ],
                ],
              ),
            ),

            const Gap(18),
            ABMButton(text: _isEditing ? 'Save Changes' : 'Save and Schedule Exam', isLoading: _saving, onPressed: _save),
            const Gap(8),
          ],
        ),
      ),
    );
  }
}

// ─── ADVANCED EXAM RESULT SCREEN & PERFORMANCE CENTER ────────────────────────

enum _ResultViewMode { cards, matrix, analytics }

class _ExamMarksScreen extends ConsumerStatefulWidget {
  const _ExamMarksScreen({required this.exam});

  final Exam exam;

  @override
  ConsumerState<_ExamMarksScreen> createState() => _ExamMarksScreenState();
}

class _ExamMarksScreenState extends ConsumerState<_ExamMarksScreen> {
  late String _selectedShift;
  String _search = '';
  String _gradeFilter = 'All';
  String _statusFilter = 'All'; // All, Graded, Pending, Passed, Failed
  String _sortBy = 'Rank'; // Rank, Name, Roll
  _ResultViewMode _viewMode = _ResultViewMode.cards;

  // Live copy of the exam so that enabling internal marks from a mark sheet (or
  // the header) updates every subsequent sheet, the gazette and report cards
  // without having to leave and re-open the exam.
  late Exam _exam;

  bool _workflowBusy = false;

  @override
  void initState() {
    super.initState();
    _exam = widget.exam;
    _selectedShift = (_exam.shift.isNotEmpty && _exam.shift != 'All') ? _exam.shift : 'All';
  }

  // Run an approve/publish mutation, refresh local + list state.
  Future<void> _runWorkflow(Future<Exam> Function(ExamRepository r) op, String okMsg) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _workflowBusy = true);
    try {
      final updated = await op(ref.read(examRepositoryProvider));
      if (!mounted) return;
      setState(() => _exam = updated);
      ref.invalidate(examsListProvider);
      ref.invalidate(examsPageProvider);
      messenger.showSnackBar(SnackBar(content: Text(okMsg)));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _workflowBusy = false);
    }
  }

  // The annual-result workflow bar: status + plain-language actions + a help link.
  Widget _buildWorkflowBar(BuildContext context, ExamAccess access, List<StudentModel> students, List<ExamResult> results) {
    final colors = context.colors;
    final typography = context.typography;
    final (String label, String desc, Color fg, Color bg, IconData icon) = !_exam.published
        ? ('Hidden from students', 'Students and parents can’t see this exam right now. Tap “Show to students” to make it visible.', const Color(0xFF92400E), const Color(0xFFFEF9C3), LucideIcons.eyeOff)
        : _exam.classApproved
            ? ('Students can see these results', '${_exam.classApprovedBy.isNotEmpty ? 'Signed off by ${_exam.classApprovedBy}. ' : ''}Their report card shows the class teacher’s name.', const Color(0xFF15803D), const Color(0xFFF0FDF4), LucideIcons.checkCircle2)
            : ('Students can see these results', 'Visible automatically now that marks are in. “Approve & sign” adds your name to the report card (optional).', const Color(0xFF15803D), const Color(0xFFF0FDF4), LucideIcons.checkCircle2);
    final heldCount = results.where((r) => r.hold).length;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: fg.withValues(alpha: 0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: fg),
            const Gap(8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Result status: $label', style: typography.bodyMediumSemiBold.copyWith(color: fg)),
                Text(desc, style: typography.bodySmall.copyWith(color: colors.textSecondary)),
                if (heldCount > 0)
                  Text('$heldCount student${heldCount == 1 ? '' : 's'} on hold.', style: typography.bodySmall.copyWith(color: const Color(0xFFB91C1C), fontWeight: FontWeight.w600)),
              ]),
            ),
            TextButton.icon(
              onPressed: _showPublishHelp,
              icon: const Icon(LucideIcons.helpCircle, size: 15),
              label: const Text('How does this work?'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: fg),
            ),
          ]),
          const Gap(10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (access.canApprove && !_exam.classApproved)
              FilledButton.icon(
                onPressed: _workflowBusy
                    ? null
                    : () => _confirmThen(
                          'Approve & sign this class result?',
                          'This adds your name to every student’s report card as the class teacher’s sign-off. It does NOT change who can see the results — they are already visible. You can reverse it anytime with “Undo sign-off”. To keep ONE student back instead, use Hold on that student.',
                          () => _runWorkflow((r) => r.approveExam(_exam.id), 'Class result approved.'),
                        ),
                icon: const Icon(LucideIcons.userCheck, size: 15),
                label: const Text('Approve & sign'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1D4ED8), foregroundColor: Colors.white),
              ),
            if (access.canApprove && _exam.classApproved)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _runWorkflow((r) => r.unapproveExam(_exam.id), 'Sign-off withdrawn.'),
                icon: const Icon(LucideIcons.undo2, size: 15),
                label: const Text('Undo sign-off'),
              ),
            if (access.canPublish && !_exam.published)
              FilledButton.icon(
                onPressed: _workflowBusy ? null : () => _confirmThen('Show to students?', 'Students and parents will be able to see and download this exam’s results again.', () => _runWorkflow((r) => r.publishExam(_exam.id), 'Results now visible to students.')),
                icon: const Icon(LucideIcons.eye, size: 15),
                label: const Text('Show to students'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF15803D), foregroundColor: Colors.white),
              ),
            if (access.canPublish && _exam.published)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _confirmThen('Hide from students?', 'This temporarily removes the WHOLE exam from every student and parent. To keep just one student back, use Hold on that student instead.', () => _runWorkflow((r) => r.unpublishExam(_exam.id), 'Results hidden from students.')),
                icon: const Icon(LucideIcons.eyeOff, size: 15),
                label: const Text('Hide from students'),
              ),
            if (access.canEditAll)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _openHoldDialog(students, results),
                icon: const Icon(LucideIcons.pauseCircle, size: 15),
                label: Text(heldCount > 0 ? 'Hold / release students' : 'Hold a student'),
                style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
              ),
          ]),
        ],
      ),
    );
  }

  // Plain-language explainer the client can open from the workflow bar.
  Future<void> _showPublishHelp() async {
    final colors = context.colors;
    Widget step(String n, String title, String body, Color color) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 12, backgroundColor: color, child: Text(n, style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.bold))),
            const Gap(10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                const Gap(2),
                Text(body, style: TextStyle(fontSize: 12.5, color: colors.textSecondary, height: 1.3)),
              ]),
            ),
          ]),
        );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How results reach students'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              step('1', 'Enter marks → already visible', 'The moment marks are saved, students and parents can see this exam in their portal. There is no separate “publish” step to make results appear.', const Color(0xFF15803D)),
              step('2', 'Approve & sign (optional)', 'The class teacher can sign off the class. This only adds their name to the report card — it does not change who can see the results. Undo anytime.', const Color(0xFF1D4ED8)),
              step('3', 'Hold one student (optional)', 'To keep a single student’s result back — e.g. pending fees — open that student and tap Hold, then type a reason. The rest of the class is unaffected. Release when ready.', const Color(0xFFB91C1C)),
              step('4', 'Hide everyone (rare)', 'To temporarily remove the whole exam from students, tap “Hide from students”. “Show to students” brings it back.', const Color(0xFF92400E)),
            ]),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it'))],
      ),
    );
  }

  Future<void> _confirmThen(String title, String message, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true) await action();
  }

  // Hold / release selected students, capturing a reason.
  Future<void> _openHoldDialog(List<StudentModel> students, List<ExamResult> results) async {
    final resultByStudent = {for (final r in results) r.studentId: r};
    final selected = <String>{};
    final reasonCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          // Only students who already have a saved result can be held.
          final withResult = students.where((s) => resultByStudent[s.id] != null).toList()
            ..sort((a, b) => a.fullName.compareTo(b.fullName));
          return AlertDialog(
            title: const Text('Hold / Release results'),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(labelText: 'Reason (shown to the parent on hold)', hintText: 'e.g. Pending fees', border: OutlineInputBorder()),
                    maxLines: 2,
                  ),
                  const Gap(10),
                  Text('Select students (${selected.length} selected)', style: context.typography.bodySmall),
                  const Gap(6),
                  Flexible(
                    child: withResult.isEmpty
                        ? const Padding(padding: EdgeInsets.all(8), child: Text('No saved results to hold yet.'))
                        : ListView(
                            shrinkWrap: true,
                            children: withResult.map((s) {
                              final held = resultByStudent[s.id]?.hold == true;
                              return CheckboxListTile(
                                dense: true,
                                value: selected.contains(s.id),
                                onChanged: (v) => setLocal(() => v == true ? selected.add(s.id) : selected.remove(s.id)),
                                title: Text(s.fullName, style: const TextStyle(fontSize: 13)),
                                subtitle: held ? Text('On hold: ${resultByStudent[s.id]?.holdReason ?? ''}', style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C))) : null,
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              OutlinedButton.icon(
                onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, 'release'),
                icon: const Icon(LucideIcons.play, size: 15),
                label: const Text('Release'),
              ),
              FilledButton.icon(
                onPressed: selected.isEmpty || reasonCtrl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, 'hold'),
                icon: const Icon(LucideIcons.pauseCircle, size: 15),
                label: const Text('Hold'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white),
              ),
            ],
          );
        },
      ),
    );

    if (action == null || selected.isEmpty) return;
    try {
      final repo = ref.read(examRepositoryProvider);
      if (action == 'hold') {
        await repo.holdResults(_exam.id, selected.toList(), reasonCtrl.text.trim());
      } else {
        await repo.releaseResults(_exam.id, selected.toList());
      }
      if (!mounted) return;
      ref.invalidate(examResultsProvider(_exam.id));
      messenger.showSnackBar(SnackBar(content: Text(action == 'hold' ? 'Held ${selected.length} student(s).' : 'Released ${selected.length} student(s).')));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  // Hold or release ONE student's result straight from their row — capturing a
  // reason when holding — without touching the rest of the class.
  Future<void> _holdOrReleaseSingle(StudentModel student, ExamResult result) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(examRepositoryProvider);

    if (result.hold) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Release result?'),
          content: Text('${student.fullName}’s result will become visible to the student & parent again.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Release')),
          ],
        ),
      );
      if (ok != true) return;
      try {
        await repo.releaseResults(_exam.id, [student.id]);
        if (!mounted) return;
        ref.invalidate(examResultsProvider(_exam.id));
        messenger.showSnackBar(SnackBar(content: Text('Released ${student.fullName}.')));
      } catch (e) {
        if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
      return;
    }

    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Hold ${student.fullName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('The marks stay hidden from the student & parent until released. The reason below is shown to the family.'),
              const Gap(12),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setLocal(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  hintText: 'e.g. Pending fees',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton.icon(
              onPressed: reasonCtrl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, true),
              icon: const Icon(LucideIcons.pauseCircle, size: 15),
              label: const Text('Hold'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C), foregroundColor: Colors.white),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || reasonCtrl.text.trim().isEmpty) return;
    try {
      await repo.holdResults(_exam.id, [student.id], reasonCtrl.text.trim());
      if (!mounted) return;
      ref.invalidate(examResultsProvider(_exam.id));
      messenger.showSnackBar(SnackBar(content: Text('${student.fullName} put on hold.')));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  List<StudentModel> _filteredSortedStudents(
    List<StudentModel> allStudents,
    Map<String, ExamResult> resultsByStudent,
    double passMark,
  ) {
    final list = allStudents.where((s) {
      final r = resultsByStudent[s.id];
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        if (!s.fullName.toLowerCase().contains(q) && !s.admissionNumber.toLowerCase().contains(q)) {
          return false;
        }
      }
      if (_statusFilter == 'Graded' && (r == null || r.maxTotal <= 0)) return false;
      if (_statusFilter == 'Pending' && (r != null && r.maxTotal > 0)) return false;
      if (_statusFilter == 'Passed' && !GradeScheme.resultPassed(_exam, r, passMark)) return false;
      if (_statusFilter == 'Failed' && (r == null || r.maxTotal <= 0 || GradeScheme.resultPassed(_exam, r, passMark))) {
        return false;
      }
      if (_gradeFilter != 'All' && r?.grade != _gradeFilter) return false;
      return true;
    }).toList();

    list.sort((a, b) {
      final ra = resultsByStudent[a.id];
      final rb = resultsByStudent[b.id];
      if (_sortBy == 'Rank') {
        if (ra != null && rb != null) return rb.percentage.compareTo(ra.percentage);
        if (ra != null) return -1;
        if (rb != null) return 1;
        return a.fullName.compareTo(b.fullName);
      }
      if (_sortBy == 'Name') return a.fullName.compareTo(b.fullName);
      return a.admissionNumber.compareTo(b.admissionNumber);
    });
    return list;
  }

  Future<void> _exportGazette({required bool asExcel, GradeScheme? gradeScheme}) async {
    final allStudents = ref.read(_examRosterProvider(ExamRosterQuery(
      classroom: widget.exam.classroom,
      shift: _selectedShift == 'All' ? null : _selectedShift,
    ))).value ?? const <StudentModel>[];
    final results = ref.read(examResultsProvider(widget.exam.id)).value ?? const <ExamResult>[];
    final passMark = gradeScheme?.passMark ?? 40;
    final resultsByStudent = {for (final r in results) r.studentId: r};
    final exportStudents = _filteredSortedStudents(allStudents, resultsByStudent, passMark);
    if (exportStudents.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No student records to export.')));
      return;
    }
    final exportResults = [
      for (final s in exportStudents)
        if (resultsByStudent[s.id] != null) resultsByStudent[s.id]!,
    ];

    if (!asExcel) {
      await printClassResultGazette(
        exam: _exam,
        results: exportResults,
        students: exportStudents,
        scheme: gradeScheme,
      );
      return;
    }

    final bytes = buildClassResultGazetteExcelBytes(
      exam: _exam,
      results: exportResults,
      students: exportStudents,
      scheme: gradeScheme,
    );
    if (bytes == null || !mounted) return;
    final safeName = '${_exam.name}_${_exam.classroom}_${_exam.shift}'.replaceAll(RegExp(r'[^\w\-]+'), '_');
    await exportFileBytes(
      context: context,
      bytes: bytes,
      filename: '${safeName}_Results.xlsx',
      mimeType: kExcelMimeType,
      shareText: '${_exam.name} · ${_exam.classroom} (${_exam.shift}) Results',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final rosterQuery = ExamRosterQuery(
      classroom: widget.exam.classroom,
      shift: _selectedShift == 'All' ? null : _selectedShift,
    );
    final rosterAsync = ref.watch(_examRosterProvider(rosterQuery));
    final resultsAsync = ref.watch(examResultsProvider(widget.exam.id));
    final access = ref.watch(examAccessProvider(widget.exam.id)).value ??
        const ExamAccess(canEditAll: false, isClassTeacher: false, canApprove: false, canPublish: false);
    final gradeScheme = ref.watch(gradeSchemeProvider).value;
    final passMark = gradeScheme?.passMark ?? 40;
    final passMarkStr = passMark % 1 == 0 ? '${passMark.toInt()}' : '$passMark';

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          // Advanced Page Header with Quick Export Actions
          ABMPageHeader(
            title: _exam.name,
            subtitle: '${_exam.classroom} · ${_exam.shift.isEmpty ? 'Shift-1' : _exam.shift}${_exam.assignedTeacher.isNotEmpty ? ' · Class Teacher: ${_exam.assignedTeacher}' : ''}',
            actions: [
              if (access.canEditAll || access.isClassTeacher) ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final classrooms = ref.read(classroomControllerProvider).maybeWhen(data: (c) => c, orElse: () => <ClassroomModel>[]);
                    final res = await showModalBottomSheet<Object?>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: colors.cardBackground,
                      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                      builder: (_) => _CreateExamSheet(
                        classrooms: classrooms,
                        examToEdit: _exam,
                      ),
                    );
                    if (res is Exam && mounted) {
                      setState(() => _exam = res);
                      ref.invalidate(examResultsProvider(_exam.id));
                      ref.invalidate(examsListProvider);
                      ref.invalidate(examsPageProvider);
                    }
                  },
                  icon: const Icon(LucideIcons.settings2, size: 14, color: Colors.white),
                  label: const Text('Edit Max Marks', style: TextStyle(fontSize: 12, color: Colors.white)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const Gap(8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await showDialog<Exam>(
                      context: context,
                      builder: (_) => _SubjectPassMarksDialog(exam: _exam, defaultPassMark: passMark),
                    );
                    if (res != null && mounted) {
                      setState(() => _exam = res);
                      ref.invalidate(examResultsProvider(_exam.id));
                      ref.invalidate(examsListProvider);
                      ref.invalidate(examsPageProvider);
                    }
                  },
                  icon: const Icon(LucideIcons.sliders, size: 14, color: Colors.white),
                  label: Text(
                    () {
                      final n = _exam.subjects.where((s) => s.passMark != null).length;
                      return n > 0 ? 'Subject Pass ($n)' : 'Subject Pass';
                    }(),
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const Gap(8),
              ],
              if (access.canEditAll) ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await showDialog<bool>(context: context, builder: (_) => const _GradeSchemeDialog());
                    if (saved == true && mounted) {
                      ref.invalidate(gradeSchemeProvider);
                      ref.invalidate(examResultsProvider(_exam.id));
                    }
                  },
                  icon: const Icon(LucideIcons.graduationCap, size: 14, color: Colors.white),
                  label: Text('Pass: $passMarkStr%', style: const TextStyle(fontSize: 12, color: Colors.white)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const Gap(8),
              ],
              FilledButton.icon(
                onPressed: () => _exportGazette(asExcel: false, gradeScheme: gradeScheme),
                icon: const Icon(LucideIcons.fileText, size: 15),
                label: const Text('Gazette PDF', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const Gap(6),
              FilledButton.icon(
                onPressed: () => _exportGazette(asExcel: true, gradeScheme: gradeScheme),
                icon: const Icon(LucideIcons.fileSpreadsheet, size: 15),
                label: const Text('Excel', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const Gap(6),
              IconButton(
                icon: const Icon(LucideIcons.refreshCw, color: Colors.white, size: 18),
                tooltip: 'Refresh Results',
                onPressed: () {
                  ref.invalidate(_examRosterProvider(rosterQuery));
                  ref.invalidate(examResultsProvider(widget.exam.id));
                },
              ),
            ],
          ),

          Expanded(
            child: rosterAsync.when(
              data: (allStudents) {
                if (allStudents.isEmpty) {
                  return AbmEmptyState(
                    icon: LucideIcons.users,
                    title: 'No students found',
                    message: _selectedShift == 'All'
                        ? 'No students enrolled in ${widget.exam.classroom}.'
                        : 'No students in ${widget.exam.classroom} for $_selectedShift.',
                  );
                }

                final results = resultsAsync.value ?? const <ExamResult>[];
                final resultsByStudent = {for (final r in results) r.studentId: r};

                // Analytics & Metrics Calculations
                final gradedResults = results.where((r) => r.maxTotal > 0).toList();
                final gradedCount = gradedResults.length;
                final totalStudents = allStudents.length;
                final evaluationPct = totalStudents > 0 ? (gradedCount / totalStudents) * 100 : 0.0;

                final classAvg = gradedResults.isNotEmpty
                    ? gradedResults.map((r) => r.percentage).reduce((a, b) => a + b) / gradedResults.length
                    : 0.0;

                ExamResult? topperResult;
                StudentModel? topperStudent;
                if (gradedResults.isNotEmpty) {
                  gradedResults.sort((a, b) => b.percentage.compareTo(a.percentage));
                  topperResult = gradedResults.first;
                  topperStudent = allStudents.where((s) => s.id == topperResult?.studentId).firstOrNull;
                }

                final passedCount = gradedResults.where((r) => GradeScheme.resultPassed(_exam, r, passMark)).length;
                final passRate = gradedResults.isNotEmpty ? (passedCount / gradedResults.length) * 100 : 0.0;

                // Grade Breakdown map (driven by configured bands + any existing result grades)
                final bands = gradeScheme?.bands ?? GradeScheme.fallback.bands;
                final gradeCounts = <String, int>{for (final b in bands) b.grade: 0};
                for (final r in gradedResults) {
                  final g = r.grade.trim();
                  if (g.isNotEmpty) {
                    gradeCounts[g] = (gradeCounts[g] ?? 0) + 1;
                  }
                }

                // Filter & Sort students (shared with Gazette PDF & Excel exports)
                final displayStudents = _filteredSortedStudents(allStudents, resultsByStudent, passMark);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                  children: [
                    _buildWorkflowBar(context, access, allStudents, results),
                    const Gap(12),
                    // Advanced Performance KPI Strip
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth > 700;
                        final kpis = [
                          _MetricStatCard(
                            label: 'Class Average',
                            value: '${classAvg.toStringAsFixed(1)}%',
                            subtext: '$gradedCount of $totalStudents graded',
                            icon: LucideIcons.trendingUp,
                            color: const Color(0xFF2563EB),
                          ),
                          _MetricStatCard(
                            label: 'Class Topper',
                            value: topperResult != null ? '${topperResult.percentage}%' : 'N/A',
                            subtext: topperStudent != null ? topperStudent.fullName : 'No records yet',
                            icon: LucideIcons.crown,
                            color: const Color(0xFFD97706),
                          ),
                          _MetricStatCard(
                            label: 'Pass Rate ($passMarkStr%+)',
                            value: '${passRate.toStringAsFixed(1)}%',
                            subtext: '$passedCount passed evaluation',
                            icon: LucideIcons.checkCircle2,
                            color: const Color(0xFF059669),
                          ),
                          _MetricStatCard(
                            label: 'Evaluation Progress',
                            value: '${evaluationPct.toStringAsFixed(0)}%',
                            subtext: '$gradedCount / $totalStudents students evaluated',
                            icon: LucideIcons.pieChart,
                            color: const Color(0xFF7C3AED),
                          ),
                        ];

                        if (isWide) {
                          return Row(
                            children: [
                              for (int i = 0; i < kpis.length; i++) ...[
                                if (i > 0) const Gap(10),
                                Expanded(child: kpis[i]),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Row(children: [Expanded(child: kpis[0]), const Gap(10), Expanded(child: kpis[1])]),
                            const Gap(10),
                            Row(children: [Expanded(child: kpis[2]), const Gap(10), Expanded(child: kpis[3])]),
                          ],
                        );
                      },
                    ),

                    const Gap(14),

                    // Interactive Grade Distribution Filter Bar
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.cardBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Grade Breakdown & Filter',
                                style: typography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.textSecondary),
                              ),
                              if (_gradeFilter != 'All')
                                TextButton(
                                  onPressed: () => setState(() => _gradeFilter = 'All'),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  child: const Text('Clear grade filter', style: TextStyle(fontSize: 11)),
                                ),
                            ],
                          ),
                          const Gap(8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: Text('All (${gradedResults.length})', style: const TextStyle(fontSize: 11)),
                                  selected: _gradeFilter == 'All',
                                  onSelected: (val) {
                                    if (val) setState(() => _gradeFilter = 'All');
                                  },
                                  visualDensity: VisualDensity.compact,
                                ),
                                for (final entry in gradeCounts.entries) ...[
                                  const Gap(6),
                                  ChoiceChip(
                                    label: Text('${entry.key}: ${entry.value}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                    selected: _gradeFilter == entry.key,
                                    onSelected: (val) {
                                      setState(() => _gradeFilter = val ? entry.key : 'All');
                                    },
                                    selectedColor: gradeColor(context, entry.key).withValues(alpha: 0.2),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Gap(12),

                    // Search, Shift, Status & View Mode Controls
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.cardBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onChanged: (val) => setState(() => _search = val.trim()),
                                  decoration: InputDecoration(
                                    hintText: 'Search student by name or roll number...',
                                    prefixIcon: const Icon(LucideIcons.search, size: 16),
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.border)),
                                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: colors.border)),
                                  ),
                                ),
                              ),
                              const Gap(10),
                              // View mode toggle
                              Container(
                                decoration: BoxDecoration(
                                  color: colors.background,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(LucideIcons.layoutList, size: 16),
                                      tooltip: 'Student Cards',
                                      color: _viewMode == _ResultViewMode.cards ? colors.primary : colors.textSecondary,
                                      onPressed: () => setState(() => _viewMode = _ResultViewMode.cards),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    IconButton(
                                      icon: const Icon(LucideIcons.table, size: 16),
                                      tooltip: 'Marks Matrix Table',
                                      color: _viewMode == _ResultViewMode.matrix ? colors.primary : colors.textSecondary,
                                      onPressed: () => setState(() => _viewMode = _ResultViewMode.matrix),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    IconButton(
                                      icon: const Icon(LucideIcons.barChart2, size: 16),
                                      tooltip: 'Subject Analytics',
                                      color: _viewMode == _ResultViewMode.analytics ? colors.primary : colors.textSecondary,
                                      onPressed: () => setState(() => _viewMode = _ResultViewMode.analytics),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Gap(10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Shift Chip — shift-specific exams stay locked to their own shift so
                              // teachers never view or save Shift-1 students into a Shift-2 exam.
                              if (_exam.shift == 'Shift-1' || _exam.shift == 'Shift-2')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                                  ),
                                  child: Text(
                                    '${_exam.shift} Only',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary),
                                  ),
                                )
                              else
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: ['All', 'Shift-1', 'Shift-2'].map((s) {
                                    final isSel = _selectedShift == s;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: ChoiceChip(
                                        label: Text(s == 'All' ? 'All Shifts' : s, style: const TextStyle(fontSize: 11)),
                                        selected: isSel,
                                        onSelected: (val) {
                                          if (val) setState(() => _selectedShift = s);
                                        },
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              const Gap(8),
                              // Status Chip
                              DropdownButton<String>(
                                value: _statusFilter,
                                underline: const SizedBox.shrink(),
                                style: TextStyle(fontSize: 12, color: colors.textPrimary, fontWeight: FontWeight.w600),
                                items: const [
                                  DropdownMenuItem(value: 'All', child: Text('All Statuses')),
                                  DropdownMenuItem(value: 'Graded', child: Text('Graded Only')),
                                  DropdownMenuItem(value: 'Pending', child: Text('Pending Only')),
                                  DropdownMenuItem(value: 'Passed', child: Text('Passed Only')),
                                  DropdownMenuItem(value: 'Failed', child: Text('Failed Only')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _statusFilter = v);
                                },
                              ),
                              const Gap(8),
                              // Sort by
                              DropdownButton<String>(
                                value: _sortBy,
                                underline: const SizedBox.shrink(),
                                style: TextStyle(fontSize: 12, color: colors.textPrimary, fontWeight: FontWeight.w600),
                                items: const [
                                  DropdownMenuItem(value: 'Rank', child: Text('Sort: Highest Score')),
                                  DropdownMenuItem(value: 'Name', child: Text('Sort: Name (A-Z)')),
                                  DropdownMenuItem(value: 'Roll', child: Text('Sort: Admission / Roll')),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _sortBy = v);
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const Gap(14),

                    // Results content depending on View Mode
                    if (displayStudents.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(32),
                        alignment: Alignment.center,
                        child: Text('No students match the selected filters.', style: typography.bodyMediumSemiBold),
                      )
                    else if (_viewMode == _ResultViewMode.cards)
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayStudents.length,
                        separatorBuilder: (_, _) => const Gap(10),
                        itemBuilder: (context, i) {
                          final student = displayStudents[i];
                          final result = resultsByStudent[student.id];
                          final rankIndex = i + 1;

                          return _StudentResultDetailedCard(
                            student: student,
                            result: result,
                            exam: _exam,
                            passMark: passMark,
                            rank: _sortBy == 'Rank' ? rankIndex : null,
                            onEditMarks: () async {
                              final saved = await showModalBottomSheet<bool>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: colors.cardBackground,
                                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                                builder: (_) => _MarksSheet(
                                  exam: _exam,
                                  student: student,
                                  existing: result,
                                  studentsList: displayStudents,
                                  currentIndex: i,
                                  onExamChanged: (e) => setState(() => _exam = e),
                                ),
                              );
                              if (saved == true) {
                                ref.invalidate(examResultsProvider(_exam.id));
                              }
                            },
                            onDownloadReport: result == null
                                ? null
                                : () => printReportCard(
                                      exam: _exam,
                                      result: result,
                                      studentName: student.fullName,
                                      admissionNumber: student.admissionNumber,
                                      holdReason: result.hold ? result.holdReason : '',
                                      scheme: gradeScheme,
                                    ),
                            onToggleHold: (!access.canEditAll || result == null)
                                ? null
                                : () => _holdOrReleaseSingle(student, result),
                          );
                        },
                      )
                    else if (_viewMode == _ResultViewMode.matrix)
                      _ExamMarksMatrixTable(
                        exam: _exam,
                        passMark: passMark,
                        students: displayStudents,
                        resultsByStudent: resultsByStudent,
                        onEditMarks: (student, res) async {
                          final saved = await showModalBottomSheet<bool>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: colors.cardBackground,
                            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
                            builder: (_) => _MarksSheet(
                              exam: _exam,
                              student: student,
                              existing: res,
                              onExamChanged: (e) => setState(() => _exam = e),
                            ),
                          );
                          if (saved == true) {
                            ref.invalidate(examResultsProvider(_exam.id));
                          }
                        },
                      )
                    else
                      _ExamSubjectAnalyticsView(
                        exam: _exam,
                        passMark: passMark,
                        results: results,
                        students: allStudents,
                      ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => AbmErrorView(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(_examRosterProvider(rosterQuery)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Metric Stat Card Widget ─────────────────────────────────────────────────

class _MetricStatCard extends StatelessWidget {
  const _MetricStatCard({
    required this.label,
    required this.value,
    required this.subtext,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String subtext;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.typography;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: t.bodySmall.copyWith(color: colors.textSecondary, fontSize: 11)),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 14, color: color),
              ),
            ],
          ),
          const Gap(4),
          Text(value, style: t.h3.copyWith(fontWeight: FontWeight.bold)),
          Text(subtext, style: t.bodySmall.copyWith(color: colors.textSecondary, fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

// ─── Detailed Student Result Card ────────────────────────────────────────────

class _StudentResultDetailedCard extends StatelessWidget {
  const _StudentResultDetailedCard({
    required this.student,
    required this.result,
    required this.exam,
    this.passMark = 40,
    this.rank,
    required this.onEditMarks,
    this.onDownloadReport,
    this.onToggleHold,
  });

  final StudentModel student;
  final ExamResult? result;
  final Exam exam;
  final double passMark;
  final int? rank;
  final VoidCallback onEditMarks;
  final VoidCallback? onDownloadReport;
  final VoidCallback? onToggleHold;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;

    Color rankBadgeColor = colors.primary;
    if (rank == 1) rankBadgeColor = const Color(0xFFD97706); // Gold
    if (rank == 2) rankBadgeColor = const Color(0xFF64748B); // Silver
    if (rank == 3) rankBadgeColor = const Color(0xFFB45309); // Bronze

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Rank Badge if applicable
              if (rank != null && result != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rankBadgeColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '#$rank',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: rankBadgeColor,
                    ),
                  ),
                ),
                const Gap(10),
              ] else ...[
                abmInitialsAvatar(context, student.fullName),
                const Gap(10),
              ],

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.fullName, style: typography.bodyMediumSemiBold),
                    const Gap(2),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        if (student.admissionNumber.isNotEmpty)
                          Text('ID: ${student.admissionNumber}', style: typography.bodySmall.copyWith(fontSize: 11, color: colors.textSecondary)),
                        if (student.shift != null && student.shift!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(student.shift!, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold)),
                          ),
                        if (result?.hold == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(LucideIcons.pauseCircle, size: 10, color: Color(0xFFB91C1C)),
                              const Gap(3),
                              Text(
                                result!.holdReason.isNotEmpty ? 'On hold · ${result!.holdReason}' : 'On hold',
                                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFFB91C1C)),
                              ),
                            ]),
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // Grade & Pass/Fail badges or Pending pill
              if (result != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (result!.maxTotal > 0) ...[
                      AbmStatusPill(
                        label: GradeScheme.resultPassed(exam, result, passMark) ? 'PASS' : 'FAIL',
                        color: GradeScheme.resultPassed(exam, result, passMark) ? colors.green : colors.red,
                      ),
                      const Gap(6),
                    ],
                    AbmStatusPill(label: result!.grade, color: gradeColor(context, result!.grade)),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: const Text('Pending Marks', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
                ),
            ],
          ),

          const Gap(12),

          // Total and Percentage
          if (result != null) ...[
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: result!.percentage / 100,
                      backgroundColor: const Color(0xFFF1F5F9),
                      valueColor: AlwaysStoppedAnimation<Color>(gradeColor(context, result!.grade)),
                      minHeight: 6,
                    ),
                  ),
                ),
                const Gap(12),
                Text(
                  '${result!.total} / ${result!.maxTotal} (${result!.percentage}%)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Gap(10),

            // Subject marks chips
            Wrap(
              spacing: 6,
              runSpacing: 5,
              children: result!.marks.map((m) {
                final subj = exam.subjects.where((s) => s.name == m.subject).firstOrNull;
                final max = subj != null ? exam.subjectMaxTotal(subj) : 100;
                final earned = (subj != null && exam.hasInternalFor(subj)) ? m.combined : m.score;
                final pct = max > 0 ? (earned / max) * 100 : 0;
                final subjPass = subj?.effectivePassMark(passMark) ?? passMark;
                final isPassing = pct >= subjPass;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPassing ? const Color(0xFFF8FAFC) : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: isPassing ? colors.border : const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(m.subject, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
                      const Gap(4),
                      Text(
                        '$earned/$max (${pct.toStringAsFixed(0)}%)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isPassing ? colors.primary : colors.red,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

            if (result!.remarks.isNotEmpty) ...[
              const Gap(8),
              Text(
                'Remark: ${result!.remarks}',
                style: typography.bodySmall.copyWith(fontSize: 11, fontStyle: FontStyle.italic, color: colors.textSecondary),
              ),
            ],
          ],

          const Gap(12),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: onEditMarks,
                  icon: const Icon(LucideIcons.pencil, size: 14),
                  label: Text(result == null ? 'Enter Marks' : 'Edit Marks', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              if (onToggleHold != null) ...[
                const Gap(8),
                IconButton.outlined(
                  onPressed: onToggleHold,
                  icon: Icon(
                    result?.hold == true ? LucideIcons.playCircle : LucideIcons.pauseCircle,
                    size: 16,
                    color: result?.hold == true ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                  ),
                  tooltip: result?.hold == true ? 'Release result' : 'Hold result (with reason)',
                  visualDensity: VisualDensity.compact,
                ),
              ],
              if (onDownloadReport != null) ...[
                const Gap(8),
                IconButton.outlined(
                  onPressed: onDownloadReport,
                  icon: const Icon(LucideIcons.printer, size: 16),
                  tooltip: 'Print Report Card',
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Marks Matrix Table View (Spreadsheet Style) ─────────────────────────────

class _ExamMarksMatrixTable extends StatelessWidget {
  const _ExamMarksMatrixTable({
    required this.exam,
    required this.passMark,
    required this.students,
    required this.resultsByStudent,
    required this.onEditMarks,
  });

  final Exam exam;
  final double passMark;
  final List<StudentModel> students;
  final Map<String, ExamResult> resultsByStudent;
  final void Function(StudentModel student, ExamResult? existing) onEditMarks;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(colors.primary.withValues(alpha: 0.05)),
          columnSpacing: 18,
          columns: [
            const DataColumn(label: Text('#', style: TextStyle(fontWeight: FontWeight.bold))),
            const DataColumn(label: Text('Student Name', style: TextStyle(fontWeight: FontWeight.bold))),
            const DataColumn(label: Text('Shift', style: TextStyle(fontWeight: FontWeight.bold))),
            ...exam.subjects.map(
              (s) {
                final pmTxt = s.passMark != null
                    ? ' · ≥${s.passMark! % 1 == 0 ? s.passMark!.toInt() : s.passMark}%'
                    : '';
                return DataColumn(
                  label: Text('${s.name}\n(${exam.subjectMaxTotal(s)}$pmTxt)', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                );
              },
            ),
            const DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))),
            const DataColumn(label: Text('%', style: TextStyle(fontWeight: FontWeight.bold))),
            const DataColumn(label: Text('Grade', style: TextStyle(fontWeight: FontWeight.bold))),
            const DataColumn(label: Text('Action', style: TextStyle(fontWeight: FontWeight.bold))),
          ],
          rows: [
            for (int i = 0; i < students.length; i++) ...[
              _buildRow(context, i + 1, students[i], resultsByStudent[students[i].id]),
            ],
          ],
        ),
      ),
    );
  }

  DataRow _buildRow(BuildContext context, int index, StudentModel student, ExamResult? result) {
    final colors = context.colors;
    final marksMap = {for (final m in (result?.marks ?? const <ExamMark>[])) m.subject: m};

    return DataRow(
      cells: [
        DataCell(Text('$index', style: const TextStyle(fontWeight: FontWeight.bold))),
        DataCell(
          Text(student.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        DataCell(Text(student.shift ?? exam.shift, style: const TextStyle(fontSize: 11))),
        ...exam.subjects.map((subj) {
          final mk = marksMap[subj.name];
          final hasInt = exam.hasInternalFor(subj);
          final score = mk == null ? null : (hasInt ? mk.combined : mk.score);
          final max = exam.subjectMaxTotal(subj);
          final subjPass = subj.effectivePassMark(passMark);
          final failed = score != null && max > 0 && (score / max) * 100 < subjPass;
          return DataCell(
            Center(
              child: Text(
                score != null ? score.toString() : '-',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: failed ? colors.red : colors.textPrimary,
                ),
              ),
            ),
          );
        }),
        DataCell(Text(result != null ? '${result.total}/${result.maxTotal}' : '-', style: const TextStyle(fontWeight: FontWeight.bold))),
        DataCell(Text(result != null ? '${result.percentage}%' : '-', style: const TextStyle(fontWeight: FontWeight.bold))),
        DataCell(
          result != null
              ? () {
                  final passed = GradeScheme.resultPassed(exam, result, passMark);
                  final label = result.maxTotal > 0 ? (passed ? result.grade : 'F') : result.grade;
                  final col = (result.maxTotal > 0 && !passed) ? colors.red : gradeColor(context, label);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: col.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: col)),
                  );
                }()
              : const Text('-'),
        ),
        DataCell(
          IconButton(
            icon: const Icon(LucideIcons.pencil, size: 14),
            tooltip: 'Enter Marks',
            onPressed: () => onEditMarks(student, result),
          ),
        ),
      ],
    );
  }
}

// ─── Subject Analytics View ──────────────────────────────────────────────────

class _ExamSubjectAnalyticsView extends StatelessWidget {
  const _ExamSubjectAnalyticsView({
    required this.exam,
    required this.passMark,
    required this.results,
    required this.students,
  });

  final Exam exam;
  final double passMark;
  final List<ExamResult> results;
  final List<StudentModel> students;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final studentIds = {for (final s in students) s.id};
    final scopedResults = results.where((r) => studentIds.contains(r.studentId)).toList();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: exam.subjects.length,
      separatorBuilder: (_, _) => const Gap(12),
      itemBuilder: (_, i) {
        final subj = exam.subjects[i];
        final max = exam.subjectMaxTotal(subj);
        final subjPass = subj.effectivePassMark(passMark);
        final hasInt = exam.hasInternalFor(subj);

        // Gather scores for this subject
        final scores = <num>[];
        for (final r in scopedResults) {
          final m = r.marks.where((mk) => mk.subject == subj.name).firstOrNull;
          if (m != null) scores.add(hasInt ? m.combined : m.score);
        }

        final count = scores.length;
        final avg = count > 0 ? scores.reduce((a, b) => a + b) / count : 0.0;
        final highest = count > 0 ? scores.reduce((a, b) => a > b ? a : b) : 0;
        final lowest = count > 0 ? scores.reduce((a, b) => a < b ? a : b) : 0;
        final passingCount = count > 0 && max > 0
            ? scores.where((s) => (s / max) * 100 >= subjPass).length
            : 0;
        final passPct = count > 0 ? (passingCount / count) * 100 : 0.0;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(LucideIcons.bookOpen, size: 18, color: colors.primary),
                      ),
                      const Gap(10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(subj.name, style: typography.bodyLargeSemiBold),
                          Text(
                            subj.teacher.isNotEmpty ? 'Teacher: ${subj.teacher}' : 'Max Marks: ${subj.maxMarks}',
                            style: typography.bodySmall.copyWith(color: colors.textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Max: ${subj.maxMarks}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colors.primary),
                    ),
                  ),
                ],
              ),
              const Gap(14),
              Row(
                children: [
                  Expanded(
                    child: _analyticBox(context, 'Average', '${avg.toStringAsFixed(1)} / ${subj.maxMarks}', colors.primary),
                  ),
                  const Gap(8),
                  Expanded(
                    child: _analyticBox(context, 'Highest', '$highest / ${subj.maxMarks}', colors.green),
                  ),
                  const Gap(8),
                  Expanded(
                    child: _analyticBox(context, 'Lowest', '$lowest / ${subj.maxMarks}', colors.red),
                  ),
                  const Gap(8),
                  Expanded(
                    child: _analyticBox(context, 'Pass Rate', '${passPct.toStringAsFixed(0)}%', colors.warning),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _analyticBox(BuildContext context, String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600)),
          const Gap(2),
          Text(val, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}

// ─── Real-Time Interactive Marks Sheet Modal ─────────────────────────────────

class _MarksSheet extends ConsumerStatefulWidget {
  const _MarksSheet({
    required this.exam,
    required this.student,
    this.existing,
    this.studentsList,
    this.currentIndex,
    this.onExamChanged,
  });

  final Exam exam;
  final StudentModel student;
  final ExamResult? existing;
  final List<StudentModel>? studentsList;
  final int? currentIndex;
  // Called when this sheet turns internal marks on/off for the exam, so the
  // parent screen can refresh its copy (and every other student's sheet).
  final ValueChanged<Exam>? onExamChanged;

  @override
  ConsumerState<_MarksSheet> createState() => _MarksSheetState();
}

class _MarksSheetState extends ConsumerState<_MarksSheet> {
  late final Map<String, TextEditingController> _ctrls;       // external exam mark
  late final Map<String, TextEditingController> _classCtrls;  // class-teacher internal
  late final Map<String, TextEditingController> _subjCtrls;   // subject-teacher internal
  late final Map<String, String> _initialScore;
  late final Map<String, String> _initialClassInt;
  late final Map<String, String> _initialSubjInt;
  late final TextEditingController _commonCtCtrl;
  late final TextEditingController _remarks;
  late Exam _exam; // live copy — updated in place when internal marks are enabled
  bool _saving = false;
  bool _enablingInternals = false;
  bool _suppressRecompute = false;
  ExamAccess _access = const ExamAccess();

  num _computedTotal = 0;
  num _computedMaxTotal = 0;
  num _computedPercentage = 0;
  String _computedGrade = 'F';

  String _fmt(num? v) => v == null || v == 0 ? '' : (v % 1 == 0 ? v.toInt().toString() : v.toString());

  @override
  void initState() {
    super.initState();
    _exam = widget.exam;
    _access = ref.read(examAccessProvider(_exam.id)).value ?? const ExamAccess();
    final resolvedExisting = widget.existing ??
        ref.read(examResultsProvider(_exam.id)).value?.where((r) => r.studentId == widget.student.id).firstOrNull;
    final existing = {for (final m in resolvedExisting?.marks ?? const []) m.subject: m};
    _initialScore = {for (final s in _exam.subjects) s.name: _fmt(existing[s.name]?.score)};
    _initialClassInt = {for (final s in _exam.subjects) s.name: _fmt(existing[s.name]?.classInternal)};
    _initialSubjInt = {for (final s in _exam.subjects) s.name: _fmt(existing[s.name]?.subjectInternal)};
    _ctrls = {for (final s in _exam.subjects) s.name: TextEditingController(text: _initialScore[s.name])};
    _classCtrls = {for (final s in _exam.subjects) s.name: TextEditingController(text: _initialClassInt[s.name])};
    _subjCtrls = {for (final s in _exam.subjects) s.name: TextEditingController(text: _initialSubjInt[s.name])};
    final intSubs = _exam.subjects.where(_exam.hasInternalFor).toList();
    final firstCt = intSubs.isNotEmpty ? (_initialClassInt[intSubs.first.name] ?? '') : '';
    final allSameCt = firstCt.isNotEmpty && intSubs.every((s) => (_initialClassInt[s.name] ?? '') == firstCt);
    _commonCtCtrl = TextEditingController(text: allSameCt ? firstCt : '');
    _remarks = TextEditingController(text: resolvedExisting?.remarks ?? '');

    for (final c in [..._ctrls.values, ..._classCtrls.values, ..._subjCtrls.values]) {
      c.addListener(_recomputeTotals);
    }
    _recomputeTotals(notify: false);
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    try {
      final a = await ref.read(examRepositoryProvider).getMyAccess(widget.exam.id);
      if (mounted) setState(() => _access = a);
    } catch (_) {
      // Keep the default; the server still enforces per-field permissions.
    }
  }

  num _clamp(String? text, num max) {
    final v = num.tryParse((text ?? '').trim().replaceAll(',', '.')) ?? 0;
    return v < 0 ? 0 : (v > max ? max : v);
  }

  void _applyCommonCt(String raw) {
    final val = raw.trim();
    if (_commonCtCtrl.text != raw) {
      _commonCtCtrl.value = TextEditingValue(text: raw, selection: TextSelection.collapsed(offset: raw.length));
    }
    _suppressRecompute = true;
    try {
      for (final s in _exam.subjects) {
        if (_exam.hasInternalFor(s)) {
          _classCtrls[s.name]?.text = val;
        }
      }
    } finally {
      _suppressRecompute = false;
    }
    _recomputeTotals();
  }

  void _recomputeTotals({bool notify = true}) {
    if (_suppressRecompute) return;
    final e = _exam;
    num total = 0;
    num maxTotal = 0;
    bool anySubjFailed = false;
    final scheme = ref.read(gradeSchemeProvider).value ?? GradeScheme.fallback;
    for (final s in e.subjects) {
      final hasInt = e.hasInternalFor(s);
      num val = _clamp(_ctrls[s.name]?.text, s.maxMarks);
      if (hasInt) {
        val += _clamp(_classCtrls[s.name]?.text, e.classInternalMax) + _clamp(_subjCtrls[s.name]?.text, e.subjectInternalMax);
      }
      final subjMax = s.maxMarks + (hasInt ? e.internalMax : 0);
      final subjPass = s.effectivePassMark(scheme.passMark);
      if (subjMax > 0 && (val / subjMax) * 100 < subjPass) {
        anySubjFailed = true;
      }
      total += val;
      maxTotal += subjMax;
    }
    final pct = maxTotal > 0 ? (total / maxTotal) * 100 : 0.0;
    final g = (anySubjFailed || pct < scheme.passMark) ? scheme.failingGrade : scheme.gradeFor(pct);
    final nextTotal = (total * 10).round() / 10;
    final nextPct = (pct * 10).round() / 10;

    if (!notify) {
      _computedTotal = nextTotal;
      _computedMaxTotal = maxTotal;
      _computedPercentage = nextPct;
      _computedGrade = g;
      return;
    }
    if (!mounted) return;
    setState(() {
      _computedTotal = nextTotal;
      _computedMaxTotal = maxTotal;
      _computedPercentage = nextPct;
      _computedGrade = g;
    });
  }

  @override
  void dispose() {
    for (final c in [..._ctrls.values, ..._classCtrls.values, ..._subjCtrls.values]) {
      c.dispose();
    }
    _commonCtCtrl.dispose();
    _remarks.dispose();
    super.dispose();
  }

  // A compact labeled number field; read-only when the user may not edit it.
  Widget _markField(BuildContext context, TextEditingController c, num max, bool enabled, String label) {
    final colors = context.colors;
    return SizedBox(
      width: 100,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.typography.caption.copyWith(fontSize: 10, color: colors.textSecondary)),
          const Gap(2),
          TextField(
            controller: c,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              border: const OutlineInputBorder(),
              suffixText: '/$max',
              suffixStyle: const TextStyle(fontSize: 10),
              filled: !enabled,
              fillColor: enabled ? null : colors.border.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }

  // Admin/head turns on internal assessment for this exam (2 + 3 per subject).
  // The server update is idempotent; the returned exam immediately drives the
  // extra fields here and, via the callback, in the parent screen.
  Future<void> _enableInternals() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _enablingInternals = true);
    try {
      final updated = await ref.read(examRepositoryProvider).updateExam(
            _exam.id,
            internalEnabled: true,
            classInternalMax: 2,
            subjectInternalMax: 3,
          );
      if (!mounted) return;
      setState(() => _exam = updated);
      _recomputeTotals();
      widget.onExamChanged?.call(updated);
      ref.invalidate(examResultsProvider(updated.id));
      messenger.showSnackBar(const SnackBar(
        content: Text('Internal marks enabled — enter Class (CT) and Subject (ST) marks below.'),
      ));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _enablingInternals = false);
    }
  }

  void _popAndMaybeOpenNext({required bool saved, required bool proceedNext, required List<ExamResult> results}) {
    final navState = Navigator.of(context);
    final cardBg = context.colors.cardBackground;
    navState.pop(saved);
    if (!proceedNext || widget.studentsList == null || widget.currentIndex == null) return;
    final nextIdx = widget.currentIndex! + 1;
    if (nextIdx >= widget.studentsList!.length || !navState.mounted) return;
    final nextStudent = widget.studentsList![nextIdx];
    final nextExisting = results.where((r) => r.studentId == nextStudent.id).firstOrNull;
    showModalBottomSheet<bool>(
      context: navState.context,
      isScrollControlled: true,
      backgroundColor: cardBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _MarksSheet(
        exam: _exam,
        student: nextStudent,
        existing: nextExisting,
        studentsList: widget.studentsList,
        currentIndex: nextIdx,
        onExamChanged: widget.onExamChanged,
      ),
    );
  }

  Future<void> _save({bool proceedNext = false}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final e = _exam;
      final marks = <Map<String, dynamic>>[];
      for (final s in e.subjects) {
        final canScore = _access.canScore(s.name);
        final hasInt = e.hasInternalFor(s);
        final canClass = hasInt && _access.canEditClassInternal;
        if (!canScore && !canClass) continue; // not this user's to set

        final scoreTxt = _ctrls[s.name]?.text.trim() ?? '';
        final stTxt = _subjCtrls[s.name]?.text.trim() ?? '';
        final ctTxt = _classCtrls[s.name]?.text.trim() ?? '';

        final scoreDirtyOrFilled = scoreTxt.isNotEmpty || (_initialScore[s.name] ?? '').isNotEmpty;
        final stDirtyOrFilled = hasInt && (stTxt.isNotEmpty || (_initialSubjInt[s.name] ?? '').isNotEmpty);
        final ctDirtyOrFilled = canClass && (ctTxt.isNotEmpty || (_initialClassInt[s.name] ?? '').isNotEmpty);

        // Never overwrite untouched blank fields with 0 (prevents Save & Next or partial saves from wiping other teachers' marks).
        final m = <String, dynamic>{'subject': s.name};
        if (canScore) {
          if (scoreDirtyOrFilled) m['score'] = _clamp(scoreTxt, s.maxMarks);
          if (stDirtyOrFilled) m['subjectInternal'] = _clamp(stTxt, e.subjectInternalMax);
        }
        if (ctDirtyOrFilled) m['classInternal'] = _clamp(ctTxt, e.classInternalMax);

        if (m.length > 1) marks.add(m);
      }

      // Avoid creating a blank 0/0 (F) record when skipping an ungraded student.
      final remarksTxt = _access.canEditClassInternal ? _remarks.text.trim() : '';
      if (marks.isEmpty && widget.existing == null && remarksTxt.isEmpty) {
        if (mounted) {
          if (proceedNext && widget.studentsList != null && widget.currentIndex != null) {
            final cached = ref.read(examResultsProvider(e.id)).value ?? const <ExamResult>[];
            _popAndMaybeOpenNext(saved: false, proceedNext: true, results: cached);
          } else {
            setState(() => _saving = false);
            messenger.showSnackBar(const SnackBar(content: Text('Enter at least one mark before saving.')));
          }
        }
        return;
      }

      await ref.read(examRepositoryProvider).upsertResult(
            e.id,
            studentId: widget.student.id,
            marks: marks,
            remarks: _access.canEditClassInternal ? remarksTxt : null,
          );

      // Refresh results so the parent list AND the next Save & Next sheet always have live saved marks.
      final freshResults = await ref.refresh(examResultsProvider(e.id).future);

      if (mounted) {
        _popAndMaybeOpenNext(saved: true, proceedNext: proceedNext, results: freshResults);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final examShift = _exam.shift.isNotEmpty ? _exam.shift : '';
    final studentShift = widget.student.shift ?? '';
    final shiftTag = (examShift == 'Shift-1' || examShift == 'Shift-2')
        ? examShift
        : (studentShift.isNotEmpty ? studentShift : examShift);

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: colors.border, borderRadius: BorderRadius.circular(2)))),
            const Gap(14),

            // Header with Student Name & Live Grade Preview
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.student.fullName, style: typography.h4),
                      Text(
                        '${widget.exam.name} · ${widget.exam.classroom}${shiftTag.isNotEmpty ? ' · $shiftTag' : ''}',
                        style: typography.bodySmall.copyWith(color: colors.textSecondary),
                      ),
                      if (studentShift.isNotEmpty &&
                          (examShift == 'Shift-1' || examShift == 'Shift-2') &&
                          studentShift != examShift)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Warning: Student is enrolled in $studentShift, exam is $examShift.',
                            style: typography.bodySmall.copyWith(color: const Color(0xFFB91C1C), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: gradeColor(context, _computedGrade).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: gradeColor(context, _computedGrade).withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _computedGrade,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: gradeColor(context, _computedGrade)),
                      ),
                      Text(
                        '$_computedPercentage%',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: gradeColor(context, _computedGrade)),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Gap(14),

            // Real-Time Calculation Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Calculated Total:', style: typography.bodySmall.copyWith(fontWeight: FontWeight.w600)),
                  Text(
                    '$_computedTotal / $_computedMaxTotal',
                    style: TextStyle(fontWeight: FontWeight.bold, color: colors.primary),
                  ),
                ],
              ),
            ),

            const Gap(16),

            // When this class has internal marks turned off (the class master
            // switch, e.g. UKG), no per-exam toggle can bring them back — point the
            // admin to Class settings instead of showing an Enable button that
            // wouldn't take effect.
            if (_access.canEditAll && !_exam.classInternalEnabled) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.lock, size: 18, color: Color(0xFF475569)),
                    const Gap(10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Internal marks are off for this class',
                              style: typography.bodyMediumSemiBold.copyWith(color: const Color(0xFF334155))),
                          const Gap(1),
                          Text('This class is external-only (e.g. UKG). Turn internal marks on in Class settings to record them.',
                              style: typography.bodySmall.copyWith(color: const Color(0xFF475569), fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Gap(14),
            ]
            // Else — the class allows internals but this exam predates the feature
            // or was turned off: an admin/head can switch it on right here so the
            // Class (CT) and Subject (ST) fields appear for every student.
            else if (!_exam.internalEnabled && _access.canEditAll) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.sparkles, size: 18, color: Color(0xFFB45309)),
                    const Gap(10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Internal marks are off for this exam',
                              style: typography.bodyMediumSemiBold.copyWith(color: const Color(0xFF92400E))),
                          const Gap(1),
                          Text('Turn on to record Class Teacher (2) + Subject Teacher (3) marks per subject.',
                              style: typography.bodySmall.copyWith(color: const Color(0xFFB45309), fontSize: 11)),
                        ],
                      ),
                    ),
                    const Gap(10),
                    FilledButton(
                      onPressed: _enablingInternals ? null : _enableInternals,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB45309),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      child: _enablingInternals
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Enable'),
                    ),
                  ],
                ),
              ),
              const Gap(14),
            ],

            // Scope hint for teachers — makes the two-role model legible so the
            // read-only fields of subjects a teacher isn't responsible for don't
            // look like a bug. Admins/heads edit everything, so they get no note.
            if (!_access.canEditAll) ...[
              Builder(builder: (_) {
                final isCT = _access.isClassTeacher;
                final subs = _access.editableSubjects.toList()..sort();
                final String msg;
                if (isCT) {
                  msg = 'You are the Class Teacher for this class — you can enter every subject\'s marks here.';
                } else if (subs.isNotEmpty) {
                  msg = 'You can edit: ${subs.join(', ')}. Other subjects are shown read-only.';
                } else {
                  msg = 'You are not assigned to enter marks for this class.';
                }
                final blocked = subs.isEmpty && !isCT;
                final c = blocked ? const Color(0xFFB91C1C) : colors.primary;
                return Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(blocked ? LucideIcons.lock : LucideIcons.info, size: 16, color: c),
                      const Gap(8),
                      Expanded(child: Text(msg, style: typography.bodySmall.copyWith(color: c, fontSize: 11.5))),
                    ],
                  ),
                );
              }),
            ],

            // Common Class Teacher Internal (CT) quick-fill: one mark applies to every
            // internal-enabled subject for this student (still editable per subject below).
            if (_exam.internalEnabled &&
                _access.canEditClassInternal &&
                _exam.subjects.any(_exam.hasInternalFor)) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.sparkles, size: 15, color: colors.primary),
                        const Gap(6),
                        Expanded(
                          child: Text(
                            'Class Teacher Internal (CT) — Apply to all subjects',
                            style: typography.bodySmall.copyWith(fontWeight: FontWeight.bold, color: colors.primary),
                          ),
                        ),
                      ],
                    ),
                    const Gap(8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 115,
                          child: TextField(
                            controller: _commonCtCtrl,
                            onChanged: _applyCommonCt,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              labelText: 'CT / ${_exam.classInternalMax}',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                        if (_exam.classInternalMax <= 5)
                          for (int v = 0; v <= _exam.classInternalMax; v++)
                            ActionChip(
                              label: Text('$v', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _applyCommonCt('$v'),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // Subject Marks Inputs — external exam mark + (if enabled for this subject)
            // the class & subject internal portions. Fields the current user may not edit
            // are shown read-only.
            for (final s in _exam.subjects)
              Builder(builder: (_) {
                final hasInt = _exam.hasInternalFor(s);
                final subjMax = _exam.subjectMaxTotal(s);
                final extVal = _clamp(_ctrls[s.name]?.text, s.maxMarks);
                final ctVal = hasInt ? _clamp(_classCtrls[s.name]?.text, _exam.classInternalMax) : 0;
                final stVal = hasInt ? _clamp(_subjCtrls[s.name]?.text, _exam.subjectInternalMax) : 0;
                final subjTotal = extVal + ctVal + stVal;
                final subjPct = subjMax > 0 ? (subjTotal / subjMax) * 100 : 0.0;
                final hasTyped = (_ctrls[s.name]?.text.trim().isNotEmpty == true) ||
                    (hasInt && (_classCtrls[s.name]?.text.trim().isNotEmpty == true || _subjCtrls[s.name]?.text.trim().isNotEmpty == true));

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(s.name, style: typography.bodyMediumSemiBold)),
                          if (_exam.internalEnabled && !s.internalEnabled)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('External only', style: TextStyle(fontSize: 9.5, color: colors.textSecondary, fontWeight: FontWeight.w600)),
                            ),
                          if (hasTyped) ...[
                            const Gap(6),
                            Text(
                              '${subjTotal % 1 == 0 ? subjTotal.toInt() : subjTotal}/$subjMax (${subjPct.toStringAsFixed(0)}%)',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: colors.primary),
                            ),
                          ],
                        ],
                      ),
                      if (s.teacher.isNotEmpty)
                        Text('Teacher: ${s.teacher}', style: typography.bodySmall.copyWith(fontSize: 10, color: colors.textSecondary)),
                      const Gap(8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _markField(context, _ctrls[s.name]!, s.maxMarks, _access.canScore(s.name), 'Exam'),
                          if (hasInt) ...[
                            _markField(context, _classCtrls[s.name]!, _exam.classInternalMax, _access.canEditClassInternal, 'Class (CT)'),
                            _markField(context, _subjCtrls[s.name]!, _exam.subjectInternalMax, _access.canScore(s.name), 'Subject (ST)'),
                          ],
                        ],
                      ),
                    ],
                  ),
                );
              }),

            const Gap(6),
            if (_access.canEditClassInternal)
              ABMTextField(label: 'Teacher Remarks (optional)', hint: 'Any behavioral or performance note...', controller: _remarks, maxLines: 2),

            const Gap(18),

            Row(
              children: [
                Expanded(
                  child: ABMButton(
                    text: 'Save Marks',
                    isLoading: _saving,
                    onPressed: () => _save(proceedNext: false),
                  ),
                ),
                if (widget.studentsList != null && widget.currentIndex != null && widget.currentIndex! + 1 < widget.studentsList!.length) ...[
                  const Gap(10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : () => _save(proceedNext: true),
                      icon: const Icon(LucideIcons.arrowRight, size: 14),
                      label: const Text('Save & Next', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const Gap(8),
          ],
        ),
      ),
    );
  }
}

/// Admin editor for the institute-wide pass mark + grade bands.
class _GradeSchemeDialog extends ConsumerStatefulWidget {
  const _GradeSchemeDialog();
  @override
  ConsumerState<_GradeSchemeDialog> createState() => _GradeSchemeDialogState();
}

class _GradeSchemeDialogState extends ConsumerState<_GradeSchemeDialog> {
  final _passCtrl = TextEditingController();
  final List<(TextEditingController, TextEditingController)> _rows = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    GradeScheme s;
    try {
      s = await ref.read(examRepositoryProvider).getGradeScheme();
    } catch (_) {
      s = GradeScheme.fallback;
    }
    _passCtrl.text = _fmt(s.passMark);
    for (final b in s.bands) {
      _rows.add((TextEditingController(text: b.grade), TextEditingController(text: _fmt(b.min))));
    }
    if (mounted) setState(() => _loading = false);
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    _passCtrl.dispose();
    for (final r in _rows) {
      r.$1.dispose();
      r.$2.dispose();
    }
    super.dispose();
  }

  void _addRow() => setState(() => _rows.add((TextEditingController(), TextEditingController())));

  void _removeRow(int i) => setState(() {
        final r = _rows.removeAt(i);
        r.$1.dispose();
        r.$2.dispose();
      });

  Future<void> _save() async {
    final bands = <GradeBand>[];
    for (final r in _rows) {
      final g = r.$1.text.trim();
      final m = double.tryParse(r.$2.text.trim());
      if (g.isEmpty || m == null) continue;
      bands.add(GradeBand(g, m.clamp(0, 100).toDouble()));
    }
    if (bands.isEmpty) {
      showErrorSnackBar(context, 'Add at least one grade with a "from %".');
      return;
    }
    bands.sort((a, b) => b.min.compareTo(a.min));
    final pass = (double.tryParse(_passCtrl.text.trim()) ?? 40).clamp(0, 100).toDouble();
    setState(() => _saving = true);
    try {
      await ref.read(examRepositoryProvider).updateGradeScheme(GradeScheme(passMark: pass, bands: bands));
      ref.invalidate(gradeSchemeProvider);
      ref.invalidate(examsListProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showErrorSnackBar(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      title: const Text('Grade scheme'),
      content: SizedBox(
        width: context.isMobile ? double.maxFinite : 460,
        child: _loading
            ? const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Used across all exams in this institute for Pass/Fail status and report-card grades. Tip: align your lowest passing grade\'s "From %" with the Pass mark (%).',
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                  const Gap(14),
                  Row(children: [
                    const Expanded(child: Text('Pass mark (%)', style: TextStyle(fontWeight: FontWeight.w600))),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _passCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                  ]),
                  const Gap(16),
                  Row(children: [
                    Expanded(flex: 3, child: Text('Grade', style: TextStyle(fontWeight: FontWeight.w600, color: colors.textSecondary, fontSize: 12))),
                    Expanded(flex: 2, child: Text('From %', style: TextStyle(fontWeight: FontWeight.w600, color: colors.textSecondary, fontSize: 12))),
                    const SizedBox(width: 40),
                  ]),
                  const Gap(6),
                  for (int i = 0; i < _rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(flex: 3, child: TextField(controller: _rows[i].$1, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: 'A+'))),
                        const Gap(8),
                        Expanded(flex: 2, child: TextField(controller: _rows[i].$2, keyboardType: TextInputType.number, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: '90'))),
                        IconButton(onPressed: () => _removeRow(i), icon: Icon(LucideIcons.trash2, size: 18, color: colors.red), visualDensity: VisualDensity.compact),
                      ]),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(onPressed: _addRow, icon: const Icon(LucideIcons.plus, size: 16), label: const Text('Add grade')),
                  ),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || _loading ? null : _save,
          child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
        ),
      ],
    );
  }
}

/// Per-subject pass mark CRUD dialog (Create / Read / Update / Reset to Default)
/// for a specific [Exam]. Leaving any subject empty clears its override so it
/// inherits [defaultPassMark].
class _SubjectPassMarksDialog extends ConsumerStatefulWidget {
  const _SubjectPassMarksDialog({
    required this.exam,
    required this.defaultPassMark,
  });

  final Exam exam;
  final double defaultPassMark;

  @override
  ConsumerState<_SubjectPassMarksDialog> createState() => _SubjectPassMarksDialogState();
}

class _SubjectPassMarksDialogState extends ConsumerState<_SubjectPassMarksDialog> {
  late final Map<String, TextEditingController> _ctrls;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _ctrls = {
      for (final s in widget.exam.subjects)
        s.name: TextEditingController(
          text: s.passMark == null
              ? ''
              : (s.passMark! % 1 == 0 ? '${s.passMark!.toInt()}' : '${s.passMark}'),
        ),
    };
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final payload = <String, double?>{};
    for (final s in widget.exam.subjects) {
      final raw = _ctrls[s.name]?.text.trim() ?? '';
      if (raw.isEmpty) {
        payload[s.name] = null;
      } else {
        final parsed = double.tryParse(raw);
        if (parsed == null || parsed < 0 || parsed > 100) {
          messenger.showSnackBar(
            SnackBar(content: Text('Enter a valid pass % (0–100) for ${s.name}, or leave blank for default.')),
          );
          return;
        }
        payload[s.name] = (parsed * 100).round() / 100;
      }
    }

    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(examRepositoryProvider)
          .updateSubjectPassMarks(widget.exam.id, payload);
      if (mounted) Navigator.of(context).pop(updated);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final def = widget.defaultPassMark;
    final defStr = def % 1 == 0 ? '${def.toInt()}' : '$def';

    return AlertDialog(
      title: const Row(
        children: [
          Icon(LucideIcons.sliders, size: 18),
          Gap(8),
          Expanded(child: Text('Per-Subject Pass Marks')),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Override the pass % for individual subjects, or leave blank / reset to use the institute default ($defStr%). Saving recalculates exam grades automatically.',
                style: TextStyle(fontSize: 12, color: colors.textSecondary),
              ),
              const Gap(8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                            for (final c in _ctrls.values) {
                              c.clear();
                            }
                          }),
                  icon: const Icon(LucideIcons.rotateCcw, size: 14),
                  label: Text('Reset All to $defStr%', style: const TextStyle(fontSize: 12)),
                ),
              ),
              const Gap(4),
              for (final s in widget.exam.subjects)
                Builder(
                  builder: (_) {
                    final ctrl = _ctrls[s.name]!;
                    final customVal = double.tryParse(ctrl.text.trim());
                    final effPass = customVal != null ? customVal.clamp(0, 100).toDouble() : def;
                    final max = widget.exam.subjectMaxTotal(s);
                    final minScore = (max * effPass) / 100;
                    final minStr = minScore % 1 == 0 ? '${minScore.toInt()}' : minScore.toStringAsFixed(1);
                    final isCustom = ctrl.text.trim().isNotEmpty;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isCustom ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isCustom ? const Color(0xFFFDE68A) : colors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                const Gap(2),
                                Text(
                                  'Max: $max  ·  Min to pass: $minStr ($effPass%)${isCustom ? ' · Custom' : ' · Default'}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isCustom ? const Color(0xFFB45309) : colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Gap(8),
                          SizedBox(
                            width: 82,
                            child: TextField(
                              controller: ctrl,
                              enabled: !_saving,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                              textAlign: TextAlign.center,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: Colors.white,
                                border: const OutlineInputBorder(),
                                hintText: '$defStr%',
                                suffixText: '%',
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: (!_saving && isCustom)
                                ? () => setState(() => ctrl.clear())
                                : null,
                            icon: const Icon(LucideIcons.rotateCcw, size: 15),
                            tooltip: 'Reset to default ($defStr%)',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Save'),
        ),
      ],
    );
  }
}
