import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/network/paged_result.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final examRepositoryProvider =
    Provider<ExamRepository>((ref) => ExamRepository(ref.watch(dioProvider)));

class ExamQuery {
  const ExamQuery({this.classroom, this.shift, this.page = 1});
  final String? classroom;
  final String? shift;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is ExamQuery &&
      classroom == other.classroom &&
      shift == other.shift &&
      page == other.page;

  @override
  int get hashCode => Object.hash(classroom, shift, page);
}

final examsPageProvider =
    FutureProvider.autoDispose.family<PagedResult<Exam>, ExamQuery>((ref, q) {
  ref.watch(selectedInstituteProvider);
  return ref.read(examRepositoryProvider).getExamsPage(
        classroom: (q.classroom == null || q.classroom == 'All' || q.classroom!.isEmpty) ? null : q.classroom,
        shift: (q.shift == null || q.shift == 'All' || q.shift!.isEmpty) ? null : q.shift,
        page: q.page,
      );
});

final examsListProvider = FutureProvider.autoDispose.family<List<Exam>, String>((ref, classroom) {
  ref.watch(selectedInstituteProvider);
  return ref.read(examRepositoryProvider).getExams(classroom: classroom == 'All' ? null : classroom);
});

final examResultsProvider = FutureProvider.autoDispose.family<List<ExamResult>, String>(
    (ref, examId) => ref.read(examRepositoryProvider).getExamResults(examId));

// The current user's workflow access for an exam (approve / publish / edit).
final examAccessProvider = FutureProvider.autoDispose.family<ExamAccess, String>(
    (ref, examId) => ref.read(examRepositoryProvider).getMyAccess(examId));

final myResultsProvider =
    FutureProvider.autoDispose<List<ExamResult>>((ref) => ref.read(examRepositoryProvider).getMyResults());

/// The institute-wide grade scheme (pass mark + grade bands).
final gradeSchemeProvider = FutureProvider.autoDispose<GradeScheme>((ref) {
  ref.watch(selectedInstituteProvider);
  return ref.read(examRepositoryProvider).getGradeScheme();
});

/// One grade band: a letter/label awarded from [min]% upward.
class GradeBand {
  const GradeBand(this.grade, this.min);
  final String grade;
  final double min;
  factory GradeBand.fromJson(Map<String, dynamic> j) =>
      GradeBand((j['grade'] ?? '').toString(), (j['min'] as num?)?.toDouble() ?? 0);
  Map<String, dynamic> toJson() => {'grade': grade, 'min': min};
}

/// Institute-wide exam grading rules (configurable by an admin).
class GradeScheme {
  const GradeScheme({required this.passMark, required this.bands});
  final double passMark; // percentage pass/fail cutoff
  final List<GradeBand> bands; // kept highest-min first

