import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/settings/presentation/evaluation_terms_screen.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

class ProgressReportUploadScreen extends ConsumerStatefulWidget {
  const ProgressReportUploadScreen({super.key, this.existingReport});

  final Map<String, dynamic>? existingReport;

  @override
  ConsumerState<ProgressReportUploadScreen> createState() => _ProgressReportUploadScreenState();
}

class _ProgressReportUploadScreenState extends ConsumerState<ProgressReportUploadScreen> {
  final _formKey = GlobalKey<FormState>();
  List<StudentModel> _allStudents = [];
  StudentModel? _selectedStudent;
  String? _selectedClass;
  String _selectedShift = 'All'; // 'All', 'Shift-1', 'Shift-2'
  bool _isLoadingStudents = false;

  // Evaluation term
  String _selectedTerm = kDefaultEvaluationTerms.first;
  List<String> _terms = List<String>.from(kDefaultEvaluationTerms);

  String _normalizeTerm(String raw) {
    if (_terms.contains(raw)) return raw;
    String? mapped;
    switch (raw.trim().toLowerCase()) {
      case 'term 1':
      case 'term-1':
        mapped = 'Term-1';
        break;
      case 'term 2':
      case 'term-2':
        mapped = 'Term-2';
        break;
      case 'exam 1':
      case 'exam-1':
        mapped = 'Exam-1';
        break;
      case 'exam 2':
      case 'exam-2':
        mapped = 'Exam-2';
        break;
      case 'final term':
      case 'final':
        mapped = 'Term-2';
        break;
    }
    if (mapped != null && _terms.contains(mapped)) return mapped;
    return _terms.isNotEmpty ? _terms.first : raw;
  }

  late List<Map<String, dynamic>> _subjectScores;
  late final TextEditingController _remarksController;
  bool _isSaving = false;

  final List<String> _commonSubjects = [
    'Arabic Grammar',
    'Quran Hifz',
    'Tajweed',
    'Fiqh',
    'Hadith',
    'Aqeedah',
    'Islamic Studies',
    'English',
  ];

  final List<String> _remarkPresets = [
    'MashaAllah, excellent progress',
    'Good recitation & tajweed',
    'Shows steady improvement',
    'Needs more practice in revision',
    'Well behaved, active and punctual',
  ];

