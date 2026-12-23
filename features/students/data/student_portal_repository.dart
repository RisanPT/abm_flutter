import 'dart:convert';
import 'dart:typed_data';

import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ── Models (plain, no codegen) ───────────────────────────────────────────────

class PortalProfile {
  const PortalProfile({
    required this.fullName,
    required this.admissionNumber,
    required this.grade,
    this.shift,
    this.gender,
    this.guardianName,
    this.parentContact,
    this.fatherWhatsapp,
    this.motherWhatsapp,
    this.parentIqamaId,
    this.address,
    this.country,
    this.state,
    this.photoUrl,
    this.bloodGroup,
    this.dateOfBirth,
    this.admissionDate,
    this.profileEditEnabled = false,
    this.profileEditUntil,
  });
  final String fullName, admissionNumber, grade;
  final String? shift,
      gender,
      guardianName,
      parentContact,
      fatherWhatsapp,
      motherWhatsapp,
      parentIqamaId,
      address,
      country,
      state,
      photoUrl,
      bloodGroup;
  final DateTime? dateOfBirth, admissionDate, profileEditUntil;
  final bool profileEditEnabled;

  factory PortalProfile.fromJson(Map<String, dynamic> j) => PortalProfile(
        fullName: (j['fullName'] ?? '').toString(),
        admissionNumber: (j['admissionNumber'] ?? '').toString(),
        grade: (j['grade'] ?? '').toString(),
        shift: j['shift'] as String?,
        gender: j['gender'] as String?,
        guardianName: j['guardianName'] as String?,
        parentContact: j['parentContact'] as String?,
        fatherWhatsapp: j['fatherWhatsapp'] as String?,
        motherWhatsapp: j['motherWhatsapp'] as String?,
        parentIqamaId: j['parentIqamaId'] as String?,
        address: j['address'] as String?,
        country: j['country'] as String?,
        state: j['state'] as String?,
        photoUrl: j['photoUrl'] as String?,
        bloodGroup: j['bloodGroup'] as String?,
        dateOfBirth: j['dateOfBirth'] != null ? DateTime.tryParse(j['dateOfBirth'].toString()) : null,
        admissionDate: j['admissionDate'] != null ? DateTime.tryParse(j['admissionDate'].toString()) : null,
        profileEditEnabled: j['profileEditEnabled'] == true,
        profileEditUntil:
            j['profileEditUntil'] != null ? DateTime.tryParse(j['profileEditUntil'].toString()) : null,
      );
}

class StudyMaterial {
  const StudyMaterial({
    required this.title,
    required this.subject,
    required this.description,
    required this.url,
    required this.grade,
    this.resourceType = 'Document',
    this.createdAt,
  });
  final String title, subject, description, url, grade, resourceType;
  final DateTime? createdAt;

  bool get isPdf =>
      resourceType.toLowerCase() == 'pdf' ||
      url.toLowerCase().endsWith('.pdf') ||
      url.toLowerCase().contains('/pdf');
  bool get isVideo =>
      resourceType.toLowerCase() == 'video' ||
      url.toLowerCase().contains('youtube.com') ||
      url.toLowerCase().contains('youtu.be') ||
      url.toLowerCase().contains('vimeo.com');
  bool get isAudio =>
      resourceType.toLowerCase() == 'audio' ||
      url.toLowerCase().endsWith('.mp3') ||
      url.toLowerCase().endsWith('.m4a');
  bool get isDrive =>
      resourceType.toLowerCase() == 'drive' ||
      url.toLowerCase().contains('drive.google.com');

  String get displayType {
    if (isPdf) return 'PDF Document';
    if (isVideo) return 'Video Lesson';
    if (isAudio) return 'Audio Recitation';
    if (isDrive) return 'Google Drive';
    return resourceType.isNotEmpty ? resourceType : 'Document / Note';
  }

