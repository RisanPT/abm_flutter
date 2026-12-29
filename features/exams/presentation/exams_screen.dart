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
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

// Grade accent, mapped to the design-token palette (context kept for call-site
// compatibility; colour is token-driven).
Color gradeColor(BuildContext context, String g) {
  if (g == 'A+' || g == 'A') return AbmTokens.success;
  if (g == 'B' || g == 'C') return AbmTokens.brand;
  if (g == 'D') return AbmTokens.warning;
  return AbmTokens.danger;
}

const List<String> kStandardExamHeadings = [
  'Class Test 1',
  'Half-Yearly Exams',
  'Class Test 2',
  'Final Exams',
];

// Distinct accent per exam category, drawn from the token palette.
Color getExamGroupColor(String groupName) {
  final lower = groupName.toLowerCase();
  if (lower.contains('test 1')) return AbmTokens.brand;
  if (lower.contains('half-yearly') || lower.contains('mid-term') || lower.contains('term 1')) {
    return AbmTokens.success;
  }
  if (lower.contains('test 2')) return AbmTokens.gold;
  if (lower.contains('final') || lower.contains('annual') || lower.contains('term 2')) {
    return AbmTokens.warning;
  }
  return AbmTokens.brand;
}

IconData getExamGroupIcon(String groupName) {
  final lower = groupName.toLowerCase();
  if (lower.contains('test 1')) return LucideIcons.fileCheck2;
  if (lower.contains('half-yearly') || lower.contains('mid-term')) return LucideIcons.award;
  if (lower.contains('test 2')) return LucideIcons.fileText;
  if (lower.contains('final') || lower.contains('annual')) return LucideIcons.trophy;
  return LucideIcons.bookOpen;
}

// A small token-styled pill for a shift tag (Shift-1 brand, Shift-2 gold).
Widget _shiftTag(String shift) {
  final s = shift.isEmpty ? 'Shift-1' : shift;
  final c = s == 'Shift-2' ? AbmTokens.gold : AbmTokens.brand;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
    child: Text(s, style: AbmType.tiny.copyWith(color: c, fontWeight: FontWeight.w700)),
  );
}

// A neutral token-styled tag used for small meta chips (term, shift labels…).
Widget _metaTag(String label, {Color? color}) {
  final c = color ?? AbmTokens.muted;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
    child: Text(label, style: AbmType.tiny.copyWith(color: c, fontWeight: FontWeight.w700)),
  );
}

// A token-styled selectable filter chip (optionally with an icon + accent),
// replacing Material ChoiceChip across the screen.
Widget _tokenChoiceChip({
  required String label,
  required bool selected,
  required VoidCallback onTap,
  IconData? icon,
  Color? accent,
}) {
  final c = accent ?? AbmTokens.brand;
  final fg = selected ? AbmTokens.onBrand : AbmTokens.ink;
  return AbmPressable(
    onTap: onTap,
    haptic: true,
    semanticLabel: label,
    borderRadius: AbmTokens.brFull,
    child: AnimatedContainer(
      duration: AbmTokens.fast,
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      decoration: BoxDecoration(
        color: selected ? c : AbmTokens.fill,
        borderRadius: AbmTokens.brFull,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: selected ? AbmTokens.onBrand : c),
            const SizedBox(width: AbmTokens.s4),
          ],
          Text(label, style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    ),
  );
}

// Token-styled dropdown decoration for the filter/select menus.
InputDecoration _tokenDropdownDecoration(String label, IconData icon) {
  return InputDecoration(
    isDense: true,
    labelText: label,
    labelStyle: AbmType.secondary,
    filled: true,
    fillColor: AbmTokens.fill,
    prefixIcon: Icon(icon, size: 16, color: AbmTokens.muted),
    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    focusedBorder: const OutlineInputBorder(
      borderRadius: AbmTokens.br8,
      borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
    ),
  );
}