  @override
  void initState() {
    super.initState();

    if (widget.existingReport != null) {
      _selectedTerm = _normalizeTerm((widget.existingReport!['term'] ?? '').toString());
      _remarksController = TextEditingController(text: widget.existingReport!['remarks'] ?? '');

      final grades = widget.existingReport!['grades'] as List<dynamic>? ?? [];
      _subjectScores = grades.map((g) => {
        'subject': g['subject'] ?? '',
        'mark': g['mark'] ?? 0,
      }).toList();
    } else {
      _remarksController = TextEditingController();
      _subjectScores = [
        {'subject': 'Arabic Grammar', 'mark': 85},
        {'subject': 'Quran Hifz', 'mark': 90},
        {'subject': 'Fiqh', 'mark': 75},
      ];
    }

    _loadStudents();
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    setState(() => _isLoadingStudents = true);
    try {
      final list = await ref.read(studentRepositoryProvider).getStudents();
      setState(() {
        _allStudents = list;
        _isLoadingStudents = false;

        if (widget.existingReport != null) {
          final studentData = widget.existingReport!['studentId'];
          final idToMatch = studentData is Map ? studentData['_id'] : studentData;
          try {
            _selectedStudent = list.firstWhere((s) => s.id == idToMatch);
            _selectedClass = _selectedStudent?.classroom;
            if (_selectedStudent?.shift != null && _selectedStudent!.shift!.isNotEmpty) {
              _selectedShift = _selectedStudent!.shift!;
            } else if (widget.existingReport!['shift'] != null) {
              _selectedShift = widget.existingReport!['shift'].toString();
            }
          } catch (_) {
            // Not found
          }
        }
      });
    } catch (e) {
      setState(() => _isLoadingStudents = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load students: ${friendlyErrorMessage(e)}')),
        );
      }
    }
  }

  void _addSubjectRow([String subjectName = '']) {
    setState(() {
      _subjectScores.add({'subject': subjectName, 'mark': 80});
    });
  }

  void _removeSubjectRow(int index) {
    setState(() {
      _subjectScores.removeAt(index);
    });
  }

  double _calculateAverage() {
    if (_subjectScores.isEmpty) return 0.0;
    double total = 0;
    for (var item in _subjectScores) {
      total += (item['mark'] as num);
    }
    return total / _subjectScores.length;
  }

  String _calculateStatus() {
    if (_subjectScores.isEmpty) return 'Passed';
    return _calculateAverage() >= 50 ? 'Passed' : 'Failed';
  }

  String _resolveGrade(num mark) {
    if (mark >= 85) return 'A';
    if (mark >= 75) return 'B';
    if (mark >= 60) return 'C';
    if (mark >= 50) return 'D';
    return 'F';
  }

  Future<void> _submitReport() async {
    if (_selectedStudent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a student first')),
      );
      return;
    }

    if (_subjectScores.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one subject score')),
      );
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final dio = ref.read(dioProvider);
    final evaluationStatus = _calculateStatus();

    final formattedGrades = _subjectScores.map((g) {
      final mark = g['mark'] as num;
      return {
        'subject': g['subject'],
        'mark': mark,
        'grade': _resolveGrade(mark),
      };
    }).toList();

    try {
      final studentShift = _selectedStudent!.shift?.isNotEmpty == true
          ? _selectedStudent!.shift!
          : (_selectedShift != 'All' ? _selectedShift : 'Shift-1');

      await dio.post('/progress-reports', data: {
        'studentId': _selectedStudent!.id,
        'term': _selectedTerm,
        'grades': formattedGrades,
        'remarks': _remarksController.text.trim(),
        'evaluationStatus': evaluationStatus,
        'shift': studentShift,
        'classroom': _selectedStudent!.classroom,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Academic progress report submitted successfully!'),
            backgroundColor: AbmTokens.success,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit: ${friendlyErrorMessage(e)}')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final instituteId = ref.watch(selectedInstituteProvider).id;
    ref.listen(evaluationTermsProvider(instituteId), (prev, next) {
      next.whenData((terms) {
        if (terms.isNotEmpty && !listEquals(terms, _terms)) {
          setState(() {
            _terms = List<String>.from(terms);
            _selectedTerm = _normalizeTerm(_selectedTerm);
          });
        }
      });
    });

    // Extract all distinct classes
    final classes = _allStudents
        .map((s) => s.classroom.trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    // Filter students by selected class and shift
    final filteredStudents = _allStudents.where((s) {
      if (_selectedClass != null && s.classroom.trim() != _selectedClass) {
        return false;
      }
      if (_selectedShift != 'All') {
        final sShift = s.shift?.trim();
        if (sShift != _selectedShift) return false;
      }
      return true;
    }).toList();

    final avgScore = _calculateAverage();
    final overallStatus = _calculateStatus();
    final isPassed = overallStatus == 'Passed';

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: widget.existingReport != null ? 'Edit Academic Progress' : 'Academic Progress',
        subtitle: 'Record marks, grades, and behavioral remarks for students',
        showBack: true,
      ),
      body: _isLoadingStudents
          ? const AbmListSkeleton()
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── STEP 1: CLASSROOM & SHIFT SELECTION ──────────────────────
                    _buildSectionHeader(
                      stepNumber: '1',
                      title: 'Select Class & Shift',
                      subtitle: 'Filter students by their enrolled madrasa class and shift schedule',
                    ),
                    const SizedBox(height: AbmTokens.s12),

                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final classDrop = DropdownButtonFormField<String?>(
                                initialValue: _selectedClass,
                                isExpanded: true,
                                decoration: _dec(label: 'Target Class', prefix: LucideIcons.graduationCap),
                                items: [
                                  const DropdownMenuItem(value: null, child: Text('All Classes', overflow: TextOverflow.ellipsis)),
                                  ...classes.map((c) {
                                    final count = _allStudents.where((s) => s.classroom.trim() == c).length;
                                    return DropdownMenuItem(
                                      value: c,
                                      child: Text('$c ($count)', overflow: TextOverflow.ellipsis),
                                    );
                                  }),
                                ],
                                onChanged: (val) {
                                  setState(() {
                                    _selectedClass = val;
                                    if (_selectedStudent != null && val != null && _selectedStudent!.classroom.trim() != val) {
                                      _selectedStudent = null;
                                    }
                                  });
                                },
                              );
                              final shiftDrop = DropdownButtonFormField<String>(
                                value: _selectedShift,
                                isExpanded: true,
                                decoration: _dec(label: 'Target Shift', prefix: LucideIcons.clock),
                                items: const [
                                  DropdownMenuItem(value: 'All', child: Text('All Shifts', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Shift-1', child: Text('Shift 1 (Morning)', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Shift-2', child: Text('Shift 2 (Afternoon)', overflow: TextOverflow.ellipsis)),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() {
                                      _selectedShift = val;
                                      if (_selectedStudent != null && val != 'All' && _selectedStudent!.shift != val) {
                                        _selectedStudent = null;
                                      }
                                    });
                                  }
                                },
                              );
                              final resetBtn = (_selectedClass != null || _selectedShift != 'All')
                                  ? AbmButton(
                                      label: 'Reset',
                                      kind: AbmButtonKind.secondary,
                                      icon: LucideIcons.x,
                                      onPressed: () => setState(() {
                                        _selectedClass = null;
                                        _selectedShift = 'All';
                                      }),
                                    )
                                  : null;

                              if (constraints.maxWidth < 560) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    classDrop,
                                    const SizedBox(height: AbmTokens.s12),
                                    shiftDrop,
                                    if (resetBtn != null) ...[
                                      const SizedBox(height: AbmTokens.s8),
                                      Align(alignment: Alignment.centerRight, child: resetBtn),
                                    ],
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  Expanded(flex: 6, child: classDrop),
                                  const SizedBox(width: AbmTokens.s12),
                                  Expanded(flex: 5, child: shiftDrop),
                                  if (resetBtn != null) ...[
                                    const SizedBox(width: AbmTokens.s8),
                                    resetBtn,
                                  ],
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: AbmTokens.s12),
                          // Quick Shift pills
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('Shift: ', style: AbmType.tiny),
                              _buildShiftChip('All', 'All Shifts'),
                              _buildShiftChip('Shift-1', 'Shift 1'),
                              _buildShiftChip('Shift-2', 'Shift 2'),
                            ],
                          ),
                          if (classes.isNotEmpty) ...[
                            const SizedBox(height: AbmTokens.s12),
                            Text('Quick Class Selection:', style: AbmType.tiny),
                            const SizedBox(height: AbmTokens.s8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: classes.map((c) {
                                  final isSel = _selectedClass == c;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: AbmTokens.s8),
                                    child: AbmChip(
                                      label: c,
                                      selected: isSel,
                                      onTap: () {
                                        setState(() {
                                          _selectedClass = isSel ? null : c;
                                          if (_selectedStudent != null && _selectedClass != null && _selectedStudent!.classroom.trim() != _selectedClass) {
                                            _selectedStudent = null;
                                          }
                                        });
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

                    // ── STEP 2: STUDENT SELECTION ────────────────────────────────
                    _buildSectionHeader(
                      stepNumber: '2',
                      title: 'Select Student',
                      subtitle: (_selectedClass != null || _selectedShift != 'All')
                          ? 'Showing students in ${_selectedClass ?? 'All Classes'}${_selectedShift != 'All' ? ' • $_selectedShift' : ''} (${filteredStudents.length} available)'
                          : 'Choose a student (${_allStudents.length} total students enrolled)',
                    ),
                    const SizedBox(height: AbmTokens.s12),

                    if (_selectedStudent == null)
                      _buildStudentPickerBox(context, filteredStudents)
                    else
                      _buildSelectedStudentCard(context),

                    const SizedBox(height: AbmTokens.s24),

                    // ── STEP 3: EVALUATION TERM ──────────────────────────────────
                    _buildSectionHeader(
                      stepNumber: '3',
                      title: 'Evaluation Term',
                      subtitle: 'Select the academic exam or grading period',
                    ),
                    const SizedBox(height: AbmTokens.s12),

                    _card(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('${_terms.join('|')}::$_selectedTerm'),
                        initialValue: _selectedTerm,
                        decoration: _dec(prefix: LucideIcons.calendar),
                        items: _terms.map((term) => DropdownMenuItem(value: term, child: Text(term, style: AbmType.name))).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedTerm = val);
                        },
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

                    // ── STEP 4: SUBJECT SCORES ───────────────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _buildSectionHeader(
                            stepNumber: '4',
                            title: 'Subject Scores & Marks',
                            subtitle: 'Enter marks (0-100) for each evaluated subject',
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        AbmButton(
                          label: 'Add Subject',
                          icon: LucideIcons.plus,
                          onPressed: () => _addSubjectRow(),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s12),

                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Common subject chips
                          Row(
                            children: [
                              const Icon(LucideIcons.sparkles, size: 14, color: AbmTokens.gold),
                              const SizedBox(width: AbmTokens.s8),
                              Text('Quick Add Subjects:', style: AbmType.tiny),
                            ],
                          ),
                          const SizedBox(height: AbmTokens.s8),
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: _commonSubjects.map((s) {
                              final alreadyAdded = _subjectScores.any((item) => (item['subject'] as String).toLowerCase() == s.toLowerCase());
                              return AbmPressable(
                                onTap: alreadyAdded ? null : () => _addSubjectRow(s),
                                borderRadius: AbmTokens.br8,
                                semanticLabel: s,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                                  decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        alreadyAdded ? LucideIcons.check : LucideIcons.plus,
                                        size: 13,
                                        color: alreadyAdded ? AbmTokens.success : AbmTokens.muted,
                                      ),
                                      const SizedBox(width: AbmTokens.s4),
                                      Text(s, style: AbmType.tiny.copyWith(color: alreadyAdded ? AbmTokens.muted : AbmTokens.ink)),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),

                          const SizedBox(height: AbmTokens.s12),
                          const AbmHairline(),
                          const SizedBox(height: AbmTokens.s12),

                          // Subject rows
                          for (int i = 0; i < _subjectScores.length; i++) ...[
                            _buildSubjectScoreRow(context, i),
                            if (i < _subjectScores.length - 1) const SizedBox(height: AbmTokens.s12),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

                    // ── STEP 5: TEACHER REMARKS ──────────────────────────────────
                    _buildSectionHeader(
                      stepNumber: '5',
                      title: 'Teacher Remarks & Feedback',
                      subtitle: 'Provide constructive behavioral and academic feedback',
                    ),
                    const SizedBox(height: AbmTokens.s12),

                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFormField(
                            controller: _remarksController,
                            maxLines: 3,
                            style: AbmType.body,
                            decoration: _dec(hint: 'Add behavioral observations, strengths, or areas for improvement...'),
                          ),
                          const SizedBox(height: AbmTokens.s12),
                          Text('Quick Feedback Suggestions:', style: AbmType.tiny),
                          const SizedBox(height: AbmTokens.s8),
                          Wrap(
                            spacing: AbmTokens.s8,
                            runSpacing: AbmTokens.s8,
                            children: _remarkPresets.map((preset) {
                              return AbmPressable(
                                onTap: () {
                                  final current = _remarksController.text.trim();
                                  if (current.isEmpty) {
                                    _remarksController.text = preset;
                                  } else if (!current.contains(preset)) {
                                    _remarksController.text = '$current. $preset';
                                  }
                                },
                                borderRadius: AbmTokens.br8,
                                semanticLabel: preset,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                                  decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                                  child: Text(preset, style: AbmType.tiny.copyWith(color: AbmTokens.ink)),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

                    // ── LIVE EVALUATION SUMMARY BANNER ───────────────────────────
                    Container(
                      padding: const EdgeInsets.all(AbmTokens.s16),
                      decoration: BoxDecoration(
                        color: isPassed ? AbmTokens.successSoft : AbmTokens.dangerSoft,
                        borderRadius: AbmTokens.br12,
                        border: Border.all(color: (isPassed ? AbmTokens.success : AbmTokens.danger).withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(AbmTokens.s8),
                            decoration: BoxDecoration(
                              color: (isPassed ? AbmTokens.success : AbmTokens.danger).withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isPassed ? LucideIcons.award : LucideIcons.alertTriangle,
                              color: isPassed ? AbmTokens.success : AbmTokens.danger,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: AbmTokens.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Overall Result: $overallStatus (${avgScore.toStringAsFixed(1)}%)',
                                  style: AbmType.section.copyWith(color: isPassed ? AbmTokens.success : AbmTokens.danger),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_subjectScores.length} subjects evaluated · Minimum passing grade is 50%',
                                  style: AbmType.secondary,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AbmTokens.s12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                            decoration: BoxDecoration(
                              color: isPassed ? AbmTokens.success : AbmTokens.danger,
                              borderRadius: AbmTokens.br8,
                            ),
                            child: Text(
                              _resolveGrade(avgScore),
                              style: AbmType.section.copyWith(color: AbmTokens.onBrand),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AbmTokens.s24),

                    // ── SUBMIT BUTTON ────────────────────────────────────────────
                    AbmButton(
                      label: _isSaving
                          ? 'Saving…'
                          : (widget.existingReport != null ? 'Save Changes' : 'Submit Progress Report'),
                      icon: _isSaving ? null : LucideIcons.send,
                      expand: true,
                      onPressed: _isSaving ? null : _submitReport,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: child,
      );

  InputDecoration _dec({String? hint, String? label, IconData? prefix}) => InputDecoration(
        hintText: hint,
        hintStyle: AbmType.secondary,
        labelText: label,
        labelStyle: AbmType.secondary,
        filled: true,
        fillColor: AbmTokens.fill,
        prefixIcon: prefix != null ? Icon(prefix, size: 18, color: AbmTokens.muted) : null,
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
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      );

  InputDecoration _fieldDec({String? hint, String? suffix}) => InputDecoration(
        hintText: hint,
        hintStyle: AbmType.secondary,
        suffixText: suffix,
        isDense: true,
        filled: true,
        fillColor: AbmTokens.canvas,
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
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

  Widget _buildShiftChip(String shiftValue, String label) {
    final isSel = _selectedShift == shiftValue;
    return AbmChip(
      label: label,
      selected: isSel,
      onTap: () {
        setState(() {
          _selectedShift = shiftValue;
          if (_selectedStudent != null && shiftValue != 'All' && _selectedStudent!.shift != shiftValue) {
            _selectedStudent = null;
          }
        });
      },
    );
  }

  Widget _buildSectionHeader({
    required String stepNumber,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AbmTokens.brandSoft, shape: BoxShape.circle),
          child: Text(stepNumber, style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: AbmTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AbmType.section),
              Text(subtitle, style: AbmType.secondary),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStudentPickerBox(BuildContext context, List<StudentModel> students) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.userCheck, size: 18, color: AbmTokens.brand),
              const SizedBox(width: AbmTokens.s8),
              Expanded(
                child: Text(
                  'Choose Student (${students.length} available)',
                  style: AbmType.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              AbmButton(
                label: 'Search & Select',
                kind: AbmButtonKind.secondary,
                icon: LucideIcons.search,
                onPressed: () => _openStudentSearchDialog(context, students),
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          DropdownButtonFormField<StudentModel?>(
            initialValue: _selectedStudent,
            isExpanded: true,
            hint: Text(
              students.isEmpty ? 'No students found in this class' : 'Choose a student from dropdown...',
              style: AbmType.secondary,
            ),
            decoration: _dec(),
            items: students.map((s) {
              final shiftLabel = s.shift?.isNotEmpty == true ? s.shift! : 'No Shift';
              return DropdownMenuItem<StudentModel?>(
                value: s,
                child: Text('${s.fullName} · Adm: ${s.admissionNumber} (${s.classroom} • $shiftLabel)', overflow: TextOverflow.ellipsis, style: AbmType.body),
              );
            }).toList(),
            onChanged: (val) {
              setState(() => _selectedStudent = val);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedStudentCard(BuildContext context) {
    final s = _selectedStudent!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.successSoft,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.success.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          AbmAvatar(name: s.fullName, radius: 22, tint: AbmTokens.success),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.fullName, style: AbmType.name),
                const SizedBox(height: AbmTokens.s4),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AbmStatusPill(
                      label: 'Class: ${s.classroom}${s.shift?.isNotEmpty == true ? ' • ${s.shift}' : ''}',
                      color: AbmTokens.success,
                    ),
                    Text('Admission No: ${s.admissionNumber}', style: AbmType.secondary),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmButton(
            label: 'Change',
            kind: AbmButtonKind.secondary,
            icon: LucideIcons.repeat,
            onPressed: () => setState(() => _selectedStudent = null),
          ),
        ],
      ),
    );
  }

  Widget _buildSubjectScoreRow(BuildContext context, int index) {
    final score = _subjectScores[index];
    final mark = (score['mark'] as num?) ?? 0;
    final grade = _resolveGrade(mark);
    final gradeColor = mark >= 50 ? AbmTokens.success : AbmTokens.danger;

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s8),
      decoration: BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          // Subject Name
          Expanded(
            flex: 4,
            child: TextFormField(
              initialValue: score['subject'],
              style: AbmType.body,
              decoration: _fieldDec(hint: 'Subject Name (e.g. Quran)'),
              validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
              onChanged: (val) {
                score['subject'] = val.trim();
              },
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          // Mark input
          Expanded(
            flex: 2,
            child: TextFormField(
              initialValue: score['mark'].toString(),
              keyboardType: TextInputType.number,
              style: AbmType.body,
              decoration: _fieldDec(hint: 'Mark', suffix: '/100'),
              validator: (val) {
                if (val == null || val.isEmpty) return 'Required';
                final numVal = num.tryParse(val);
                if (numVal == null || numVal < 0 || numVal > 100) return '0-100';
                return null;
              },
              onChanged: (val) {
                score['mark'] = num.tryParse(val) ?? 0;
                setState(() {}); // update grade badge live
              },
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          // Grade badge
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: gradeColor.withValues(alpha: 0.12),
              borderRadius: AbmTokens.br8,
            ),
            child: Text(grade, style: AbmType.name.copyWith(color: gradeColor)),
          ),
          const SizedBox(width: AbmTokens.s4),
          // Trash icon
          AbmIconButton(
            icon: LucideIcons.trash2,
            tooltip: 'Remove subject',
            color: AbmTokens.danger,
            onTap: () => _removeSubjectRow(index),
          ),
        ],
      ),
    );
  }

  void _openStudentSearchDialog(BuildContext context, List<StudentModel> students) {
    String search = '';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dialogFiltered = students.where((s) {
            return search.isEmpty ||
                s.fullName.toLowerCase().contains(search.toLowerCase()) ||
                s.admissionNumber.toLowerCase().contains(search.toLowerCase()) ||
                s.classroom.toLowerCase().contains(search.toLowerCase());
          }).toList();

          return AlertDialog(
            backgroundColor: AbmTokens.canvas,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
            title: Row(
              children: [
                const Icon(LucideIcons.search, color: AbmTokens.brand),
                const SizedBox(width: AbmTokens.s8),
                Expanded(child: Text('Search Student', style: AbmType.section)),
              ],
            ),
            content: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 440,
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.55,
              ),
              child: SizedBox(
                width: double.maxFinite,
                child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    style: AbmType.body,
                    onChanged: (val) => setDialogState(() => search = val.trim()),
                    decoration: _dec(hint: 'Type student name or admission number...'),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  Text('Showing ${dialogFiltered.length} students', style: AbmType.tiny),
                  const SizedBox(height: AbmTokens.s8),
                  Expanded(
                    child: dialogFiltered.isEmpty
                        ? Center(child: Text('No students match your search', style: AbmType.secondary))
                        : ListView.separated(
                            itemCount: dialogFiltered.length,
                            separatorBuilder: (_, _) => const AbmHairline(),
                            itemBuilder: (ctx, idx) {
                              final st = dialogFiltered[idx];
                              return ListTile(
                                leading: AbmAvatar(name: st.fullName, radius: 18),
                                title: Text(st.fullName, style: AbmType.name),
                                subtitle: Text('Adm: ${st.admissionNumber} · Class: ${st.classroom} • Shift: ${st.shift ?? 'No Shift'}', style: AbmType.tiny),
                                trailing: const Icon(LucideIcons.chevronRight, size: 16, color: AbmTokens.muted),
                                onTap: () {
                                  setState(() {
                                    _selectedStudent = st;
                                    _selectedClass = st.classroom;
                                    if (st.shift != null && st.shift!.isNotEmpty) {
                                      _selectedShift = st.shift!;
                                    }
                                  });
                                  Navigator.pop(ctx);
                                },
                              );
                            },
                          ),
                  ),
                ],
                ),
              ),
            ),
            actions: [
              AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
            ],
          );
        },
      ),
    );
  }
}