  factory StudyMaterial.fromJson(Map<String, dynamic> j) => StudyMaterial(
        title: (j['title'] ?? '').toString(),
        subject: (j['subject'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        url: (j['url'] ?? '').toString(),
        grade: (j['grade'] ?? 'all').toString(),
        resourceType: (j['resourceType'] ?? 'Document').toString(),
        createdAt: j['createdAt'] != null ? DateTime.tryParse(j['createdAt'].toString()) : null,
      );
}

class AttSummary {
  const AttSummary({required this.total, required this.present, required this.absent, required this.percentage});
  final int total, present, absent, percentage;
  factory AttSummary.fromJson(Map<String, dynamic> j) => AttSummary(
        total: (j['total'] ?? 0) as int,
        present: (j['present'] ?? 0) as int,
        absent: (j['absent'] ?? 0) as int,
        percentage: (j['percentage'] ?? 0) as int,
      );
}

class AttRecord {
  const AttRecord({required this.date, required this.status});
  final DateTime? date;
  final String status;
  factory AttRecord.fromJson(Map<String, dynamic> j) => AttRecord(
        date: j['date'] != null ? DateTime.tryParse(j['date'].toString()) : null,
        status: (j['status'] ?? '').toString(),
      );
}

class FeeSummary {
  const FeeSummary({
    required this.totalDue,
    required this.totalPaid,
    required this.balance,
    this.advanceBalance = 0,
    this.arrears = 0,
    this.currentDue = 0,
  });
  final num totalDue, totalPaid, balance, advanceBalance, arrears, currentDue;
  factory FeeSummary.fromJson(Map<String, dynamic> j) => FeeSummary(
        totalDue: (j['totalDue'] ?? 0) as num,
        totalPaid: (j['totalPaid'] ?? 0) as num,
        balance: (j['balance'] ?? 0) as num,
        advanceBalance: (j['advanceBalance'] ?? 0) as num,
        arrears: (j['arrears'] ?? 0) as num,
        currentDue: (j['currentDue'] ?? 0) as num,
      );
}

class FeeRow {
  const FeeRow({required this.monthLabel, required this.totalDue, required this.totalPaid, required this.status});
  final String monthLabel, status;
  final num totalDue, totalPaid;
  factory FeeRow.fromJson(Map<String, dynamic> j) => FeeRow(
        monthLabel: (j['monthLabel'] ?? '').toString(),
        totalDue: (j['totalDue'] ?? 0) as num,
        totalPaid: (j['totalPaid'] ?? 0) as num,
        status: (j['status'] ?? 'Pending').toString(),
      );
}

class ReportGrade {
  const ReportGrade({required this.subject, required this.mark, required this.grade});
  final String subject, grade;
  final num mark;
  factory ReportGrade.fromJson(Map<String, dynamic> j) => ReportGrade(
        subject: (j['subject'] ?? '').toString(),
        mark: (j['mark'] ?? 0) as num,
        grade: (j['grade'] ?? '').toString(),
      );
}

class ReportRow {
  const ReportRow({
    required this.academicYear,
    required this.term,
    required this.remarks,
    required this.attendanceRate,
    required this.grades,
  });
  final String academicYear, term, remarks;
  final num attendanceRate;
  final List<ReportGrade> grades;
  factory ReportRow.fromJson(Map<String, dynamic> j) => ReportRow(
        academicYear: (j['academicYear'] ?? '').toString(),
        term: (j['term'] ?? '').toString(),
        remarks: (j['remarks'] ?? '').toString(),
        attendanceRate: (j['attendanceRate'] ?? 0) as num,
        grades: ((j['grades'] as List?) ?? [])
            .map((e) => ReportGrade.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class StudentPortalData {
  const StudentPortalData({
    required this.profile,
    required this.attendance,
    required this.recentAttendance,
    required this.fees,
    required this.feeRecords,
    required this.reports,
  });
  final PortalProfile profile;
  final AttSummary attendance;
  final List<AttRecord> recentAttendance;
  final FeeSummary fees;
  final List<FeeRow> feeRecords;
  final List<ReportRow> reports;

  factory StudentPortalData.fromJson(Map<String, dynamic> j) => StudentPortalData(
        profile: PortalProfile.fromJson(Map<String, dynamic>.from(j['student'])),
        attendance: AttSummary.fromJson(Map<String, dynamic>.from(j['attendanceSummary'] ?? {})),
        recentAttendance: ((j['recentAttendance'] as List?) ?? [])
            .map((e) => AttRecord.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        fees: FeeSummary.fromJson(Map<String, dynamic>.from(j['feesSummary'] ?? {})),
        feeRecords: ((j['fees'] as List?) ?? [])
            .map((e) => FeeRow.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        reports: ((j['reports'] as List?) ?? [])
            .map((e) => ReportRow.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class PortalPeriod {
  const PortalPeriod({
    required this.period,
    required this.subjectName,
    required this.teacherName,
    required this.startTime,
    required this.endTime,
    required this.shift,
  });
  final int period;
  final String subjectName, teacherName, startTime, endTime, shift;
  factory PortalPeriod.fromJson(Map<String, dynamic> j) => PortalPeriod(
        period: (j['period'] ?? 0) as int,
        subjectName: (j['subjectName'] ?? '').toString(),
        teacherName: (j['teacherName'] ?? '').toString(),
        startTime: (j['startTime'] ?? '').toString(),
        endTime: (j['endTime'] ?? '').toString(),
        shift: (j['shift'] ?? '').toString(),
      );
}

class PortalDay {
  const PortalDay({
    required this.date,
    required this.weekday,
    required this.shift,
    required this.isToday,
    required this.periods,
  });
  final DateTime? date;
  final String weekday, shift;
  final bool isToday;
  final List<PortalPeriod> periods;
  factory PortalDay.fromJson(Map<String, dynamic> j) => PortalDay(
        date: j['date'] != null ? DateTime.tryParse(j['date'].toString()) : null,
        weekday: (j['weekday'] ?? '').toString(),
        shift: (j['shift'] ?? '').toString(),
        isToday: (j['isToday'] ?? false) as bool,
        periods: ((j['periods'] as List?) ?? [])
            .map((e) => PortalPeriod.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class StudentTimetable {
  const StudentTimetable({required this.grade, required this.days});
  final String grade;
  final List<PortalDay> days;
  factory StudentTimetable.fromJson(Map<String, dynamic> j) => StudentTimetable(
        grade: (j['grade'] ?? '').toString(),
        days: ((j['days'] as List?) ?? [])
            .map((e) => PortalDay.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

// ── Repository + provider ────────────────────────────────────────────────────

final studentPortalRepositoryProvider =
    Provider<StudentPortalRepository>((ref) => StudentPortalRepository(ref.watch(dioProvider)));

class StudentPortalRepository {
  StudentPortalRepository(this._dio);
  final Dio _dio;

  Future<StudentPortalData> getMyPortal() async {
    final r = await _dio.get('/student-portal/me');
    return StudentPortalData.fromJson(Map<String, dynamic>.from(r.data));
  }

  Future<StudentTimetable> getMyTimetable() async {
    final r = await _dio.get('/student-portal/me/timetable');
    return StudentTimetable.fromJson(Map<String, dynamic>.from(r.data));
  }

  Future<List<StudyMaterial>> getMyMaterials() async {
    final r = await _dio.get('/student-portal/me/materials');
    return ((r.data['items'] as List?) ?? []).map((e) => StudyMaterial.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<PortalProfile> updateMyProfile(Map<String, dynamic> fields) async {
    final r = await _dio.patch('/student-portal/me', data: fields);
    return PortalProfile.fromJson(Map<String, dynamic>.from(r.data['student'] ?? {}));
  }

  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.put('/student-portal/me/password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<String> uploadMyPhoto(Uint8List bytes, String fileName) async {
    final lower = fileName.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
    final dataUri = 'data:$mime;base64,${base64Encode(bytes)}';
    final r = await _dio.post(
      '/student-portal/me/upload-photo',
      data: {
        'dataUri': dataUri,
        'fileName': fileName,
      },
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
      ),
    );
    return (r.data['photoUrl'] ?? '').toString();
  }

  Future<({bool enabled, DateTime? until})> getProfileEditWindow() async {
    final r = await _dio.get('/student-portal/edit-window');
    final u = r.data['until'] != null ? DateTime.tryParse(r.data['until'].toString()) : null;
    return (enabled: r.data['enabled'] == true, until: u);
  }

  Future<({bool enabled, DateTime? until})> setProfileEditWindow({required bool enabled, int? days}) async {
    final r = await _dio.put('/student-portal/edit-window', data: {
      'enabled': enabled,
      'days': ?days,
    });
    final u = r.data['until'] != null ? DateTime.tryParse(r.data['until'].toString()) : null;
    return (enabled: r.data['enabled'] == true, until: u);
  }
}

/// Auto-loading portal data for the current student.
final studentPortalProvider = FutureProvider.autoDispose<StudentPortalData>((ref) {
  return ref.watch(studentPortalRepositoryProvider).getMyPortal();
});

/// The student's own class timetable for the upcoming class days.
final studentTimetableProvider = FutureProvider.autoDispose<StudentTimetable>((ref) {
  return ref.watch(studentPortalRepositoryProvider).getMyTimetable();
});

final studentMaterialsProvider = FutureProvider.autoDispose<List<StudyMaterial>>((ref) {
  return ref.watch(studentPortalRepositoryProvider).getMyMaterials();
});