  factory GradeScheme.fromJson(Map<String, dynamic> j) => GradeScheme(
        passMark: (j['passMark'] as num?)?.toDouble() ?? 40,
        bands: (((j['bands'] as List?) ?? [])
            .map((e) => GradeBand.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
          ..sort((a, b) => b.min.compareTo(a.min))),
      );

  static const fallback = GradeScheme(passMark: 40, bands: [
    GradeBand('A+', 90), GradeBand('A', 80), GradeBand('B', 70),
    GradeBand('C', 60), GradeBand('D', 50), GradeBand('F', 0),
  ]);

  /// Letter grade for a percentage (first band whose [min] it reaches).
  String gradeFor(num pct) {
    for (final b in bands) {
      if (pct >= b.min) return b.grade;
    }
    return bands.isNotEmpty ? bands.last.grade : 'F';
  }

  /// Grade used when a student fails (either below overall passMark or failing any single subject).
  String get failingGrade {
    final explicit = bands.where((b) => RegExp(r'^(f|fail|raasib)$', caseSensitive: false).hasMatch(b.grade.trim()));
    return explicit.isNotEmpty ? explicit.first.grade : 'F';
  }

  bool passed(num pct) => pct >= passMark;

  /// True only when the student met [passMark] overall AND in every subject of [exam].
  bool isResultPassing(Exam? exam, ExamResult? result) =>
      resultPassed(exam, result, passMark);

  /// Shared pass/fail evaluator: requires [result] to be non-empty, overall
  /// percentage >= [passMark], and EVERY subject in [exam] present with score % >= [passMark].
  static bool resultPassed(Exam? exam, ExamResult? result, double passMark) {
    if (result == null || result.maxTotal <= 0) return false;
    if (result.percentage < passMark) return false;
    if (exam != null && exam.subjects.isNotEmpty) {
      final bySubj = {for (final m in result.marks) m.subject.trim(): m};
      for (final s in exam.subjects) {
        final m = bySubj[s.name.trim()];
        if (m == null) return false;
        final max = exam.subjectMaxTotal(s);
        final earned = exam.hasInternalFor(s) ? m.combined : m.score;
        final subjPassMark = s.effectivePassMark(passMark);
        if (max > 0 && (earned / max) * 100 < subjPassMark) return false;
      }
      return true;
    }
    return result.marks.isNotEmpty;
  }
}

class ExamSubject {
  const ExamSubject({
    required this.name,
    required this.maxMarks,
    this.teacher = '',
    this.internalEnabled = true,
    this.passMark,
  });
  final String name;
  final int maxMarks;
  final String teacher;
  final bool internalEnabled;
  final double? passMark;

  double effectivePassMark(double fallbackPassMark) => passMark ?? fallbackPassMark;

  factory ExamSubject.fromJson(Map<String, dynamic> j) =>
      ExamSubject(
        name: (j['name'] ?? '').toString(),
        maxMarks: (j['maxMarks'] as num?)?.toInt() ?? 100,
        teacher: (j['teacher'] ?? '').toString(),
        internalEnabled: j['internalEnabled'] != false,
        passMark: (j['passMark'] as num?)?.toDouble(),
      );
  Map<String, dynamic> toJson() => {
        'name': name,
        'maxMarks': maxMarks,
        if (teacher.isNotEmpty) 'teacher': teacher,
        'internalEnabled': internalEnabled,
        'passMark': passMark,
      };
}

class Exam {
  const Exam({
    required this.id,
    required this.name,
    required this.classroom,
    this.shift = 'Shift-1',
    this.term = '',
    this.date,
    this.subjects = const [],
    this.internalEnabled = false,
    this.classInternalEnabled = true,
    this.classInternalMax = 0,
    this.subjectInternalMax = 0,
    this.assignedTeacher = '',
    this.createdByName = '',
    this.createdAt,
    this.classApproved = false,
    this.classApprovedBy = '',
    this.classApprovedAt,
    this.published = false,
    this.publishedBy = '',
    this.publishedAt,
  });
  final String id;
  final String name;
  final String classroom;
  final String shift;
  final String term;
  final DateTime? date;
  final List<ExamSubject> subjects;
  final bool internalEnabled;
  // The class master switch (Classroom.internalMarksEnabled). When false, internals
  // are off for EVERY exam of this class (e.g. UKG) and turning on a single exam
  // won't help — the UI should point the admin to Class settings instead.
  final bool classInternalEnabled;
  final int classInternalMax;
  final int subjectInternalMax;
  final String assignedTeacher;
  final String createdByName;
  final DateTime? createdAt;
  // Annual result workflow.
  final bool classApproved; // Class Teacher signed off
  final String classApprovedBy;
  final DateTime? classApprovedAt;
  final bool published; // visible to the student/family login (Principal publish)
  final String publishedBy;
  final DateTime? publishedAt;

