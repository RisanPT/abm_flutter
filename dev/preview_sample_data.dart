// PREVIEW-ONLY sample data. NOT part of the shipped app.
//
// Clearly-invented sample records used to populate the main screens during the
// redesign. Includes deliberate hard cases: long names, Arabic names, no photo,
// large amounts, a big class, varied status — so layouts are stress-tested.
// More will be added screen-by-screen as the redesign progresses.

/// Students for the directory / list screens. `_id`, `studentId`, `grade`,
/// `dateOfBirth`, `gender` ('Male'/'Female'), `parentContact`, `address`,
/// `enrollmentDate` are required by StudentModel; the rest have defaults.
final List<Map<String, dynamic>> kSampleStudents = [
  _student('stu_demo_01', 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari', 'ABM-1001',
      'Hifz 1', '2014-03-11', 'Male', 'Yusuf al-Ansari', '+91 90000 10001',
      attendance: 96.4, shift: 'Morning'),
  _student('stu_demo_02', 'عائشة بنت إبراهيم', 'ABM-1002', 'Nazirah 2',
      '2015-07-02', 'Female', 'Ibrahim Saleh', '+91 90000 10002',
      attendance: 88.0, shift: 'Morning', photo: null),
  _student('stu_demo_03', 'Bilal Khan', 'ABM-1003', 'Hifz 1', '2013-12-19',
      'Male', 'Imran Khan', '+91 90000 10003', attendance: 72.5, shift: 'Evening'),
  _student('stu_demo_04', 'Fatima Zahra Siddiqui', 'ABM-1004', 'Nazirah 1',
      '2016-01-23', 'Female', 'Ahmed Siddiqui', '+91 90000 10004',
      attendance: 99.1, shift: 'Morning'),
  _student('stu_demo_05', 'Yusuf Adeyemi Olatunji-Abdallah', 'ABM-1005',
      'Hifz 2', '2012-09-05', 'Male', 'Adeyemi Olatunji', '+91 90000 10005',
      attendance: 64.0, shift: 'Evening', transport: true),
  _student('stu_demo_06', 'Maryam Noor', 'ABM-1006', 'Nazirah 2', '2015-05-14',
      'Female', 'Noor Hassan', '+91 90000 10006', attendance: 91.2),
  _student('stu_demo_07', 'Ismail Haq', 'ABM-1007', 'Hifz 1', '2014-11-30',
      'Male', 'Abdul Haq', '+91 90000 10007', attendance: 83.7, shift: 'Morning'),
  _student('stu_demo_08', 'Khadijah Suleiman', 'ABM-1008', 'Nazirah 1',
      '2016-08-08', 'Female', 'Suleiman Bakr', '+91 90000 10008',
      attendance: 100.0, shift: 'Morning'),
  _student('stu_demo_09', 'Harun ar-Rashid', 'ABM-1009', 'Hifz 2', '2012-02-17',
      'Male', 'Rashid Ali', '+91 90000 10009', attendance: 55.3, shift: 'Evening'),
  _student('stu_demo_10', 'Zaynab Iqbal', 'ABM-1010', 'Nazirah 2', '2015-10-21',
      'Female', 'Iqbal Ahmed', '+91 90000 10010', attendance: 78.9),
  _student('stu_demo_11', 'Umar Faruq', 'ABM-1011', 'Hifz 1', '2014-06-06',
      'Male', 'Faruq Dawud', '+91 90000 10011', attendance: 94.0, shift: 'Morning'),
  _student('stu_demo_12', 'Safiyyah Rahman', 'ABM-1012', 'Nazirah 1',
      '2016-04-02', 'Female', 'Rahman Gul', '+91 90000 10012',
      attendance: 86.5, shift: 'Evening'),
];

Map<String, dynamic> _student(
  String id,
  String fullName,
  String studentId,
  String grade,
  String dob,
  String gender,
  String guardian,
  String contact, {
  double attendance = 90,
  String shift = 'Morning',
  bool transport = false,
  String? photo,
}) =>
    <String, dynamic>{
      '_id': id,
      'fullName': fullName,
      'studentId': studentId,
      'grade': grade,
      'dateOfBirth': '${dob}T00:00:00.000Z',
      'gender': gender,
      'guardianName': guardian,
      'parentContact': contact,
      'address': 'Demo Street, Demo City',
      'enrollmentDate': '2024-06-01T00:00:00.000Z',
      'attendancePercentage': attendance,
      'isActive': true,
      'photoUrl': photo,
      // The app's shift vocabulary is Shift-1 / Shift-2; map the human labels
      // the sample rows use so attendance (which filters by shift) matches.
      'shift': shift == 'Evening'
          ? 'Shift-2'
          : (shift == 'Morning' ? 'Shift-1' : shift),
      'needsTransportation': transport,
      'instituteId': 'inst_demo',
    };