/// Token-styled labelled text field — the redesign replacement for the legacy
/// ABMTextField (label + hint + controller, optional keyboard/onChanged/maxLines).
class _AbmField extends StatelessWidget {
  const _AbmField({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType,
    this.onChanged,
    this.maxLines = 1,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700)),
        const SizedBox(height: AbmTokens.s8),
        TextFormField(
          controller: controller,
          onChanged: onChanged,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: AbmType.body,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AbmType.secondary,
            isDense: true,
            filled: true,
            fillColor: AbmTokens.fill,
            contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
            border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
            enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
            focusedBorder: const OutlineInputBorder(
              borderRadius: AbmTokens.br8,
              borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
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
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          const SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: 'My Results',
              subtitle: 'Academic progress and report cards',
            ),
          ),
          const AbmHairline(),
          Expanded(
            child: async.when(
              data: (results) {
                if (results.isEmpty) {
                  return const AbmEmpty(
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
                  padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
                  children: [
                    // Performance Banner
                    Container(
                      padding: const EdgeInsets.all(AbmTokens.s16),
                      decoration: BoxDecoration(
                        color: AbmTokens.brand,
                        borderRadius: BorderRadius.circular(AbmTokens.r20),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            padding: const EdgeInsets.all(5),
                            decoration: const BoxDecoration(
                              color: AbmTokens.onBrand,
                              shape: BoxShape.circle,
                            ),
                            child: Image.asset(
                              'assets/images/abm_logo.png',
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const Icon(LucideIcons.graduationCap, color: AbmTokens.brand, size: 26),
                            ),
                          ),
                          const SizedBox(width: AbmTokens.s16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  studentName,
                                  style: AbmType.name.copyWith(color: AbmTokens.onBrand),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  admissionNumber.isNotEmpty
                                      ? 'ID: $admissionNumber · ${results.length} evaluations published across ${grouped.length} exam cycles'
                                      : '${results.length} evaluations published across ${grouped.length} exam cycles',
                                  style: AbmType.secondary.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.85)),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${overallPct.toStringAsFixed(1)}%',
                                style: AbmType.title.copyWith(color: AbmTokens.onBrand),
                              ),
                              Text(
                                'Overall Avg',
                                style: AbmType.tiny.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.8)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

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
                              const SizedBox(width: AbmTokens.s8),
                              Icon(getExamGroupIcon(headerTitle), size: 16, color: themeColor),
                              const SizedBox(width: AbmTokens.s8),
                              Expanded(
                                child: Text(
                                  headerTitle,
                                  style: AbmType.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: AbmTokens.s8),
                              _metaTag(
                                '${headerResults.length} Result${headerResults.length > 1 ? 's' : ''}',
                                color: themeColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: AbmTokens.s12),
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
                            const SizedBox(height: AbmTokens.s12),
                          ],
                          const SizedBox(height: AbmTokens.s12),
                        ],
                      );
                    }),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              error: (e, _) => AbmError(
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
    final exam = result.exam;
    final subjByName = {for (final s in exam?.subjects ?? const <ExamSubject>[]) s.name: s};

    // A held result: show only the hold notice + reason (marks are withheld).
    if (result.hold) {
      return Container(
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.dangerSoft,
          borderRadius: BorderRadius.circular(AbmTokens.r12),
          border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(LucideIcons.pauseCircle, size: 18, color: AbmTokens.danger),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: Text(exam?.name ?? 'Exam Evaluation', style: AbmType.name.copyWith(color: AbmTokens.danger))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                decoration: const BoxDecoration(color: AbmTokens.danger, borderRadius: AbmTokens.br8),
                child: Text('ON HOLD', style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: AbmTokens.s8),
            Text(
              result.holdReason.isNotEmpty
                  ? 'This result is on hold: ${result.holdReason}'
                  : 'This result is on hold. Please contact the madrasa office.',
              style: AbmType.body.copyWith(color: AbmTokens.danger),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        border: Border.all(color: AbmTokens.hairline),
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
                    Text(exam?.name ?? 'Exam Evaluation', style: AbmType.name),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (result.classroom.isNotEmpty || (exam != null && exam.classroom.isNotEmpty))
                          Text(
                            result.classroom.isNotEmpty ? result.classroom : exam!.classroom,
                            style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600),
                          ),
                        if (result.shift.isNotEmpty || (exam != null && exam.shift.isNotEmpty))
                          _shiftTag(result.shift.isNotEmpty ? result.shift : exam!.shift),
                        if (exam?.term.isNotEmpty == true)
                          Text('· ${exam!.term}', style: AbmType.secondary),
                      ],
                    ),
                  ],
                ),
              ),
              if (result.maxTotal > 0) ...[
                AbmStatusPill(
                  label: GradeScheme.resultPassed(exam, result, passMark) ? 'PASS' : 'FAIL',
                  color: GradeScheme.resultPassed(exam, result, passMark) ? AbmTokens.success : AbmTokens.danger,
                ),
                const SizedBox(width: AbmTokens.s8),
              ],
              AbmStatusPill(label: result.grade, color: gradeColor(context, result.grade)),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),

          // Total & Percentage row
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                  decoration: const BoxDecoration(
                    color: AbmTokens.fill,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Score', style: AbmType.tiny),
                      Text('${result.total} / ${result.maxTotal}', style: AbmType.name),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                  decoration: const BoxDecoration(
                    color: AbmTokens.fill,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Percentage', style: AbmType.tiny),
                      Text('${result.percentage}%', style: AbmType.name),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Subject-wise Marks Breakdown
          if (result.marks.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s12),
            Text('Subject Breakdown', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: AbmTokens.s8),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: result.marks.map((m) {
                final subj = subjByName[m.subject];
                final max = (subj != null && exam != null) ? exam.subjectMaxTotal(subj) : (subj?.maxMarks ?? 100);
                final earned = (subj != null && exam != null && exam.hasInternalFor(subj)) ? m.combined : m.score;
                final pct = max > 0 ? (earned / max) * 100 : 0;
                final subjPass = subj?.effectivePassMark(passMark) ?? passMark;
                final isPassing = pct >= subjPass;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                  decoration: BoxDecoration(
                    color: isPassing ? AbmTokens.fill : AbmTokens.dangerSoft,
                    borderRadius: AbmTokens.br8,
                    border: Border.all(
                      color: isPassing ? AbmTokens.hairline : AbmTokens.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        m.subject,
                        style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: AbmTokens.s4),
                      Text(
                        '$earned/$max (${pct.toStringAsFixed(0)}%)',
                        style: AbmType.tiny.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isPassing ? AbmTokens.brand : AbmTokens.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          if (result.remarks.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.warningSoft,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.messageSquare, size: 14, color: AbmTokens.warning),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    child: Text(
                      result.remarks,
                      style: AbmType.secondary.copyWith(color: AbmTokens.warning),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AbmTokens.s12),
          AbmButton(
            label: 'Download Official Report Card',
            onPressed: onDownload,
            kind: AbmButtonKind.secondary,
            icon: LucideIcons.download,
            expand: true,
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
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: 'Exams & Results',
              subtitle: 'Hierarchical Exam Management & Performance Center',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'New exam',
                  onTap: () => _createExam(),
                ),
                if (_canEditGradeScheme)
                  AbmIconButton(
                    icon: LucideIcons.graduationCap,
                    tooltip: 'Grade scheme · Pass $passMarkStr%',
                    onTap: _openGradeScheme,
                  ),
                AbmIconButton(
                  icon: LucideIcons.fileSpreadsheet,
                  tooltip: 'Export all (Excel)',
                  onTap: () => _exportConsolidatedExcel(),
                ),
                AbmIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh exams',
                  onTap: () {
                    ref.invalidate(examsListProvider);
                    ref.invalidate(examsPageProvider);
                  },
                ),
              ],
            ),
          ),
          const AbmHairline(),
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
                    padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 100),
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
                              color: AbmTokens.brand,
                              badge: 'Hierarchy',
                            ),
                            _ExamKpiCard(
                              title: 'Class Sections',
                              value: '${distinctClasses.length}',
                              subtext: '${filtered.length} total exam schedules',
                              icon: LucideIcons.graduationCap,
                              color: AbmTokens.success,
                              badge: 'Active Classes',
                            ),
                            _ExamKpiCard(
                              title: 'Curriculum Subjects',
                              value: '$totalSubjectsCount',
                              subtext: 'Evaluated across sections',
                              icon: LucideIcons.bookOpen,
                              color: AbmTokens.gold,
                              badge: 'Curriculum',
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

                      // Search, Header Navigation Chips & Filters
                      Container(
                        padding: const EdgeInsets.all(AbmTokens.s12),
                        decoration: BoxDecoration(
                          color: AbmTokens.canvas,
                          borderRadius: BorderRadius.circular(AbmTokens.r12),
                          border: Border.all(color: AbmTokens.hairline),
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
                                    style: AbmType.body,
                                    decoration: InputDecoration(
                                      hintText: 'Search by exam, class, subject, or assigned teacher...',
                                      hintStyle: AbmType.secondary,
                                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                                      isDense: true,
                                      filled: true,
                                      fillColor: AbmTokens.fill,
                                      border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                      enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                      focusedBorder: const OutlineInputBorder(
                                        borderRadius: AbmTokens.br8,
                                        borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                                    ),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty || _class != 'All' || _shift != 'All' || _selectedHeaderFilter != 'All') ...[
                                  const SizedBox(width: AbmTokens.s8),
                                  TextButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _searchQuery = '';
                                        _class = 'All';
                                        _shift = 'All';
                                        _selectedHeaderFilter = 'All';
                                      });
                                    },
                                    icon: const Icon(LucideIcons.rotateCcw, size: 14, color: AbmTokens.brand),
                                    label: Text('Reset', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  ),
                                ],
                              ],
                            ),

                            const SizedBox(height: AbmTokens.s12),

                            // Hierarchy Header Navigation Pills (e.g. Class Test 1, Half-Yearly, Class Test 2, Final Exams)
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  _tokenChoiceChip(
                                    label: 'All Exam Groups',
                                    selected: _selectedHeaderFilter == 'All',
                                    onTap: () => setState(() => _selectedHeaderFilter = 'All'),
                                  ),
                                  for (final h in kStandardExamHeadings) ...[
                                    const SizedBox(width: AbmTokens.s8),
                                    _tokenChoiceChip(
                                      label: h,
                                      icon: getExamGroupIcon(h),
                                      accent: getExamGroupColor(h),
                                      selected: _selectedHeaderFilter == h,
                                      onTap: () => setState(() => _selectedHeaderFilter = _selectedHeaderFilter == h ? 'All' : h),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            const SizedBox(height: AbmTokens.s12),

                            // Class and Shift filter row
                            Wrap(
                              spacing: AbmTokens.s8,
                              runSpacing: AbmTokens.s8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 170,
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _class,
                                    style: AbmType.body,
                                    decoration: _tokenDropdownDecoration('Class / Grade', LucideIcons.graduationCap),
                                    items: classroomOptions
                                        .map((c) => DropdownMenuItem(value: c, child: Text(c, style: AbmType.body)))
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
                                    style: AbmType.body,
                                    decoration: _tokenDropdownDecoration('Shift', LucideIcons.clock),
                                    items: [
                                      DropdownMenuItem(value: 'All', child: Text('All Shifts', style: AbmType.body)),
                                      DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1', style: AbmType.body)),
                                      DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2', style: AbmType.body)),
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

                      const SizedBox(height: AbmTokens.s16),

                      // Section Title & Global Expand/Collapse toolbar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              activeGroups.isEmpty
                                  ? 'No exam groups'
                                  : 'Exam Hierarchy (${activeGroups.length} Categories)',
                              style: AbmType.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (activeGroups.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _expandAll(activeGroups.keys.toList()),
                                  icon: const Icon(LucideIcons.chevronsDown, size: 14, color: AbmTokens.brand),
                                  label: Text('Expand All', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                ),
                                TextButton.icon(
                                  onPressed: () => _collapseAll(activeGroups.keys.toList()),
                                  icon: const Icon(LucideIcons.chevronsUp, size: 14, color: AbmTokens.brand),
                                  label: Text('Collapse All', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                ),
                              ],
                            ),
                        ],
                      ),

                      const SizedBox(height: AbmTokens.s12),

                      if (activeGroups.isEmpty)
                        AbmEmpty(
                          icon: LucideIcons.award,
                          title: 'No exams scheduled',
                          message: 'Tap "New Exam" to structure exams under Class Test 1, Half-Yearly, etc.',
                          actionLabel: 'Create Exam',
                          onAction: () => _createExam(),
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
                          const SizedBox(height: AbmTokens.s16),
                        ],
                      ],
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              error: (e, _) => AbmError(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(examsListProvider),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createExam(),
        backgroundColor: AbmTokens.brand,
        foregroundColor: AbmTokens.onBrand,
        icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
        label: Text('Create exam', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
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
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
                      style: AbmType.secondary,
                    ),
                    const SizedBox(height: AbmTokens.s12),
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
                    const SizedBox(height: AbmTokens.s12),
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
                    const SizedBox(height: AbmTokens.s12),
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
            CircularProgressIndicator(color: AbmTokens.brand),
            SizedBox(width: AbmTokens.s16),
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
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Distinct Main Exam Group Header Banner
          InkWell(
            onTap: onToggleCollapse,
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(AbmTokens.r12),
              bottom: isCollapsed ? const Radius.circular(AbmTokens.r12) : Radius.zero,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
              decoration: BoxDecoration(
                color: themeColor.withValues(alpha: 0.06),
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(AbmTokens.r12),
                  bottom: isCollapsed ? const Radius.circular(AbmTokens.r12) : Radius.zero,
                ),
                border: Border(
                  bottom: isCollapsed ? BorderSide.none : const BorderSide(color: AbmTokens.hairline),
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
                      borderRadius: AbmTokens.br8,
                    ),
                    child: Icon(groupIcon, color: themeColor, size: 20),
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
                                groupName,
                                style: AbmType.section,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s8),
                            _metaTag('${exams.length} Class${exams.length == 1 ? '' : 'es'}', color: themeColor),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          exams.isEmpty
                              ? 'No classes enrolled yet'
                              : '${distinctClasses.join(', ')} · $totalSubjects Subjects Tested',
                          style: AbmType.tiny,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (onExportGroupExcel != null)
                    AbmIconButton(
                      onTap: onExportGroupExcel!,
                      icon: LucideIcons.fileSpreadsheet,
                      tooltip: 'Export All $groupName Classes (Excel)',
                      color: themeColor,
                    ),
                  AbmIconButton(
                    onTap: onAddClassToGroup,
                    icon: LucideIcons.plus,
                    tooltip: 'Add Class to $groupName',
                    color: themeColor,
                  ),
                  Icon(
                    isCollapsed ? LucideIcons.chevronDown : LucideIcons.chevronUp,
                    size: 18,
                    color: AbmTokens.muted,
                  ),
                ],
              ),
            ),
          ),

          // Sub-Items (Classes, Shifts, Subjects & Respective Assigned Teachers)
          if (!isCollapsed) ...[
            if (exams.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AbmTokens.s24),
                child: Center(
                  child: Column(
                    children: [
                      Text(
                        'No classes added under $groupName yet.',
                        style: AbmType.secondary,
                      ),
                      const SizedBox(height: AbmTokens.s8),
                      TextButton.icon(
                        onPressed: onAddClassToGroup,
                        icon: const Icon(LucideIcons.plus, size: 14, color: AbmTokens.brand),
                        label: Text('Enroll a class for $groupName', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AbmTokens.s12),
                itemCount: exams.length,
                separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s8),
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
    final (String label, Color c, IconData icon) = exam.published
        ? ('Visible', AbmTokens.success, LucideIcons.checkCircle2)
        : ('Hidden', AbmTokens.warning, LucideIcons.eyeOff);
    return AbmStatusPill(label: label, color: c, icon: icon);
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
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AbmTokens.r12),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AbmTokens.s12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Class, Shift, Assigned Teacher & Actions
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 520;
                    final actionButtons = Wrap(
                      spacing: AbmTokens.s4,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CompactActionButton(
                          label: 'Enter Marks',
                          icon: LucideIcons.pencil,
                          onTap: onOpen,
                          filled: true,
                        ),
                        if (onEdit != null)
                          _CompactActionButton(
                            label: 'Max Marks',
                            icon: LucideIcons.settings2,
                            onTap: onEdit!,
                          ),
                        AbmIconButton(
                          icon: LucideIcons.trash2,
                          tooltip: 'Delete Class Exam',
                          onTap: onDelete,
                          color: AbmTokens.danger,
                        ),
                      ],
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Class icon
                            Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                color: AbmTokens.brandSoft,
                                borderRadius: AbmTokens.br8,
                              ),
                              child: const Icon(LucideIcons.graduationCap, size: 18, color: AbmTokens.brand),
                            ),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: AbmTokens.s8,
                                    runSpacing: AbmTokens.s4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        exam.classroom.isEmpty ? 'All Classes' : exam.classroom,
                                        style: AbmType.name,
                                      ),
                                      _shiftTag(exam.shift),
                                      if (exam.term.isNotEmpty) _metaTag(exam.term),
                                      _ExamWorkflowPill(exam: exam),
                                    ],
                                  ),
                                  const SizedBox(height: AbmTokens.s4),

                                  // Respective Assigned Teacher
                                  Wrap(
                                    spacing: AbmTokens.s8,
                                    runSpacing: 2,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(LucideIcons.userCheck, size: 12, color: AbmTokens.muted),
                                          const SizedBox(width: AbmTokens.s4),
                                          Flexible(
                                            child: Text(
                                              exam.assignedTeacher.isNotEmpty
                                                  ? 'Assigned Teacher: ${exam.assignedTeacher}'
                                                  : 'Teacher: Not explicitly assigned',
                                              style: AbmType.tiny.copyWith(
                                                fontWeight: exam.assignedTeacher.isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                                                color: exam.assignedTeacher.isNotEmpty ? AbmTokens.brand : AbmTokens.muted,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (exam.date != null)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(LucideIcons.calendar, size: 12, color: AbmTokens.muted),
                                            const SizedBox(width: AbmTokens.s4),
                                            Text(
                                              DateFormat('dd MMM yyyy').format(exam.date!),
                                              style: AbmType.tiny,
                                            ),
                                          ],
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (!compact) ...[
                              const SizedBox(width: AbmTokens.s8),
                              actionButtons,
                            ],
                          ],
                        ),
                        if (compact) ...[
                          const SizedBox(height: AbmTokens.s8),
                          actionButtons,
                        ],
                      ],
                    );
                  },
                ),

                // Subjects Breakdown Sub-Items
                if (exam.subjects.isNotEmpty) ...[
                  const SizedBox(height: AbmTokens.s8),
                  const AbmHairline(),
                  const SizedBox(height: AbmTokens.s8),
                  Wrap(
                    spacing: AbmTokens.s4,
                    runSpacing: AbmTokens.s4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Subjects (${exam.subjects.length}):',
                        style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700),
                      ),
                      ...exam.subjects.map((s) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AbmTokens.fill,
                            borderRadius: AbmTokens.br8,
                            border: Border.all(color: AbmTokens.hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(s.name, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                              const SizedBox(width: AbmTokens.s4),
                              Text('(${s.maxMarks})', style: AbmType.tiny),
                              if (s.teacher.isNotEmpty) ...[
                                const SizedBox(width: AbmTokens.s4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: 1),
                                  decoration: const BoxDecoration(
                                    color: AbmTokens.brandSoft,
                                    borderRadius: AbmTokens.br8,
                                  ),
                                  child: Text(
                                    s.teacher,
                                    style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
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

// Compact inline action button (token-styled) for dense card action rows.
class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? AbmTokens.onBrand : AbmTokens.brand;
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br8,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? AbmTokens.brand : AbmTokens.canvas,
          borderRadius: AbmTokens.br8,
          border: filled ? null : Border.all(color: AbmTokens.brand.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: AbmTokens.s4),
            Text(label, style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w700)),
          ],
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
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        border: Border.all(color: AbmTokens.hairline),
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
              _metaTag(badge, color: color),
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
    final cr = _selectedClassroom;
    final curriculumSubjects = cr?.subjects ?? const <String>[];
    final teachersAsync = ref.watch(teacherListProvider(''));
    final teacherList = teachersAsync.maybeWhen(data: (t) => t, orElse: () => <TeacherModel>[]);

    return Padding(
      padding: EdgeInsets.only(
        left: AbmTokens.s16,
        right: AbmTokens.s16,
        top: AbmTokens.s16,
        bottom: MediaQuery.of(context).viewInsets.bottom + AbmTokens.s16,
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
                decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull),
              ),
            ),
            const SizedBox(height: AbmTokens.s12),
            Row(
              children: [
                const Icon(LucideIcons.award, color: AbmTokens.brand, size: 22),
                const SizedBox(width: AbmTokens.s8),
                Text(_isEditing ? 'Edit Exam' : 'Create Hierarchical Exam', style: AbmType.section),
              ],
            ),
            const SizedBox(height: AbmTokens.s16),

            // Exam Heading Preset Selector
            Text('Exam Heading / Hierarchy Level', style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700)),
            const SizedBox(height: AbmTokens.s8),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: kStandardExamHeadings.map((preset) {
                final isSelected = _name.text.trim() == preset;
                return _tokenChoiceChip(
                  label: preset,
                  selected: isSelected,
                  accent: getExamGroupColor(preset),
                  onTap: () => setState(() => _name.text = preset),
                );
              }).toList(),
            ),
            const SizedBox(height: AbmTokens.s12),

            _AbmField(
              label: 'Exam Name / Heading',
              hint: 'e.g. Class Test 1, Half-Yearly Exams, Class Test 2, Final Exams',
              controller: _name,
            ),
            const SizedBox(height: AbmTokens.s12),

            // Class and Shift Selection
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _class,
                    style: AbmType.body,
                    decoration: _tokenDropdownDecoration('Class', LucideIcons.graduationCap),
                    items: widget.classrooms.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name, style: AbmType.body))).toList(),
                    onChanged: _onClassChanged,
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: _shift,
                    style: AbmType.body,
                    decoration: _tokenDropdownDecoration('Shift', LucideIcons.clock),
                    items: [
                      DropdownMenuItem(value: 'Shift-1', child: Text('Shift-1', style: AbmType.body)),
                      DropdownMenuItem(value: 'Shift-2', child: Text('Shift-2', style: AbmType.body)),
                      DropdownMenuItem(value: 'All', child: Text('All Shifts', style: AbmType.body)),
                    ],
                    onChanged: (v) => setState(() => _shift = v ?? 'Shift-1'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AbmTokens.s12),

            // Class Teacher / Exam In-charge Selector — grants Class Teacher internal
            // mark & sign-off access for this exam's shift, without overwriting
            // per-subject teachers unless "Apply to all subjects" is tapped.
            Builder(builder: (_) {
              final teacherNames = teacherList.map((t) => t.fullName).toSet();
              final currentVal = (_assignedTeacher ?? '').isNotEmpty ? _assignedTeacher : '';
              return DropdownButtonFormField<String>(
                initialValue: currentVal,
                style: AbmType.body,
                isExpanded: true,
                decoration: _tokenDropdownDecoration('Class Teacher / In-charge (for CT internals)', LucideIcons.userCheck),
                items: [
                  DropdownMenuItem(value: '', child: Text('No class teacher assigned', style: AbmType.body)),
                  if (currentVal != null && currentVal.isNotEmpty && !teacherNames.contains(currentVal))
                    DropdownMenuItem(value: currentVal, child: Text(currentVal, style: AbmType.body)),
                  ...teacherList.map((t) => DropdownMenuItem(
                        value: t.fullName,
                        child: Text('${t.title.isNotEmpty ? '${t.title} ' : ''}${t.fullName}', style: AbmType.body),
                      )),
                ],
                onChanged: (val) => setState(() => _assignedTeacher = (val == null || val.isEmpty) ? null : val),
              );
            }),
            if ((_assignedTeacher ?? '').isNotEmpty && _subjects.length > 1) ...[
              const SizedBox(height: AbmTokens.s8),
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
                  icon: const Icon(LucideIcons.users, size: 15, color: AbmTokens.brand),
                  label: Text('Apply to all subjects', style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
              ),
            ],
            const SizedBox(height: AbmTokens.s12),

            // Curriculum subjects quick chips
            if (curriculumSubjects.isNotEmpty) ...[
              Wrap(
                spacing: AbmTokens.s8,
                runSpacing: AbmTokens.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Class subjects:', style: AbmType.secondary),
                  ...curriculumSubjects.map((s) {
                    final isIncluded = _subjects.any((sub) => sub.name.text.trim().toLowerCase() == s.toLowerCase());
                    return _tokenChoiceChip(
                      label: s,
                      selected: isIncluded,
                      icon: isIncluded ? LucideIcons.check : LucideIcons.plus,
                      onTap: () => _addSubjectIfNotExists(s),
                    );
                  }),
                  TextButton(
                    onPressed: () => setState(() => _populateSubjects(curriculumSubjects)),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8)),
                    child: Text('Add all', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s8),
            ],

            _AbmField(label: 'Term / Academic Year (optional)', hint: 'e.g. 2026', controller: _term),
            const SizedBox(height: AbmTokens.s16),

            // Subjects list
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Subjects & Respective Teachers', style: AbmType.name),
                TextButton.icon(
                  onPressed: _pulling ? null : () => _pullFromTimetable(),
                  icon: _pulling
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.brand))
                      : const Icon(LucideIcons.calendarClock, size: 16, color: AbmTokens.brand),
                  label: Text('From timetable', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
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
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 15, color: AbmTokens.brand),
                  label: Text('Set all max', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _subjects.add(_makeRow(teacher: _assignedTeacher ?? ''))),
                  icon: const Icon(LucideIcons.plus, size: 16, color: AbmTokens.brand),
                  label: Text('Add subject', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
              ],
            ),
            const SizedBox(height: AbmTokens.s4),
            Builder(builder: (_) {
              final cls = _internalEnabled ? (int.tryParse(_classIntCtrl.text.trim()) ?? 2) : 0;
              final subj = _internalEnabled ? (int.tryParse(_subjIntCtrl.text.trim()) ?? 3) : 0;
              final internalTotal = cls + subj;
              return Text(
                _internalEnabled
                    ? '“Max Mark” is the external exam max per subject; “Pass %” is optional (blank uses institute default). Uncheck “Int.” to exclude internal marks ($cls + $subj = $internalTotal).'
                    : '“Max Mark” is the full marks for each subject; “Pass %” is optional (blank uses institute default).',
                style: AbmType.tiny,
              );
            }),
            const SizedBox(height: AbmTokens.s8),
            for (var i = 0; i < _subjects.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: AbmTokens.s8),
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: AbmTokens.fill,
                  borderRadius: AbmTokens.br12,
                  border: Border.all(color: AbmTokens.hairline),
                ),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: _AbmField(
                            label: 'Subject',
                            hint: 'e.g. Quran',
                            controller: _subjects[i].name,
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          flex: 2,
                          child: _AbmField(
                            label: 'Max Mark',
                            hint: 'e.g. 25',
                            controller: _subjects[i].max,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          flex: 2,
                          child: _AbmField(
                            label: 'Pass %',
                            hint: '${(ref.watch(gradeSchemeProvider).value?.passMark ?? 40).toInt()}%',
                            controller: _subjects[i].pass,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: _AbmField(
                            label: 'Subject Teacher',
                            hint: 'e.g. Ustadh Ahmed',
                            controller: _subjects[i].teacher,
                          ),
                        ),
                        if (_internalEnabled && (cr?.internalMarksEnabled ?? true)) ...[
                          const SizedBox(width: AbmTokens.s8),
                          Tooltip(
                            message: _subjects[i].internalEnabled
                                ? 'Internal marks included (tap to exclude for this subject)'
                                : 'Internal marks excluded (external only — tap to include)',
                            child: AbmPressable(
                              borderRadius: AbmTokens.br8,
                              semanticLabel: 'Toggle internal marks',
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
                                padding: const EdgeInsets.all(AbmTokens.s8),
                                decoration: BoxDecoration(
                                  color: _subjects[i].internalEnabled ? AbmTokens.brandSoft : AbmTokens.fill,
                                  borderRadius: AbmTokens.br8,
                                  border: Border.all(
                                    color: _subjects[i].internalEnabled ? AbmTokens.brand : AbmTokens.hairline,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _subjects[i].internalEnabled ? LucideIcons.checkSquare : LucideIcons.square,
                                      size: 14,
                                      color: _subjects[i].internalEnabled ? AbmTokens.brand : AbmTokens.muted,
                                    ),
                                    Text('Int.', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_subjects.length > 1) ...[
                          const SizedBox(width: AbmTokens.s4),
                          AbmIconButton(
                            icon: LucideIcons.x,
                            tooltip: 'Remove subject',
                            color: AbmTokens.danger,
                            onTap: () => setState(() {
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

            const SizedBox(height: AbmTokens.s16),
            // Internal assessment config (per subject): Class Teacher + Subject Teacher.
            Container(
              padding: const EdgeInsets.all(AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.brandSoft,
                borderRadius: AbmTokens.br12,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Internal marks (per subject)', style: AbmType.name),
                      ),
                      // The class master switch wins: if the selected class has
                      // internals off (e.g. UKG), the toggle is forced off/disabled.
                      Switch(
                        value: _internalEnabled && (cr?.internalMarksEnabled ?? true),
                        activeThumbColor: AbmTokens.brand,
                        onChanged: (cr?.internalMarksEnabled ?? true)
                            ? (v) => setState(() => _internalEnabled = v)
                            : null,
                      ),
                    ],
                  ),
                  if (!(cr?.internalMarksEnabled ?? true)) ...[
                    const SizedBox(height: AbmTokens.s8),
                    Text(
                      'Internal marks are turned off for this class (external only). Change this in Class settings.',
                      style: AbmType.tiny,
                    ),
                  ] else if (_internalEnabled) ...[
                    const SizedBox(height: AbmTokens.s8),
                    Row(
                      children: [
                        Expanded(child: _AbmField(label: 'Class Teacher max', hint: '2', controller: _classIntCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(child: _AbmField(label: 'Subject Teacher max', hint: '3', controller: _subjIntCtrl, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    Text(
                      'Each subject carries this internal split, added to its exam mark. The class teacher enters the class portion; the subject teacher enters theirs.',
                      style: AbmType.tiny,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AbmTokens.s16),
            AbmButton(
              label: _saving ? 'Saving…' : (_isEditing ? 'Save Changes' : 'Save and Schedule Exam'),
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
    final (String label, String desc, Color accent, Color bg, IconData icon) = !_exam.published
        ? ('Hidden from students', 'Students and parents can’t see this exam right now. Tap “Show to students” to make it visible.', AbmTokens.warning, AbmTokens.warningSoft, LucideIcons.eyeOff)
        : _exam.classApproved
            ? ('Students can see these results', '${_exam.classApprovedBy.isNotEmpty ? 'Signed off by ${_exam.classApprovedBy}. ' : ''}Their report card shows the class teacher’s name.', AbmTokens.success, AbmTokens.successSoft, LucideIcons.checkCircle2)
            : ('Students can see these results', 'Visible automatically now that marks are in. “Approve & sign” adds your name to the report card (optional).', AbmTokens.success, AbmTokens.successSoft, LucideIcons.checkCircle2);
    final heldCount = results.where((r) => r.hold).length;

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(color: bg, borderRadius: AbmTokens.br12, border: Border.all(color: accent.withValues(alpha: 0.3))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 18, color: accent),
            const SizedBox(width: AbmTokens.s8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Result status: $label', style: AbmType.name.copyWith(color: accent)),
                Text(desc, style: AbmType.secondary),
                if (heldCount > 0)
                  Text('$heldCount student${heldCount == 1 ? '' : 's'} on hold.', style: AbmType.secondary.copyWith(color: AbmTokens.danger, fontWeight: FontWeight.w600)),
              ]),
            ),
            TextButton.icon(
              onPressed: _showPublishHelp,
              icon: const Icon(LucideIcons.helpCircle, size: 15),
              label: const Text('How does this work?'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: accent, textStyle: AbmType.tiny.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: AbmTokens.s8),
          Wrap(spacing: AbmTokens.s8, runSpacing: AbmTokens.s8, children: [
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
                style: FilledButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
              ),
            if (access.canApprove && _exam.classApproved)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _runWorkflow((r) => r.unapproveExam(_exam.id), 'Sign-off withdrawn.'),
                icon: const Icon(LucideIcons.undo2, size: 15),
                label: const Text('Undo sign-off'),
                style: OutlinedButton.styleFrom(foregroundColor: AbmTokens.ink, side: const BorderSide(color: AbmTokens.hairline)),
              ),
            if (access.canPublish && !_exam.published)
              FilledButton.icon(
                onPressed: _workflowBusy ? null : () => _confirmThen('Show to students?', 'Students and parents will be able to see and download this exam’s results again.', () => _runWorkflow((r) => r.publishExam(_exam.id), 'Results now visible to students.')),
                icon: const Icon(LucideIcons.eye, size: 15),
                label: const Text('Show to students'),
                style: FilledButton.styleFrom(backgroundColor: AbmTokens.success, foregroundColor: AbmTokens.onBrand),
              ),
            if (access.canPublish && _exam.published)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _confirmThen('Hide from students?', 'This temporarily removes the WHOLE exam from every student and parent. To keep just one student back, use Hold on that student instead.', () => _runWorkflow((r) => r.unpublishExam(_exam.id), 'Results hidden from students.')),
                icon: const Icon(LucideIcons.eyeOff, size: 15),
                label: const Text('Hide from students'),
                style: OutlinedButton.styleFrom(foregroundColor: AbmTokens.ink, side: const BorderSide(color: AbmTokens.hairline)),
              ),
            if (access.canEditAll)
              OutlinedButton.icon(
                onPressed: _workflowBusy ? null : () => _openHoldDialog(students, results),
                icon: const Icon(LucideIcons.pauseCircle, size: 15),
                label: Text(heldCount > 0 ? 'Hold / release students' : 'Hold a student'),
                style: OutlinedButton.styleFrom(foregroundColor: AbmTokens.danger, side: BorderSide(color: AbmTokens.danger.withValues(alpha: 0.35))),
              ),
          ]),
        ],
      ),
    );
  }

  // Plain-language explainer the client can open from the workflow bar.
  Future<void> _showPublishHelp() async {
    Widget step(String n, String title, String body, Color color) => Padding(
          padding: const EdgeInsets.only(bottom: AbmTokens.s12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 12, backgroundColor: color, child: Text(n, style: AbmType.tiny.copyWith(color: AbmTokens.onBrand, fontWeight: FontWeight.bold))),
            const SizedBox(width: AbmTokens.s8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AbmType.name),
                const SizedBox(height: 2),
                Text(body, style: AbmType.secondary),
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
              step('1', 'Enter marks → already visible', 'The moment marks are saved, students and parents can see this exam in their portal. There is no separate “publish” step to make results appear.', AbmTokens.success),
              step('2', 'Approve & sign (optional)', 'The class teacher can sign off the class. This only adds their name to the report card — it does not change who can see the results. Undo anytime.', AbmTokens.brand),
              step('3', 'Hold one student (optional)', 'To keep a single student’s result back — e.g. pending fees — open that student and tap Hold, then type a reason. The rest of the class is unaffected. Release when ready.', AbmTokens.danger),
              step('4', 'Hide everyone (rare)', 'To temporarily remove the whole exam from students, tap “Hide from students”. “Show to students” brings it back.', AbmTokens.warning),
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
                  const SizedBox(height: AbmTokens.s8),
                  Text('Select students (${selected.length} selected)', style: AbmType.secondary),
                  const SizedBox(height: AbmTokens.s8),
                  Flexible(
                    child: withResult.isEmpty
                        ? const Padding(padding: EdgeInsets.all(AbmTokens.s8), child: Text('No saved results to hold yet.'))
                        : ListView(
                            shrinkWrap: true,
                            children: withResult.map((s) {
                              final held = resultByStudent[s.id]?.hold == true;
                              return CheckboxListTile(
                                dense: true,
                                activeColor: AbmTokens.brand,
                                value: selected.contains(s.id),
                                onChanged: (v) => setLocal(() => v == true ? selected.add(s.id) : selected.remove(s.id)),
                                title: Text(s.fullName, style: AbmType.body),
                                subtitle: held ? Text('On hold: ${resultByStudent[s.id]?.holdReason ?? ''}', style: AbmType.tiny.copyWith(color: AbmTokens.danger)) : null,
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
                style: FilledButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: AbmTokens.onBrand),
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
              const SizedBox(height: AbmTokens.s12),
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
              style: FilledButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: AbmTokens.onBrand),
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
    final subjectPassCount = _exam.subjects.where((s) => s.passMark != null).length;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          // Advanced Page Header with Quick Export Actions
          SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: _exam.name,
              subtitle: '${_exam.classroom} · ${_exam.shift.isEmpty ? 'Shift-1' : _exam.shift}${_exam.assignedTeacher.isNotEmpty ? ' · Class Teacher: ${_exam.assignedTeacher}' : ''}',
              showBack: true,
              actions: [
                if (access.canEditAll || access.isClassTeacher) ...[
                  AbmIconButton(
                    icon: LucideIcons.settings2,
                    tooltip: 'Edit Max Marks',
                    onTap: () async {
                      final classrooms = ref.read(classroomControllerProvider).maybeWhen(data: (c) => c, orElse: () => <ClassroomModel>[]);
                      final res = await showModalBottomSheet<Object?>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: AbmTokens.canvas,
                        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
                  ),
                  AbmIconButton(
                    icon: LucideIcons.sliders,
                    tooltip: subjectPassCount > 0 ? 'Subject Pass marks ($subjectPassCount set)' : 'Subject Pass marks',
                    badge: subjectPassCount > 0,
                    onTap: () async {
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
                  ),
                ],
                if (access.canEditAll)
                  AbmIconButton(
                    icon: LucideIcons.graduationCap,
                    tooltip: 'Grade scheme · Pass: $passMarkStr%',
                    onTap: () async {
                      final saved = await showDialog<bool>(context: context, builder: (_) => const _GradeSchemeDialog());
                      if (saved == true && mounted) {
                        ref.invalidate(gradeSchemeProvider);
                        ref.invalidate(examResultsProvider(_exam.id));
                      }
                    },
                  ),
                AbmIconButton(
                  icon: LucideIcons.fileText,
                  tooltip: 'Gazette PDF',
                  onTap: () => _exportGazette(asExcel: false, gradeScheme: gradeScheme),
                ),
                AbmIconButton(
                  icon: LucideIcons.fileSpreadsheet,
                  tooltip: 'Export Excel',
                  color: AbmTokens.success,
                  onTap: () => _exportGazette(asExcel: true, gradeScheme: gradeScheme),
                ),
                AbmIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh Results',
                  onTap: () {
                    ref.invalidate(_examRosterProvider(rosterQuery));
                    ref.invalidate(examResultsProvider(widget.exam.id));
                  },
                ),
              ],
            ),
          ),
          const AbmHairline(),

          Expanded(
            child: rosterAsync.when(
              data: (allStudents) {
                if (allStudents.isEmpty) {
                  return AbmEmpty(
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
                  padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 40),
                  children: [
                    _buildWorkflowBar(context, access, allStudents, results),
                    const SizedBox(height: AbmTokens.s12),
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
                            color: AbmTokens.brand,
                          ),
                          _MetricStatCard(
                            label: 'Class Topper',
                            value: topperResult != null ? '${topperResult.percentage}%' : 'N/A',
                            subtext: topperStudent != null ? topperStudent.fullName : 'No records yet',
                            icon: LucideIcons.crown,
                            color: AbmTokens.gold,
                          ),
                          _MetricStatCard(
                            label: 'Pass Rate ($passMarkStr%+)',
                            value: '${passRate.toStringAsFixed(1)}%',
                            subtext: '$passedCount passed evaluation',
                            icon: LucideIcons.checkCircle2,
                            color: AbmTokens.success,
                          ),
                          _MetricStatCard(
                            label: 'Evaluation Progress',
                            value: '${evaluationPct.toStringAsFixed(0)}%',
                            subtext: '$gradedCount / $totalStudents students evaluated',
                            icon: LucideIcons.pieChart,
                            color: AbmTokens.brand,
                          ),
                        ];

                        if (isWide) {
                          return Row(
                            children: [
                              for (int i = 0; i < kpis.length; i++) ...[
                                if (i > 0) const SizedBox(width: AbmTokens.s8),
                                Expanded(child: kpis[i]),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Row(children: [Expanded(child: kpis[0]), const SizedBox(width: AbmTokens.s8), Expanded(child: kpis[1])]),
                            const SizedBox(height: AbmTokens.s8),
                            Row(children: [Expanded(child: kpis[2]), const SizedBox(width: AbmTokens.s8), Expanded(child: kpis[3])]),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: AbmTokens.s12),

                    // Interactive Grade Distribution Filter Bar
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
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Grade Breakdown & Filter',
                                style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700),
                              ),
                              if (_gradeFilter != 'All')
                                TextButton(
                                  onPressed: () => setState(() => _gradeFilter = 'All'),
                                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                                  child: Text('Clear grade filter', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                                ),
                            ],
                          ),
                          const SizedBox(height: AbmTokens.s8),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _tokenChoiceChip(
                                  label: 'All (${gradedResults.length})',
                                  selected: _gradeFilter == 'All',
                                  onTap: () => setState(() => _gradeFilter = 'All'),
                                ),
                                for (final entry in gradeCounts.entries) ...[
                                  const SizedBox(width: AbmTokens.s8),
                                  _tokenChoiceChip(
                                    label: '${entry.key}: ${entry.value}',
                                    selected: _gradeFilter == entry.key,
                                    accent: gradeColor(context, entry.key),
                                    onTap: () => setState(() => _gradeFilter = _gradeFilter == entry.key ? 'All' : entry.key),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s12),

                    // Search, Shift, Status & View Mode Controls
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
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onChanged: (val) => setState(() => _search = val.trim()),
                                  style: AbmType.body,
                                  decoration: InputDecoration(
                                    hintText: 'Search student by name or roll number...',
                                    hintStyle: AbmType.secondary,
                                    prefixIcon: const Icon(LucideIcons.search, size: 16, color: AbmTokens.muted),
                                    isDense: true,
                                    filled: true,
                                    fillColor: AbmTokens.fill,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                                    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                    focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 1.5)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AbmTokens.s8),
                              // View mode toggle
                              Container(
                                decoration: BoxDecoration(
                                  color: AbmTokens.fill,
                                  borderRadius: AbmTokens.br8,
                                  border: Border.all(color: AbmTokens.hairline),
                                ),
                                child: Row(
                                  children: [
                                    AbmIconButton(
                                      icon: LucideIcons.layoutList,
                                      tooltip: 'Student Cards',
                                      color: _viewMode == _ResultViewMode.cards ? AbmTokens.brand : AbmTokens.muted,
                                      onTap: () => setState(() => _viewMode = _ResultViewMode.cards),
                                    ),
                                    AbmIconButton(
                                      icon: LucideIcons.table,
                                      tooltip: 'Marks Matrix Table',
                                      color: _viewMode == _ResultViewMode.matrix ? AbmTokens.brand : AbmTokens.muted,
                                      onTap: () => setState(() => _viewMode = _ResultViewMode.matrix),
                                    ),
                                    AbmIconButton(
                                      icon: LucideIcons.barChart2,
                                      tooltip: 'Subject Analytics',
                                      color: _viewMode == _ResultViewMode.analytics ? AbmTokens.brand : AbmTokens.muted,
                                      onTap: () => setState(() => _viewMode = _ResultViewMode.analytics),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AbmTokens.s8),
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // Shift Chip — shift-specific exams stay locked to their own shift so
                              // teachers never view or save Shift-1 students into a Shift-2 exam.
                              if (_exam.shift == 'Shift-1' || _exam.shift == 'Shift-2')
                                _metaTag('${_exam.shift} Only', color: AbmTokens.brand)
                              else
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: ['All', 'Shift-1', 'Shift-2'].map((s) {
                                    final isSel = _selectedShift == s;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: AbmTokens.s8),
                                      child: _tokenChoiceChip(
                                        label: s == 'All' ? 'All Shifts' : s,
                                        selected: isSel,
                                        onTap: () => setState(() => _selectedShift = s),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              const SizedBox(width: AbmTokens.s4),
                              // Status Chip
                              DropdownButton<String>(
                                value: _statusFilter,
                                underline: const SizedBox.shrink(),
                                borderRadius: AbmTokens.br8,
                                style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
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
                              const SizedBox(width: AbmTokens.s4),
                              // Sort by
                              DropdownButton<String>(
                                value: _sortBy,
                                underline: const SizedBox.shrink(),
                                borderRadius: AbmTokens.br8,
                                style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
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

                    const SizedBox(height: AbmTokens.s12),

                    // Results content depending on View Mode
                    if (displayStudents.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AbmTokens.s32),
                        child: Center(
                          child: Text('No students match the selected filters.', style: AbmType.name),
                        ),
                      )
                    else if (_viewMode == _ResultViewMode.cards)
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayStudents.length,
                        separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s8),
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
                                backgroundColor: AbmTokens.canvas,
                                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
                            backgroundColor: AbmTokens.canvas,
                            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
              loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              error: (e, _) => AbmError(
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
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(label, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: AbmTokens.s4),
              Container(
                padding: const EdgeInsets.all(AbmTokens.s4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(icon, size: 14, color: color),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s4),
          Text(value, style: AbmType.stat),
          Text(subtext, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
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
    Color rankBadgeColor = AbmTokens.brand;
    if (rank == 1) rankBadgeColor = AbmTokens.gold; // Gold
    if (rank == 2) rankBadgeColor = AbmTokens.muted; // Silver
    if (rank == 3) rankBadgeColor = AbmTokens.warning; // Bronze

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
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
                    style: AbmType.tiny.copyWith(fontWeight: FontWeight.bold, color: rankBadgeColor),
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
              ] else ...[
                AbmAvatar(name: student.fullName),
                const SizedBox(width: AbmTokens.s8),
              ],

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.fullName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AbmTokens.s4,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (student.admissionNumber.isNotEmpty)
                          Text('ID: ${student.admissionNumber}', style: AbmType.tiny),
                        if (student.shift != null && student.shift!.isNotEmpty)
                          _metaTag(student.shift!),
                        if (result?.hold == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AbmTokens.dangerSoft,
                              borderRadius: AbmTokens.br8,
                              border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.3)),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(LucideIcons.pauseCircle, size: 10, color: AbmTokens.danger),
                              const SizedBox(width: AbmTokens.s4),
                              Text(
                                result!.holdReason.isNotEmpty ? 'On hold · ${result!.holdReason}' : 'On hold',
                                style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.danger),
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
                        color: GradeScheme.resultPassed(exam, result, passMark) ? AbmTokens.success : AbmTokens.danger,
                      ),
                      const SizedBox(width: AbmTokens.s4),
                    ],
                    AbmStatusPill(label: result!.grade, color: gradeColor(context, result!.grade)),
                  ],
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                  decoration: BoxDecoration(
                    color: AbmTokens.warningSoft,
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
                  ),
                  child: Text('Pending Marks', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.warning)),
                ),
            ],
          ),

          const SizedBox(height: AbmTokens.s12),

          // Total and Percentage
          if (result != null) ...[
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: AbmTokens.br8,
                    child: LinearProgressIndicator(
                      value: result!.percentage / 100,
                      backgroundColor: AbmTokens.fill,
                      valueColor: AlwaysStoppedAnimation<Color>(gradeColor(context, result!.grade)),
                      minHeight: 6,
                    ),
                  ),
                ),
                const SizedBox(width: AbmTokens.s12),
                Text(
                  '${result!.total} / ${result!.maxTotal} (${result!.percentage}%)',
                  style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: AbmTokens.s8),

            // Subject marks chips
            Wrap(
              spacing: AbmTokens.s4,
              runSpacing: AbmTokens.s4,
              children: result!.marks.map((m) {
                final subj = exam.subjects.where((s) => s.name == m.subject).firstOrNull;
                final max = subj != null ? exam.subjectMaxTotal(subj) : 100;
                final earned = (subj != null && exam.hasInternalFor(subj)) ? m.combined : m.score;
                final pct = max > 0 ? (earned / max) * 100 : 0;
                final subjPass = subj?.effectivePassMark(passMark) ?? passMark;
                final isPassing = pct >= subjPass;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPassing ? AbmTokens.fill : AbmTokens.dangerSoft,
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: isPassing ? AbmTokens.hairline : AbmTokens.danger.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(m.subject, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                      const SizedBox(width: AbmTokens.s4),
                      Text(
                        '$earned/$max (${pct.toStringAsFixed(0)}%)',
                        style: AbmType.tiny.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isPassing ? AbmTokens.brand : AbmTokens.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),

            if (result!.remarks.isNotEmpty) ...[
              const SizedBox(height: AbmTokens.s8),
              Text(
                'Remark: ${result!.remarks}',
                style: AbmType.tiny.copyWith(fontStyle: FontStyle.italic),
              ),
            ],
          ],

          const SizedBox(height: AbmTokens.s12),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: _CompactActionButton(
                  label: result == null ? 'Enter Marks' : 'Edit Marks',
                  icon: LucideIcons.pencil,
                  onTap: onEditMarks,
                  filled: true,
                ),
              ),
              if (onToggleHold != null) ...[
                const SizedBox(width: AbmTokens.s8),
                AbmIconButton(
                  onTap: onToggleHold!,
                  icon: result?.hold == true ? LucideIcons.playCircle : LucideIcons.pauseCircle,
                  color: result?.hold == true ? AbmTokens.success : AbmTokens.danger,
                  tooltip: result?.hold == true ? 'Release result' : 'Hold result (with reason)',
                ),
              ],
              if (onDownloadReport != null) ...[
                const SizedBox(width: AbmTokens.s8),
                AbmIconButton(
                  onTap: onDownloadReport!,
                  icon: LucideIcons.printer,
                  tooltip: 'Print Report Card',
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
    final headStyle = AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(AbmTokens.fill),
          dividerThickness: 1,
          columnSpacing: AbmTokens.s16,
          columns: [
            DataColumn(label: Text('#', style: headStyle)),
            DataColumn(label: Text('Student Name', style: headStyle)),
            DataColumn(label: Text('Shift', style: headStyle)),
            ...exam.subjects.map(
              (s) {
                final pmTxt = s.passMark != null
                    ? ' · ≥${s.passMark! % 1 == 0 ? s.passMark!.toInt() : s.passMark}%'
                    : '';
                return DataColumn(
                  label: Text('${s.name}\n(${exam.subjectMaxTotal(s)}$pmTxt)', textAlign: TextAlign.center, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700)),
                );
              },
            ),
            DataColumn(label: Text('Total', style: headStyle)),
            DataColumn(label: Text('%', style: headStyle)),
            DataColumn(label: Text('Grade', style: headStyle)),
            DataColumn(label: Text('Action', style: headStyle)),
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
    final marksMap = {for (final m in (result?.marks ?? const <ExamMark>[])) m.subject: m};
    final boldBody = AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700);

    return DataRow(
      cells: [
        DataCell(Text('$index', style: boldBody)),
        DataCell(
          Text(student.fullName, style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
        ),
        DataCell(Text(student.shift ?? exam.shift, style: AbmType.tiny)),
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
                style: AbmType.secondary.copyWith(
                  fontWeight: FontWeight.w700,
                  color: failed ? AbmTokens.danger : AbmTokens.ink,
                ),
              ),
            ),
          );
        }),
        DataCell(Text(result != null ? '${result.total}/${result.maxTotal}' : '-', style: boldBody)),
        DataCell(Text(result != null ? '${result.percentage}%' : '-', style: boldBody)),
        DataCell(
          result != null
              ? () {
                  final passed = GradeScheme.resultPassed(exam, result, passMark);
                  final label = result.maxTotal > 0 ? (passed ? result.grade : 'F') : result.grade;
                  final col = (result.maxTotal > 0 && !passed) ? AbmTokens.danger : gradeColor(context, label);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                    decoration: BoxDecoration(
                      color: col.withValues(alpha: 0.15),
                      borderRadius: AbmTokens.br8,
                    ),
                    child: Text(label, style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: col)),
                  );
                }()
              : const Text('-'),
        ),
        DataCell(
          AbmIconButton(
            icon: LucideIcons.pencil,
            tooltip: 'Enter Marks',
            onTap: () => onEditMarks(student, result),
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
    final studentIds = {for (final s in students) s.id};
    final scopedResults = results.where((r) => studentIds.contains(r.studentId)).toList();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: exam.subjects.length,
      separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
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
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AbmTokens.s8),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brandSoft,
                            borderRadius: AbmTokens.br8,
                          ),
                          child: const Icon(LucideIcons.bookOpen, size: 18, color: AbmTokens.brand),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(subj.name, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(
                                subj.teacher.isNotEmpty ? 'Teacher: ${subj.teacher}' : 'Max Marks: ${subj.maxMarks}',
                                style: AbmType.secondary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AbmTokens.s8),
                  _metaTag('Max: ${subj.maxMarks}', color: AbmTokens.brand),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 500) {
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: _analyticBox(context, 'Average', '${avg.toStringAsFixed(1)} / ${subj.maxMarks}', AbmTokens.brand)),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(child: _analyticBox(context, 'Highest', '$highest / ${subj.maxMarks}', AbmTokens.success)),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Row(
                          children: [
                            Expanded(child: _analyticBox(context, 'Lowest', '$lowest / ${subj.maxMarks}', AbmTokens.danger)),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(child: _analyticBox(context, 'Pass Rate', '${passPct.toStringAsFixed(0)}%', AbmTokens.warning)),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: _analyticBox(context, 'Average', '${avg.toStringAsFixed(1)} / ${subj.maxMarks}', AbmTokens.brand),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: _analyticBox(context, 'Highest', '$highest / ${subj.maxMarks}', AbmTokens.success),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: _analyticBox(context, 'Lowest', '$lowest / ${subj.maxMarks}', AbmTokens.danger),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: _analyticBox(context, 'Pass Rate', '${passPct.toStringAsFixed(0)}%', AbmTokens.warning),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _analyticBox(BuildContext context, String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: AbmTokens.br8,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(val, style: AbmType.secondary.copyWith(fontWeight: FontWeight.w700, color: color)),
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
    return SizedBox(
      width: 100,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AbmType.tiny),
          const SizedBox(height: 2),
          TextField(
            controller: c,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
            textAlign: TextAlign.center,
            style: AbmType.body,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s12),
              border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
              enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
              focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 1.5)),
              suffixText: '/$max',
              suffixStyle: AbmType.tiny,
              filled: true,
              fillColor: enabled ? AbmTokens.fill : AbmTokens.hairline.withValues(alpha: 0.3),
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
    navState.pop(saved);
    if (!proceedNext || widget.studentsList == null || widget.currentIndex == null) return;
    final nextIdx = widget.currentIndex! + 1;
    if (nextIdx >= widget.studentsList!.length || !navState.mounted) return;
    final nextStudent = widget.studentsList![nextIdx];
    final nextExisting = results.where((r) => r.studentId == nextStudent.id).firstOrNull;
    showModalBottomSheet<bool>(
      context: navState.context,
      isScrollControlled: true,
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20))),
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
    final examShift = _exam.shift.isNotEmpty ? _exam.shift : '';
    final studentShift = widget.student.shift ?? '';
    final shiftTag = (examShift == 'Shift-1' || examShift == 'Shift-2')
        ? examShift
        : (studentShift.isNotEmpty ? studentShift : examShift);

    return Padding(
      padding: EdgeInsets.only(
        left: AbmTokens.s16,
        right: AbmTokens.s16,
        top: AbmTokens.s16,
        bottom: MediaQuery.of(context).viewInsets.bottom + AbmTokens.s16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 40, height: 4, decoration: const BoxDecoration(color: AbmTokens.hairline, borderRadius: AbmTokens.brFull))),
            const SizedBox(height: AbmTokens.s12),

            // Header with Student Name & Live Grade Preview
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.student.fullName, style: AbmType.section),
                      Text(
                        '${widget.exam.name} · ${widget.exam.classroom}${shiftTag.isNotEmpty ? ' · $shiftTag' : ''}',
                        style: AbmType.secondary,
                      ),
                      if (studentShift.isNotEmpty &&
                          (examShift == 'Shift-1' || examShift == 'Shift-2') &&
                          studentShift != examShift)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Warning: Student is enrolled in $studentShift, exam is $examShift.',
                            style: AbmType.tiny.copyWith(color: AbmTokens.danger, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
                  decoration: BoxDecoration(
                    color: gradeColor(context, _computedGrade).withValues(alpha: 0.15),
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: gradeColor(context, _computedGrade).withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _computedGrade,
                        style: AbmType.name.copyWith(color: gradeColor(context, _computedGrade)),
                      ),
                      Text(
                        '$_computedPercentage%',
                        style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, color: gradeColor(context, _computedGrade)),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: AbmTokens.s12),

            // Real-Time Calculation Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
              decoration: BoxDecoration(
                color: AbmTokens.fill,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Calculated Total:', style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600)),
                  Text(
                    '$_computedTotal / $_computedMaxTotal',
                    style: AbmType.name.copyWith(color: AbmTokens.brand),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AbmTokens.s16),

            // When this class has internal marks turned off (the class master
            // switch, e.g. UKG), no per-exam toggle can bring them back — point the
            // admin to Class settings instead of showing an Enable button that
            // wouldn't take effect.
            if (_access.canEditAll && !_exam.classInternalEnabled) ...[
              Container(
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: BoxDecoration(
                  color: AbmTokens.fill,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.hairline),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.lock, size: 18, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Internal marks are off for this class',
                              style: AbmType.name),
                          const SizedBox(height: 1),
                          Text('This class is external-only (e.g. UKG). Turn internal marks on in Class settings to record them.',
                              style: AbmType.tiny),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AbmTokens.s12),
            ]
            // Else — the class allows internals but this exam predates the feature
            // or was turned off: an admin/head can switch it on right here so the
            // Class (CT) and Subject (ST) fields appear for every student.
            else if (!_exam.internalEnabled && _access.canEditAll) ...[
              Container(
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: BoxDecoration(
                  color: AbmTokens.warningSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.sparkles, size: 18, color: AbmTokens.warning),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Internal marks are off for this exam',
                              style: AbmType.name.copyWith(color: AbmTokens.warning)),
                          const SizedBox(height: 1),
                          Text('Turn on to record Class Teacher (2) + Subject Teacher (3) marks per subject.',
                              style: AbmType.tiny.copyWith(color: AbmTokens.warning)),
                        ],
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    FilledButton(
                      onPressed: _enablingInternals ? null : _enableInternals,
                      style: FilledButton.styleFrom(
                        backgroundColor: AbmTokens.warning,
                        foregroundColor: AbmTokens.onBrand,
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                      ),
                      child: _enablingInternals
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.onBrand))
                          : const Text('Enable'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AbmTokens.s12),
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
                final c = blocked ? AbmTokens.danger : AbmTokens.brand;
                return Container(
                  margin: const EdgeInsets.only(bottom: AbmTokens.s12),
                  padding: const EdgeInsets.all(AbmTokens.s8),
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.08),
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: c.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(blocked ? LucideIcons.lock : LucideIcons.info, size: 16, color: c),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(child: Text(msg, style: AbmType.tiny.copyWith(color: c))),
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
                margin: const EdgeInsets.only(bottom: AbmTokens.s12),
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.sparkles, size: 15, color: AbmTokens.brand),
                        const SizedBox(width: AbmTokens.s4),
                        Expanded(
                          child: Text(
                            'Class Teacher Internal (CT) — Apply to all subjects',
                            style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.brand),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 115,
                          child: TextField(
                            controller: _commonCtCtrl,
                            onChanged: _applyCommonCt,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                            style: AbmType.body,
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: AbmTokens.fill,
                              labelText: 'CT / ${_exam.classInternalMax}',
                              labelStyle: AbmType.secondary,
                              contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s8),
                              border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                              enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                              focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 1.5)),
                            ),
                          ),
                        ),
                        if (_exam.classInternalMax <= 5)
                          for (int v = 0; v <= _exam.classInternalMax; v++)
                            _tokenChoiceChip(
                              label: '$v',
                              selected: false,
                              onTap: () => _applyCommonCt('$v'),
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
                  margin: const EdgeInsets.only(bottom: AbmTokens.s8),
                  padding: const EdgeInsets.all(AbmTokens.s8),
                  decoration: BoxDecoration(
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(s.name, style: AbmType.name)),
                          if (_exam.internalEnabled && !s.internalEnabled)
                            _metaTag('External only'),
                          if (hasTyped) ...[
                            const SizedBox(width: AbmTokens.s4),
                            Text(
                              '${subjTotal % 1 == 0 ? subjTotal.toInt() : subjTotal}/$subjMax (${subjPct.toStringAsFixed(0)}%)',
                              style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.brand),
                            ),
                          ],
                        ],
                      ),
                      if (s.teacher.isNotEmpty)
                        Text('Teacher: ${s.teacher}', style: AbmType.tiny),
                      const SizedBox(height: AbmTokens.s8),
                      Wrap(
                        spacing: AbmTokens.s8,
                        runSpacing: AbmTokens.s8,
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

            const SizedBox(height: AbmTokens.s4),
            if (_access.canEditClassInternal)
              _AbmField(label: 'Teacher Remarks (optional)', hint: 'Any behavioral or performance note...', controller: _remarks, maxLines: 2),

            const SizedBox(height: AbmTokens.s16),

            Row(
              children: [
                Expanded(
                  child: AbmButton(
                    label: _saving ? 'Saving…' : 'Save Marks',
                    expand: true,
                    onPressed: _saving ? null : () => _save(proceedNext: false),
                  ),
                ),
                if (widget.studentsList != null && widget.currentIndex != null && widget.currentIndex! + 1 < widget.studentsList!.length) ...[
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    child: AbmButton(
                      label: 'Save & Next',
                      kind: AbmButtonKind.secondary,
                      icon: LucideIcons.arrowRight,
                      expand: true,
                      onPressed: _saving ? null : () => _save(proceedNext: true),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AbmTokens.s8),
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
    return AlertDialog(
      title: const Text('Grade scheme'),
      content: SizedBox(
        width: context.isMobile ? double.maxFinite : 460,
        child: _loading
            ? const Padding(padding: EdgeInsets.all(AbmTokens.s24), child: Center(child: CircularProgressIndicator(color: AbmTokens.brand)))
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    'Used across all exams in this institute for Pass/Fail status and report-card grades. Tip: align your lowest passing grade\'s "From %" with the Pass mark (%).',
                    style: AbmType.secondary,
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  Row(children: [
                    Expanded(child: Text('Pass mark (%)', style: AbmType.secondary.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600))),
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _passCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: AbmType.body,
                        decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                      ),
                    ),
                  ]),
                  const SizedBox(height: AbmTokens.s16),
                  Row(children: [
                    Expanded(flex: 3, child: Text('Grade', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600))),
                    Expanded(flex: 2, child: Text('From %', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600))),
                    const SizedBox(width: 40),
                  ]),
                  const SizedBox(height: AbmTokens.s8),
                  for (int i = 0; i < _rows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AbmTokens.s8),
                      child: Row(children: [
                        Expanded(flex: 3, child: TextField(controller: _rows[i].$1, style: AbmType.body, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: 'A+'))),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(flex: 2, child: TextField(controller: _rows[i].$2, keyboardType: TextInputType.number, style: AbmType.body, decoration: const InputDecoration(isDense: true, border: OutlineInputBorder(), hintText: '90'))),
                        AbmIconButton(onTap: () => _removeRow(i), icon: LucideIcons.trash2, tooltip: 'Remove grade', color: AbmTokens.danger),
                      ]),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _addRow,
                      icon: const Icon(LucideIcons.plus, size: 16, color: AbmTokens.brand),
                      label: Text('Add grade', style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || _loading ? null : _save,
          style: FilledButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
          child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.onBrand)) : const Text('Save'),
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
    final def = widget.defaultPassMark;
    final defStr = def % 1 == 0 ? '${def.toInt()}' : '$def';

    return AlertDialog(
      title: const Row(
        children: [
          Icon(LucideIcons.sliders, size: 18),
          SizedBox(width: AbmTokens.s8),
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
                style: AbmType.secondary,
              ),
              const SizedBox(height: AbmTokens.s8),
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
                  icon: const Icon(LucideIcons.rotateCcw, size: 14, color: AbmTokens.brand),
                  label: Text('Reset All to $defStr%', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: AbmTokens.s4),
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
                      margin: const EdgeInsets.only(bottom: AbmTokens.s8),
                      padding: const EdgeInsets.all(AbmTokens.s8),
                      decoration: BoxDecoration(
                        color: isCustom ? AbmTokens.warningSoft : AbmTokens.fill,
                        borderRadius: AbmTokens.br8,
                        border: Border.all(
                          color: isCustom ? AbmTokens.warning.withValues(alpha: 0.3) : AbmTokens.hairline,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name, style: AbmType.name),
                                const SizedBox(height: 2),
                                Text(
                                  'Max: $max  ·  Min to pass: $minStr ($effPass%)${isCustom ? ' · Custom' : ' · Default'}',
                                  style: AbmType.tiny.copyWith(
                                    color: isCustom ? AbmTokens.warning : AbmTokens.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AbmTokens.s8),
                          SizedBox(
                            width: 82,
                            child: TextField(
                              controller: ctrl,
                              enabled: !_saving,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                              textAlign: TextAlign.center,
                              onChanged: (_) => setState(() {}),
                              style: AbmType.body,
                              decoration: const InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: AbmTokens.fill,
                                border: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                enabledBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 1.5)),
                                suffixText: '%',
                              ),
                            ),
                          ),
                          AbmIconButton(
                            onTap: (!_saving && isCustom)
                                ? () => setState(() => ctrl.clear())
                                : () {},
                            icon: LucideIcons.rotateCcw,
                            tooltip: 'Reset to default ($defStr%)',
                            color: (!_saving && isCustom) ? AbmTokens.muted : AbmTokens.hairline,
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
          style: FilledButton.styleFrom(backgroundColor: AbmTokens.brand, foregroundColor: AbmTokens.onBrand),
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.onBrand))
              : const Text('Save'),
        ),
      ],
    );
  }
}