  int get internalMax => internalEnabled ? (classInternalMax + subjectInternalMax) : 0;
  bool hasInternalFor(ExamSubject s) => internalEnabled && s.internalEnabled;
  int internalMaxFor(ExamSubject s) => hasInternalFor(s) ? internalMax : 0;
  int subjectMaxTotal(ExamSubject s) => s.maxMarks + internalMaxFor(s);

  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
        id: (j['id'] ?? j['_id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        classroom: (j['classroom'] ?? '').toString(),
        shift: (j['shift'] ?? 'Shift-1').toString(),
        term: (j['term'] ?? '').toString(),
        date: j['date'] != null ? DateTime.tryParse(j['date'].toString()) : null,
        subjects: (j['subjects'] as List? ?? [])
            .map((e) => ExamSubject.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        internalEnabled: j['internalEnabled'] == true,
        classInternalEnabled: j['classInternalEnabled'] != false,
        classInternalMax: (j['classInternalMax'] as num?)?.toInt() ?? 0,
        subjectInternalMax: (j['subjectInternalMax'] as num?)?.toInt() ?? 0,
        assignedTeacher: (j['assignedTeacher'] ?? '').toString(),
        createdByName: (j['createdByName'] ?? '').toString(),
        createdAt: j['createdAt'] != null ? DateTime.tryParse(j['createdAt'].toString()) : null,
        classApproved: j['classApproved'] == true,
        classApprovedBy: (j['classApprovedBy'] ?? '').toString(),
        classApprovedAt: j['classApprovedAt'] != null ? DateTime.tryParse(j['classApprovedAt'].toString()) : null,
        // Strictly require published == true so unapproved/legacy exams never appear visible.
        published: j['published'] == true,
        publishedBy: (j['publishedBy'] ?? '').toString(),
        publishedAt: j['publishedAt'] != null ? DateTime.tryParse(j['publishedAt'].toString()) : null,
      );
}

class ExamMark {
  const ExamMark({required this.subject, required this.score, this.classInternal = 0, this.subjectInternal = 0});
  final String subject;
  final num score; // external exam mark
  final num classInternal;
  final num subjectInternal;
  num get internalTotal => classInternal + subjectInternal;
  num get combined => score + classInternal + subjectInternal;
  factory ExamMark.fromJson(Map<String, dynamic> j) => ExamMark(
        subject: (j['subject'] ?? '').toString(),
        score: (j['score'] as num?) ?? 0,
        classInternal: (j['classInternal'] as num?) ?? 0,
        subjectInternal: (j['subjectInternal'] as num?) ?? 0,
      );
}

// What the current user may edit for an exam (from GET /exams/:id/my-access).
class ExamAccess {
  const ExamAccess({
    this.canEditAll = true,
    this.editableSubjects = const {},
    this.isClassTeacher = false,
    this.canEditClassInternal = true,
    this.canApprove = false,
    this.canPublish = false,
    this.isPrincipal = false,
  });
  final bool canEditAll;
  final Set<String> editableSubjects;
  final bool isClassTeacher;
  final bool canEditClassInternal;
  final bool canApprove; // class teacher or admin
  final bool canPublish; // principal or admin
  final bool isPrincipal;
  bool canScore(String subject) => canEditAll || editableSubjects.contains(subject);
  factory ExamAccess.fromJson(Map<String, dynamic> j) => ExamAccess(
        canEditAll: j['canEditAll'] == true,
        editableSubjects: ((j['editableSubjects'] as List?) ?? []).map((e) => e.toString()).toSet(),
        isClassTeacher: j['isClassTeacher'] == true,
        canEditClassInternal: j['canEditClassInternal'] == true,
        canApprove: j['canApprove'] == true,
        canPublish: j['canPublish'] == true,
        isPrincipal: j['isPrincipal'] == true,
      );
}

class ExamResult {
  const ExamResult({
    required this.id,
    required this.examId,
    required this.studentId,
    this.classroom = '',
    this.shift = '',
    this.marks = const [],
    this.total = 0,
    this.maxTotal = 0,
    this.percentage = 0,
    this.grade = '',
    this.remarks = '',
    this.exam,
    this.hold = false,
    this.holdReason = '',
    this.heldBy = '',
  });
  final String id;
  final String examId;
  final String studentId;
  final String classroom;
  final String shift;
  final List<ExamMark> marks;
  final num total;
  final num maxTotal;
  final num percentage;
  final String grade;
  final String remarks;
  final Exam? exam;
  final bool hold;
  final String holdReason;
  final String heldBy;

  factory ExamResult.fromJson(Map<String, dynamic> j) => ExamResult(
        id: (j['id'] ?? j['_id'] ?? '').toString(),
        examId: (j['examId'] ?? '').toString(),
        studentId: (j['studentId'] ?? '').toString(),
        classroom: (j['classroom'] ?? '').toString(),
        shift: (j['shift'] ?? '').toString(),
        marks: (j['marks'] as List? ?? [])
            .map((e) => ExamMark.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        total: (j['total'] as num?) ?? 0,
        maxTotal: (j['maxTotal'] as num?) ?? 0,
        percentage: (j['percentage'] as num?) ?? 0,
        grade: (j['grade'] ?? '').toString(),
        remarks: (j['remarks'] ?? '').toString(),
        exam: j['exam'] != null ? Exam.fromJson(Map<String, dynamic>.from(j['exam'] as Map)) : null,
        hold: j['hold'] == true,
        holdReason: (j['holdReason'] ?? '').toString(),
        heldBy: (j['heldBy'] ?? '').toString(),
      );
}

class ExamRepository {
  ExamRepository(this._dio);
  final Dio _dio;

  Future<List<Exam>> getExams({String? classroom, String? shift}) async {
    final r = await _dio.get('/exams', queryParameters: {
      if (classroom != null && classroom.isNotEmpty && classroom != 'All') 'classroom': classroom,
      if (shift != null && shift.isNotEmpty && shift != 'All') 'shift': shift,
    });
    return (r.data as List).map((e) => Exam.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<PagedResult<Exam>> getExamsPage({
    String? classroom,
    String? shift,
    required int page,
    int limit = 20,
  }) async {
    final r = await _dio.get('/exams', queryParameters: {
      if (classroom != null && classroom.isNotEmpty && classroom != 'All') 'classroom': classroom,
      if (shift != null && shift.isNotEmpty && shift != 'All') 'shift': shift,
      'page': page,
      'limit': limit,
    });
    return PagedResult<Exam>.fromJson(
      r.data as Map<String, dynamic>,
      (json) => Exam.fromJson(Map<String, dynamic>.from(json as Map)),
    );
  }

  Future<Exam> createExam({
    required String name,
    required String classroom,
    String shift = 'Shift-1',
    String term = '',
    DateTime? date,
    required List<ExamSubject> subjects,
    String assignedTeacher = '',
    bool internalEnabled = true,
    int classInternalMax = 2,
    int subjectInternalMax = 3,
  }) async {
    final r = await _dio.post('/exams', data: {
      'name': name,
      'classroom': classroom,
      'shift': shift,
      'term': term,
      if (date != null) 'date': date.toIso8601String(),
      'subjects': subjects.map((s) => s.toJson()).toList(),
      'internalEnabled': internalEnabled,
      'classInternalMax': classInternalMax,
      'subjectInternalMax': subjectInternalMax,
      if (assignedTeacher.isNotEmpty) 'assignedTeacher': assignedTeacher,
    });
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<Exam> updateExam(
    String examId, {
    String? name,
    String? classroom,
    String? shift,
    String? term,
    DateTime? date,
    List<ExamSubject>? subjects,
    String? assignedTeacher,
    bool? internalEnabled,
    int? classInternalMax,
    int? subjectInternalMax,
  }) async {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name;
    if (classroom != null) payload['classroom'] = classroom;
    if (shift != null) payload['shift'] = shift;
    if (term != null) payload['term'] = term;
    if (date != null) payload['date'] = date.toIso8601String();
    if (subjects != null) payload['subjects'] = subjects.map((s) => s.toJson()).toList();
    if (assignedTeacher != null) payload['assignedTeacher'] = assignedTeacher;
    if (internalEnabled != null) payload['internalEnabled'] = internalEnabled;
    if (classInternalMax != null) payload['classInternalMax'] = classInternalMax;
    if (subjectInternalMax != null) payload['subjectInternalMax'] = subjectInternalMax;

    final r = await _dio.put('/exams/$examId', data: payload);
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<List<ExamResult>> getExamResults(String examId) async {
    final r = await _dio.get('/exams/$examId/results');
    return (r.data as List).map((e) => ExamResult.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<ExamAccess> getMyAccess(String examId) async {
    final r = await _dio.get('/exams/$examId/my-access');
    return ExamAccess.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  // Each entry is {subject, and only the fields this user is editing:
  // score?, classInternal?, subjectInternal?}. Server merges + authorizes per field.
  Future<ExamResult> upsertResult(String examId, {
    required String studentId,
    required List<Map<String, dynamic>> marks,
    String? remarks,
  }) async {
    final data = <String, dynamic>{'studentId': studentId, 'marks': marks};
    if (remarks != null) data['remarks'] = remarks;
    final r = await _dio.post('/exams/$examId/result', data: data);
    return ExamResult.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<void> deleteExam(String examId) => _dio.delete('/exams/$examId');

  // ── Annual result workflow ─────────────────────────────────────────────────
  /// Class Teacher sign-off. Returns the updated exam; the response may also carry
  /// a `marksComplete` summary which we ignore here (surfaced via a separate flow).
  Future<Exam> approveExam(String examId) async {
    final r = await _dio.post('/exams/$examId/approve');
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<Exam> unapproveExam(String examId) async {
    final r = await _dio.post('/exams/$examId/unapprove');
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<Exam> publishExam(String examId) async {
    final r = await _dio.post('/exams/$examId/publish');
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<Exam> unpublishExam(String examId) async {
    final r = await _dio.post('/exams/$examId/unpublish');
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  /// Hold selected students' results with a reason (shown to the student/family).
  Future<void> holdResults(String examId, List<String> studentIds, String reason) =>
      _dio.post('/exams/$examId/hold', data: {'studentIds': studentIds, 'reason': reason});

  /// Clear the hold on selected students.
  Future<void> releaseResults(String examId, List<String> studentIds) =>
      _dio.post('/exams/$examId/release', data: {'studentIds': studentIds});

  Future<List<ExamResult>> getMyResults() async {
    final r = await _dio.get('/exams/results/me');
    return (r.data as List).map((e) => ExamResult.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// The institute-wide pass mark + grade bands.
  Future<GradeScheme> getGradeScheme() async {
    final r = await _dio.get('/exams/grade-scheme');
    return GradeScheme.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  /// Save the institute-wide pass mark + grade bands (admin only).
  Future<GradeScheme> updateGradeScheme(GradeScheme scheme) async {
    final r = await _dio.put('/exams/grade-scheme', data: {
      'passMark': scheme.passMark,
      'bands': scheme.bands.map((b) => b.toJson()).toList(),
    });
    return GradeScheme.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  /// Create or update custom per-subject pass percentages (`null` resets a subject to institute default).
  Future<Exam> updateSubjectPassMarks(String examId, Map<String, double?> passMarks) async {
    final r = await _dio.put('/exams/$examId/subject-pass-marks', data: {'passMarks': passMarks});
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  /// Reset one subject's custom pass percentage back to the institute default.
  Future<Exam> resetSubjectPassMark(String examId, String subjectName) async {
    final r = await _dio.delete('/exams/$examId/subject-pass-marks/${Uri.encodeComponent(subjectName)}');
    return Exam.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  Future<List<ExamResult>> getStudentResults(String studentId) async {
    final r = await _dio.get('/exams/results/student/$studentId');
    return (r.data as List).map((e) => ExamResult.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Distinct subjects for a class WITH their timetable-assigned teacher, to
  /// prefill exam creation from the real timetable.
  Future<List<({String subject, String teacher})>> getTimetableSubjects({
    required String classroom,
    String? shift,
  }) async {
    final r = await _dio.get('/exams/timetable-subjects', queryParameters: {
      'classroom': classroom,
      if (shift != null && shift.isNotEmpty && shift != 'All') 'shift': shift,
    });
    final list = ((r.data as Map)['subjects'] as List?) ?? [];
    return list
        .map((e) => (
              subject: (e['subject'] ?? '').toString(),
              teacher: (e['teacher'] ?? '').toString(),
            ))
        .where((e) => e.subject.isNotEmpty)
        .toList();
  }
}