/// A paged envelope ({data,total,page,totalPages,hasMore}) for the directory's
/// infinite scroll; a bare array for the non-paged list call.
Map<String, dynamic> sampleStudentsPaged() => {
      'data': kSampleStudents,
      'total': kSampleStudents.length,
      'page': 1,
      'totalPages': 1,
      'hasMore': false,
    };

/// Today's classes for the Teacher "My Classes" screen (GET /teacher/schedule →
/// { classes: [...] }). Some already marked, some not.
Map<String, dynamic> sampleTeacherSchedule() {
  const date = '2026-12-23T00:00:00.000Z';
  return {
    'classes': [
      {'id': 'cls_1', 'date': date, 'shift': 'Morning', 'classroomName': 'Hifz 1', 'period': 1, 'subjectName': 'Hifz', 'startTime': '08:00', 'endTime': '08:45', 'room': 'A1', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
      {'id': 'cls_2', 'date': date, 'shift': 'Morning', 'classroomName': 'Nazirah 2', 'period': 2, 'subjectName': 'Nazirah', 'startTime': '08:45', 'endTime': '09:30', 'room': 'A2', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': true},
      {'id': 'cls_3', 'date': date, 'shift': 'Morning', 'classroomName': 'Hifz 2', 'period': 3, 'subjectName': 'Tajweed', 'startTime': '09:45', 'endTime': '10:30', 'room': 'B1', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
      {'id': 'cls_4', 'date': date, 'shift': 'Morning', 'classroomName': 'Nazirah 1', 'period': 4, 'subjectName': 'Duʿāʾ & Adab', 'startTime': '10:30', 'endTime': '11:15', 'room': 'B2', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
    ],
  };
}

/// Admin dashboard stats (GET /dashboard → DashboardStats). All fields default,
/// so a partial object is fine.
Map<String, dynamic> sampleDashboard() => {
      'totalStudents': 418,
      'presentToday': 372,
      'markedToday': 390,
      'attendanceRate': 95,
      'feeCollectedThisMonth': 284500.0,
      'feeCollectedLastMonth': 261000.0,
      'feeCollectedTrend': 'up',
      'upcomingEvents': 3,
      'monthlyFinanceData': [
        {'month': 'Jul', 'revenue': 238000.0},
        {'month': 'Aug', 'revenue': 251000.0},
        {'month': 'Sep', 'revenue': 243000.0},
        {'month': 'Oct', 'revenue': 269000.0},
        {'month': 'Nov', 'revenue': 261000.0},
        {'month': 'Dec', 'revenue': 284500.0},
      ],
      'recentActivities': [
        {'type': 'attendance', 'title': 'Morning attendance marked', 'subtitle': 'Hifz 1 • 28/30 present', 'time': '2026-12-23T08:50:00.000Z'},
        {'type': 'fee', 'title': 'Fee received', 'subtitle': 'Umar Faruq • SAR 2,500', 'time': '2026-12-23T08:20:00.000Z'},
        {'type': 'admission', 'title': 'New admission', 'subtitle': 'Safiyyah Rahman • Nazirah 1', 'time': '2026-12-22T16:10:00.000Z'},
      ],
      'segmentData': {
        'Tuition': {'income': 210000.0, 'expense': 0.0},
        'Transport': {'income': 42000.0, 'expense': 18000.0},
        'Salaries': {'income': 0.0, 'expense': 96000.0},
      },
    };

/// Institutes (GET /institutes). `_id`, `name`, `location` required.
List<Map<String, dynamic>> sampleInstitutes() => [
      {'_id': 'inst_demo', 'name': 'Anas Bin Malik Centre (Demo)', 'location': 'Demo City', 'iconName': 'school'},
      {'_id': 'inst_demo_2', 'name': 'Al-Falah Branch (Demo)', 'location': 'Demo Town', 'iconName': 'school'},
    ];

/// Classrooms (GET /classrooms → bare array of ClassroomModel). `_id`, `name`
/// required; the rest default.
List<Map<String, dynamic>> sampleClassrooms() => [
      {'_id': 'cls_hifz1', 'name': 'Hifz 1', 'shift': 'Shift-1', 'classTeacherName': 'Ustadh Ibrahim', 'subjects': ['Hifz', 'Tajweed']},
      {'_id': 'cls_hifz2', 'name': 'Hifz 2', 'shift': 'Shift-1', 'classTeacherName': 'Ustadh Yusuf', 'subjects': ['Hifz', 'Tajweed']},
      {'_id': 'cls_naz1', 'name': 'Nazirah 1', 'shift': 'Shift-1', 'classTeacherName': 'Ustadha Maryam', 'subjects': ['Nazirah', 'Duʿāʾ']},
      {'_id': 'cls_naz2', 'name': 'Nazirah 2', 'shift': 'Shift-2', 'classTeacherName': 'Ustadha Khadijah', 'subjects': ['Nazirah', 'Adab']},
    ];

/// Inbox feed (GET /notifications/me → { items:[...], unreadCount }).
Map<String, dynamic> sampleNotifications() => {
      'unreadCount': 3,
      'items': [
        {'_id': 'n1', 'title': 'Winter timings from Monday', 'body': 'Morning classes will begin at 8:00 AM from Monday onwards, inshaAllah. Please ensure students arrive on time.', 'type': 'Announcement', 'priority': 'Important', 'read': false, 'postedByName': 'Office', 'postedByRole': 'Head Master', 'createdAt': '2026-12-23T07:30:00.000Z'},
        {'_id': 'n2', 'title': 'Parent-teacher meeting', 'body': 'The term parent-teacher meeting is scheduled for Saturday after Zuhr. Kindly confirm your attendance.', 'type': 'Event', 'priority': 'Normal', 'read': false, 'postedByName': 'Office', 'postedByRole': 'Principal', 'createdAt': '2026-12-22T11:00:00.000Z'},
        {'_id': 'n3', 'title': 'Hifz assessment results', 'body': 'This week\u2019s Hifz assessment results have been published. You can view them in the results section.', 'type': 'Announcement', 'priority': 'Normal', 'read': false, 'postedByName': 'Ustadh Ibrahim', 'postedByRole': 'Teacher', 'createdAt': '2026-12-21T14:20:00.000Z'},
        {'_id': 'n4', 'title': 'Fee reminder', 'body': 'A gentle reminder that December fees are due by the 28th. JazakumAllahu khayran.', 'type': 'Announcement', 'priority': 'Normal', 'read': true, 'postedByName': 'Accounts', 'postedByRole': 'Treasurer', 'createdAt': '2026-12-20T09:00:00.000Z'},
        {'_id': 'n5', 'title': 'Eid holiday notice', 'body': 'The madrasa will remain closed for the holiday as per the announced calendar.', 'type': 'Announcement', 'priority': 'Normal', 'read': true, 'postedByName': 'Office', 'postedByRole': 'Head Master', 'createdAt': '2026-12-18T10:00:00.000Z'},
      ],
    };

// ── Attendance marking ────────────────────────────────────────────────────────
// "Today" in institute (Saudi, UTC+3) time, as a UTC-midnight ISO string, so the
// attendance screen's date-locked "today" always matches a scheduled entry.
String _instituteTodayIso() {
  final n = DateTime.now().toUtc().add(const Duration(hours: 3));
  return DateTime.utc(n.year, n.month, n.day).toIso8601String();
}

/// GET /timetable → TimetableData. Classes scheduled for *today* so the
/// attendance marking list has something to show.
Map<String, dynamic> sampleTimetable() {
  final iso = _instituteTodayIso();
  Map<String, dynamic> entry(String id, String cls, String shift, int period,
          String subject, String tId, String tName, String start, String end) =>
      {
        'id': id,
        'teacherId': tId,
        'teacherName': tName,
        'classroomName': cls,
        'subjectName': subject,
        'date': iso,
        'startTime': start,
        'endTime': end,
        'room': 'A$period',
        'period': period,
        'shift': shift,
      };
  return {
    'classes': ['Hifz 1', 'Hifz 2', 'Nazirah 1', 'Nazirah 2'],
    'teachers': [
      {'id': 't1', 'fullName': 'Ustadh Ibrahim', 'title': 'Hifz Teacher'},
      {'id': 't2', 'fullName': 'Ustadh Yusuf', 'title': 'Tajweed Teacher'},
      {'id': 't3', 'fullName': 'Ustadha Maryam', 'title': 'Nazirah Teacher'},
    ],
    'schedule': [
      entry('tt1', 'Hifz 1', 'Shift-1', 1, 'Hifz', 't1', 'Ustadh Ibrahim', '08:00', '08:45'),
      entry('tt2', 'Hifz 2', 'Shift-1', 1, 'Hifz', 't2', 'Ustadh Yusuf', '08:00', '08:45'),
      entry('tt3', 'Nazirah 1', 'Shift-1', 1, 'Nazirah', 't3', 'Ustadha Maryam', '08:00', '08:45'),
      entry('tt4', 'Nazirah 2', 'Shift-2', 1, 'Nazirah', 't3', 'Ustadha Maryam', '14:00', '14:45'),
    ],
    'allClassrooms': [
      {'_id': 'cls_hifz1', 'name': 'Hifz 1', 'subjects': ['Hifz']},
      {'_id': 'cls_hifz2', 'name': 'Hifz 2', 'subjects': ['Hifz']},
      {'_id': 'cls_naz1', 'name': 'Nazirah 1', 'subjects': ['Nazirah']},
      {'_id': 'cls_naz2', 'name': 'Nazirah 2', 'subjects': ['Nazirah']},
    ],
  };
}

/// GET /timetable/scheduled-dates → { dates: [...] }.
Map<String, dynamic> sampleScheduledDates() => {
      'dates': [_instituteTodayIso()],
    };

/// GET /attendance → bare array of AttendanceModel. A few already-marked rows
/// (varied status) for Shift-1 students; everyone else renders as unmarked.
List<Map<String, dynamic>> sampleAttendance() {
  final iso = _instituteTodayIso();
  Map<String, dynamic> rec(
          String studentId, String name, String adm, String status) =>
      {
        '_id': 'att_$studentId',
        'studentId': studentId,
        'studentName': name,
        'admissionNumber': adm,
        'date': iso,
        'status': status,
        'markedBy': 'Admin',
      };
  return [
    rec('stu_demo_01', 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari', 'ABM-1001',
        'Present'),
    rec('stu_demo_07', 'Ismail Haq', 'ABM-1007', 'Late'),
    rec('stu_demo_08', 'Khadijah Suleiman', 'ABM-1008', 'Absent'),
    rec('stu_demo_11', 'Umar Faruq', 'ABM-1011', 'Late'),
  ];
}

// ── Parent portal ─────────────────────────────────────────────────────────────

/// GET /parent-portal/overview → ParentOverview. Two children so the child
/// switcher shows; one with fees due, one cleared.
Map<String, dynamic> sampleParentOverview() => {
      'parentUsername': 'Yusuf al-Ansari',
      'familyKey': 'fam_demo',
      'children': [
        {
          'studentId': 'stu_demo_01',
          'fullName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
          'admissionNumber': 'ABM-1001',
          'grade': 'Hifz 1',
          'shift': 'Shift-1',
          'gender': 'Male',
          'bloodGroup': 'B+',
          'guardianName': 'Yusuf al-Ansari',
          'parentContact': '+966 50 123 4567',
          'photoUrl': null,
          'attendance': {'present': 92, 'absent': 4, 'late': 2, 'percentage': 94},
          'financials': {'arrears': 450, 'currentDue': 300, 'balance': 750, 'advanceBalance': 0},
          'lastHifz': {'sabaqSurah': 'Al-Baqarah', 'sabaqFrom': '1', 'sabaqTo': '5'},
          'activeHomeworkCount': 2,
          'pendingLeaveCount': 0,
        },
        {
          'studentId': 'stu_demo_02',
          'fullName': 'عائشة بنت إبراهيم',
          'admissionNumber': 'ABM-1002',
          'grade': 'Nazirah 2',
          'shift': 'Shift-1',
          'gender': 'Female',
          'bloodGroup': 'O+',
          'guardianName': 'Ibrahim Saleh',
          'parentContact': '+966 50 765 4321',
          'photoUrl': null,
          'attendance': {'present': 98, 'absent': 1, 'late': 1, 'percentage': 98},
          'financials': {'arrears': 0, 'currentDue': 0, 'balance': 0, 'advanceBalance': 150},
          'lastHifz': null,
          'activeHomeworkCount': 0,
          'pendingLeaveCount': 1,
        },
      ],
    };

/// GET `/parent-portal/child/<id>` → ParentChildDetails. Rich enough to render the
/// home snippets (recent Hifz + active homework).
Map<String, dynamic> sampleParentChildDetails(String studentId) {
  final isFirst = studentId == 'stu_demo_01';
  return {
    'profile': {
      'fullName': isFirst
          ? 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari'
          : 'عائشة بنت إبراهيم',
      'admissionNumber': isFirst ? 'ABM-1001' : 'ABM-1002',
      'grade': isFirst ? 'Hifz 1' : 'Nazirah 2',
      'shift': 'Shift-1',
      'gender': isFirst ? 'Male' : 'Female',
      'bloodGroup': isFirst ? 'B+' : 'O+',
      'guardianName': isFirst ? 'Yusuf al-Ansari' : 'Ibrahim Saleh',
      'parentContact': isFirst ? '+966 50 123 4567' : '+966 50 765 4321',
    },
    'attendanceSummary': {
      'total': isFirst ? 98 : 100,
      'present': isFirst ? 92 : 98,
      'absent': isFirst ? 4 : 1,
      'percentage': isFirst ? 94 : 98,
    },
    'recentAttendance': [
      {'date': _instituteTodayIso(), 'status': 'Present'},
      {'date': '2026-12-22T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-21T00:00:00.000Z', 'status': 'Late'},
    ],
    'feesSummary': {
      'totalDue': isFirst ? 3600 : 3600,
      'totalPaid': isFirst ? 2850 : 3750,
      'balance': isFirst ? 750 : 0,
      'arrears': isFirst ? 450 : 0,
      'currentDue': isFirst ? 300 : 0,
      'advanceBalance': isFirst ? 0 : 150,
    },
    'fees': const [],
    'reports': const [],
    'hifz': {
      'records': isFirst
          ? [
              {
                'id': 'hifz1',
                'date': _instituteTodayIso(),
                'sabaqSurah': 'Al-Baqarah',
                'sabaqFrom': '1',
                'sabaqTo': '5',
                'quality': 'Excellent',
                'notes': 'MashaAllah, fluent recitation with good tajweed.',
              },
            ]
          : const [],
    },
    'homework': isFirst
        ? [
            {
              'id': 'hw1',
              'subject': 'Tajweed',
              'title': 'Practice Qalqalah letters',
              'dueDate': '2026-12-26T00:00:00.000Z',
              'completed': false,
            },
            {
              'id': 'hw2',
              'subject': 'Hifz',
              'title': 'Revise Surah Al-Fatihah',
              'dueDate': '2026-12-25T00:00:00.000Z',
              'completed': true,
            },
          ]
        : const [],
    'timetable': const [],
    'leaves': const [],
  };
}

/// GET `/accounts/parent/child/<id>/ledger` → FeeLedger.
Map<String, dynamic> sampleParentLedger(String studentId) {
  final isFirst = studentId == 'stu_demo_01';
  return {
    'arrears': isFirst ? 450 : 0,
    'currentDue': isFirst ? 300 : 0,
    'advanceBalance': isFirst ? 0 : 150,
    'totalOutstanding': isFirst ? 750 : 0,
    'months': [
      {'monthLabel': 'Oct 2026', 'totalDue': 600, 'totalPaid': 600, 'balance': 0, 'status': 'Paid', 'isPast': true, 'receiptNumber': 'RCPT-1021'},
      {'monthLabel': 'Nov 2026', 'totalDue': 600, 'totalPaid': isFirst ? 150 : 600, 'balance': isFirst ? 450 : 0, 'status': isFirst ? 'Partial' : 'Paid', 'isPast': true},
      {'monthLabel': 'Dec 2026', 'totalDue': 600, 'totalPaid': isFirst ? 300 : 600, 'balance': isFirst ? 300 : 0, 'status': isFirst ? 'Pending' : 'Paid', 'isCurrent': true},
    ],
  };
}

/// GET `/student-portal/me` → StudentPortalData (student portal home).
/// Preview-only; mirrors the stu_demo_01 child shown in the parent portal.
Map<String, dynamic> sampleStudentPortal() => {
  'student': {
    'fullName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
    'admissionNumber': 'ABM-1001',
    'grade': 'Hifz 1',
    'shift': 'Shift-1',
    'gender': 'Male',
    'guardianName': 'Yusuf al-Ansari',
    'parentContact': '+966 50 123 4567',
    'fatherWhatsapp': '+966 50 123 4567',
    'bloodGroup': 'B+',
    'dateOfBirth': '2013-04-12',
    'admissionDate': '2024-06-01',
    'address': 'Al Olaya, Riyadh',
    'country': 'Saudi Arabia',
    'state': 'Riyadh',
    'photoUrl': null,
  },
  'attendanceSummary': {'total': 96, 'present': 90, 'absent': 6, 'percentage': 94},
  'recentAttendance': [
    {'date': '2026-12-23', 'status': 'Present'},
    {'date': '2026-12-22', 'status': 'Present'},
    {'date': '2026-12-21', 'status': 'Absent'},
    {'date': '2026-12-20', 'status': 'Present'},
    {'date': '2026-12-18', 'status': 'Present'},
  ],
  'feesSummary': {
    'totalDue': 1800,
    'totalPaid': 1050,
    'balance': 750,
    'advanceBalance': 0,
    'arrears': 450,
    'currentDue': 300,
  },
  'fees': [
    {'monthLabel': 'Oct 2026', 'totalDue': 600, 'totalPaid': 600, 'status': 'Paid'},
    {'monthLabel': 'Nov 2026', 'totalDue': 600, 'totalPaid': 150, 'status': 'Partial'},
    {'monthLabel': 'Dec 2026', 'totalDue': 600, 'totalPaid': 300, 'status': 'Pending'},
  ],
  'reports': [
    {
      'academicYear': '2026-2027',
      'term': 'Term 1',
      'remarks': 'Excellent progress in memorization. Keep steady revision.',
      'attendanceRate': 94,
      'grades': [
        {'subject': 'Hifz', 'mark': 92, 'grade': 'A+'},
        {'subject': 'Tajweed', 'mark': 88, 'grade': 'A'},
        {'subject': 'Arabic', 'mark': 80, 'grade': 'B+'},
        {'subject': 'Fiqh', 'mark': 85, 'grade': 'A'},
      ],
    },
  ],
};

/// GET `/student-portal/me/timetable` → StudentTimetable.
Map<String, dynamic> sampleStudentTimetable() => {
  'grade': 'Hifz 1',
  'days': [
    {
      'date': '2026-12-24',
      'weekday': 'Thursday',
      'shift': 'Shift-1',
      'isToday': true,
      'periods': [
        {'period': 1, 'subjectName': 'Hifz — New Sabaq', 'teacherName': 'Ustadh Bilal', 'startTime': '08:00', 'endTime': '09:00', 'shift': 'Shift-1'},
        {'period': 2, 'subjectName': 'Tajweed', 'teacherName': 'Ustadh Hamza', 'startTime': '09:10', 'endTime': '10:10', 'shift': 'Shift-1'},
        {'period': 3, 'subjectName': 'Revision (Manzil)', 'teacherName': 'Ustadh Bilal', 'startTime': '10:30', 'endTime': '11:30', 'shift': 'Shift-1'},
      ],
    },
    {
      'date': '2026-12-27',
      'weekday': 'Sunday',
      'shift': 'Shift-1',
      'isToday': false,
      'periods': [
        {'period': 1, 'subjectName': 'Hifz — New Sabaq', 'teacherName': 'Ustadh Bilal', 'startTime': '08:00', 'endTime': '09:00', 'shift': 'Shift-1'},
        {'period': 2, 'subjectName': 'Arabic', 'teacherName': 'Ustadh Idris', 'startTime': '09:10', 'endTime': '10:10', 'shift': 'Shift-1'},
      ],
    },
  ],
};

/// GET `/student-portal/me/materials` → { items: [StudyMaterial] }.
Map<String, dynamic> sampleStudentMaterials() => {
  'items': [
    {'title': 'Tajweed Rules — Noon Sakinah', 'subject': 'Tajweed', 'description': 'Reference notes for the four rules.', 'url': 'https://example.org/tajweed.pdf', 'grade': 'Hifz 1', 'resourceType': 'PDF', 'createdAt': '2026-12-15'},
    {'title': 'Surah Al-Baqarah 1-20 Recitation', 'subject': 'Hifz', 'description': 'Audio for daily revision.', 'url': 'https://example.org/recite.mp3', 'grade': 'Hifz 1', 'resourceType': 'Audio', 'createdAt': '2026-12-10'},
    {'title': 'Arabic Alphabet Workbook', 'subject': 'Arabic', 'description': 'Practice sheets.', 'url': 'https://drive.google.com/file/abc', 'grade': 'all', 'resourceType': 'Drive', 'createdAt': '2026-12-05'},
  ],
};
