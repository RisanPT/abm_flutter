class TeacherScheduleEntry {
  const TeacherScheduleEntry({
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.className,
    required this.subject,
    this.room = '',
  });

  final String day;
  final String startTime;
  final String endTime;
  final String className;
  final String subject;
  final String room;

  factory TeacherScheduleEntry.fromJson(Map<String, dynamic> json) {
    return TeacherScheduleEntry(
      day: json['day'] as String? ?? '',
      startTime: json['startTime'] as String? ?? '',
      endTime: json['endTime'] as String? ?? '',
      className: json['className'] as String? ?? '',
      subject: json['subject'] as String? ?? '',
      room: json['room'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'day': day,
        'startTime': startTime,
        'endTime': endTime,
        'className': className,
        'subject': subject,
        'room': room,
      };
}

class TeacherModel {
  const TeacherModel({
    required this.id,
    required this.employeeId,
    required this.fullName,
    required this.title,
    required this.phone,
    required this.email,
    required this.specialty,
    required this.joinedDate,
    required this.monthlySalary,
    required this.subjects,
    required this.classes,
    required this.schedule,
    this.photoUrl,
    this.isActive = true,
    this.password,
    this.instituteId,
    this.whatsappNumber,
    this.nationality = 'India',
    this.motherTongue,
    this.qualificationIslamic,
    this.qualificationAcademics,
    this.shift = const [],
    this.teacherType = 'Teacher',
  });

  final String id;
  final String employeeId;
  final String fullName;
  final String title;
  final String phone;
  final String email;
  final String specialty;
  final DateTime joinedDate;
  final double monthlySalary;
  final List<String> subjects;
  final List<String> classes;
  final List<TeacherScheduleEntry> schedule;
  final String? photoUrl;
  final bool isActive;
  final String? password;
  final String? instituteId;
  final String? whatsappNumber;
  final String nationality;
  final String? motherTongue;
  final String? qualificationIslamic;
  final String? qualificationAcademics;
  final List<String> shift;
  final String teacherType;

  factory TeacherModel.fromJson(Map<String, dynamic> json) {
    return TeacherModel(
      id: json['_id'] as String? ?? '',
      employeeId: json['employeeId'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      title: json['title'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      email: json['email'] as String? ?? '',
      specialty: json['specialty'] as String? ?? '',
      joinedDate: DateTime.tryParse(json['joinedDate'] as String? ?? '') ??
          DateTime.now(),
      monthlySalary: (json['monthlySalary'] as num?)?.toDouble() ?? 0,
      subjects: (json['subjects'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      classes: (json['classes'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      schedule: (json['schedule'] as List<dynamic>? ?? const [])
          .map((item) =>
              TeacherScheduleEntry.fromJson(item as Map<String, dynamic>))
          .toList(),
      photoUrl: json['photoUrl'] as String?,
      isActive: json['isActive'] as bool? ?? true,
      instituteId: json['instituteId'] as String?,
      whatsappNumber: json['whatsappNumber'] as String?,
      nationality: json['nationality'] as String? ?? 'India',
      motherTongue: json['motherTongue'] as String?,
      qualificationIslamic: json['qualificationIslamic'] as String?,
      qualificationAcademics: json['qualificationAcademics'] as String?,
      shift: (json['shift'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
      teacherType: json['teacherType'] as String? ?? 'Teacher',
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'employeeId': employeeId,
        'fullName': fullName,
        'title': title,
        'phone': phone,
        'email': email,
        'specialty': specialty,
        'joinedDate': joinedDate.toIso8601String(),
        'monthlySalary': monthlySalary,
        'subjects': subjects,
        'classes': classes,
        'schedule': schedule.map((entry) => entry.toJson()).toList(),
        'photoUrl': photoUrl,
        'isActive': isActive,
        if (password != null) 'password': password,
        if (instituteId != null) 'instituteId': instituteId,
        'whatsappNumber': whatsappNumber,
        'nationality': nationality,
        'motherTongue': motherTongue,
        'qualificationIslamic': qualificationIslamic,
        'qualificationAcademics': qualificationAcademics,
        'shift': shift,
        'teacherType': teacherType,
      };

  bool get isHeadMaster => teacherType == 'Head Master' || title.toLowerCase().contains('head master');
  bool get isNonTeachingStaff => teacherType == 'Non-Teaching Staff';

  bool get hasShift1 => shift.any((s) {
        final clean = s.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        return clean == 'shift1' || clean == 's1';
      });

  bool get hasShift2 => shift.any((s) {
        final clean = s.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        return clean == 'shift2' || clean == 's2';
      });

  bool get isDualShift => (hasShift1 && hasShift2) || shift.length > 1;

  String get shiftDisplayLabel {
    if (isDualShift) return 'Shift 1 + Shift 2';
    if (hasShift1) return 'Shift 1';
    if (hasShift2) return 'Shift 2';
    if (shift.isNotEmpty) {
      return shift.map((s) => s.replaceAll('-', ' ')).join(', ');
    }
    return 'No Shift';
  }
}
