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
  const date = '2026-12-24T00:00:00.000Z'; // today (Thursday)
  return {
    'classes': [
      {'id': 'cls_1', 'date': date, 'shift': 'Shift-1', 'classroomName': 'Hifz 1', 'period': 1, 'subjectName': 'Hifz — New Sabaq', 'startTime': '07:30', 'endTime': '08:15', 'room': 'Room 2', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
      {'id': 'cls_2', 'date': date, 'shift': 'Shift-1', 'classroomName': 'Nazirah 2', 'period': 2, 'subjectName': 'Tajweed', 'startTime': '08:20', 'endTime': '09:05', 'room': 'Room 2', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
      {'id': 'cls_3', 'date': date, 'shift': 'Shift-2', 'classroomName': 'Hifz 2', 'period': 1, 'subjectName': 'Hifz — Revision', 'startTime': '13:30', 'endTime': '14:15', 'room': 'Room 5', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': true},
      {'id': 'cls_4', 'date': date, 'shift': 'Shift-1', 'classroomName': 'Nazirah 1', 'period': 3, 'subjectName': 'Duʿāʾ & Adab', 'startTime': '09:10', 'endTime': '09:55', 'room': 'Room 2', 'status': 'Published', 'attendanceEnabled': true, 'alreadyMarked': false},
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

// ── Phase-4 teacher screens (preview-only) ─────────────────────────────────────
// Each helper below mirrors exactly one screen's model `fromJson`, so the screen
// parses the fixture without error. Ids/names reuse kSampleStudents where a
// record refers to a student. Dates sit around 2026-12 (today = 2026-12-24).

// ── Homework ───────────────────────────────────────────────────────────────────
/// GET /homework → bare list (legacy provider) / envelope (paged provider).
/// Mirrors Homework.fromJson. A spread of classes, one with an attachment, one
/// already completed.
List<Map<String, dynamic>> sampleHomework() => [
      {
        'id': 'hw_01',
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'subject': 'Hifz',
        'title': 'Memorise Surah Al-Baqarah, ayaat 1\u20135',
        'description':
            'Revise the first five ayaat with correct tajweed and recite to a parent before Sunday\u2019s class.',
        'dueDate': '2026-12-27T00:00:00.000Z',
        'attachmentUrl': '',
        'assignedByName': 'Ustadh Ibrahim',
        'assignedBy': 't1',
        'createdAt': '2026-12-23T07:30:00.000Z',
        'completedCount': 12,
        'completed': false,
      },
      {
        'id': 'hw_02',
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'subject': 'Tajweed',
        'title': 'Qalqalah letters worksheet',
        'description':
            'Complete the attached worksheet on the five qalqalah letters and bring it to class.',
        'dueDate': '2026-12-26T00:00:00.000Z',
        'attachmentUrl': 'https://example.org/qalqalah-worksheet.pdf',
        'assignedByName': 'Ustadh Yusuf',
        'assignedBy': 't2',
        'createdAt': '2026-12-22T09:10:00.000Z',
        'completedCount': 5,
        'completed': false,
      },
      {
        'id': 'hw_03',
        'classroom': 'Nazirah 2',
        'shift': 'Shift-1',
        'subject': 'Nazirah',
        'title': 'Read Surah Al-Mulk',
        'description':
            'Practise reading Surah Al-Mulk fluently for the weekly reading circle.',
        'dueDate': '2026-12-28T00:00:00.000Z',
        'attachmentUrl': '',
        'assignedByName': 'Ustadha Khadijah',
        'assignedBy': 't4',
        'createdAt': '2026-12-21T12:00:00.000Z',
        'completedCount': 9,
        'completed': true,
      },
      {
        'id': 'hw_04',
        'classroom': 'Hifz 2',
        'shift': 'Shift-1',
        'subject': 'Arabic',
        'title': 'Write 10 sentences using this week\u2019s vocabulary',
        'description':
            'Use each of the ten new words at least once. Neat handwriting counts towards the mark.',
        'dueDate': '2026-12-29T00:00:00.000Z',
        'attachmentUrl': '',
        'assignedByName': 'Ustadha Maryam',
        'assignedBy': 't3',
        'createdAt': '2026-12-20T10:30:00.000Z',
        'completedCount': 3,
        'completed': false,
      },
    ];

/// Paged envelope ({data,total,page,totalPages,hasMore}) for homeworkPageProvider.
Map<String, dynamic> sampleHomeworkPaged() {
  final data = sampleHomework();
  return {
    'data': data,
    'total': data.length,
    'page': 1,
    'totalPages': 1,
    'hasMore': false,
  };
}

// ── Hifz ─────────────────────────────────────────────────────────────────────
/// One HifzRecord map (mirrors HifzRecord.fromJson).
Map<String, dynamic> _hifzRecord(
  String id,
  String studentId,
  String classroom,
  String date, {
  String sabaqSurah = '',
  String sabaqFrom = '',
  String sabaqTo = '',
  int sabaqLines = 0,
  String murajaSurah = '',
  String murajaFrom = '',
  String murajaTo = '',
  String murajaQuality = '',
  String sabqi = '',
  String manzil = '',
  String quality = '',
  String notes = '',
  String loggedByName = 'Ustadh Ibrahim',
}) =>
    {
      'id': id,
      'studentId': studentId,
      'classroom': classroom,
      'date': date,
      'sabaqSurah': sabaqSurah,
      'sabaqFrom': sabaqFrom,
      'sabaqTo': sabaqTo,
      'sabaqLines': sabaqLines,
      'murajaSurah': murajaSurah,
      'murajaFrom': murajaFrom,
      'murajaTo': murajaTo,
      'murajaQuality': murajaQuality,
      'sabqi': sabqi,
      'manzil': manzil,
      'quality': quality,
      'notes': notes,
      'loggedByName': loggedByName,
    };

/// GET /hifz/me and `/hifz/student/<id>` -> HifzHistory { records, summary }.
/// Mirrors the demo student (stu_demo_01) shown elsewhere.
Map<String, dynamic> sampleHifzHistory() {
  final records = [
    _hifzRecord('hz_01', 'stu_demo_01', 'Hifz 1', '2026-12-24T00:00:00.000Z',
        sabaqSurah: 'Al-Baqarah', sabaqFrom: '21', sabaqTo: '30', sabaqLines: 10,
        murajaSurah: 'Al-Baqarah', murajaFrom: '1', murajaTo: '20',
        murajaQuality: 'Good', sabqi: 'Al-Baqarah 1\u201320', manzil: 'Al-Fatihah',
        quality: 'Excellent', notes: 'MashaAllah, fluent with good tajweed.'),
    _hifzRecord('hz_02', 'stu_demo_01', 'Hifz 1', '2026-12-23T00:00:00.000Z',
        sabaqSurah: 'Al-Baqarah', sabaqFrom: '11', sabaqTo: '20', sabaqLines: 10,
        murajaSurah: 'Al-Baqarah', murajaFrom: '1', murajaTo: '10',
        murajaQuality: 'Good', quality: 'Good', notes: 'Two small slips, corrected.'),
    _hifzRecord('hz_03', 'stu_demo_01', 'Hifz 1', '2026-12-22T00:00:00.000Z',
        sabaqSurah: 'Al-Baqarah', sabaqFrom: '1', sabaqTo: '10', sabaqLines: 10,
        quality: 'Needs Revision', notes: 'Revise before the next sabaq.'),
  ];
  return {
    'records': records,
    'summary': {'daysLogged': records.length, 'lastEntry': records.first},
  };
}

/// GET /hifz (teacher class-day review) → bare array of HifzRecord. Students are
/// Hifz 1 members of kSampleStudents so they line up with the roster.
List<Map<String, dynamic>> sampleClassHifzToday() => [
      _hifzRecord('hzt_01', 'stu_demo_01', 'Hifz 1', '2026-12-24T00:00:00.000Z',
          sabaqSurah: 'Al-Baqarah', sabaqFrom: '21', sabaqTo: '30', sabaqLines: 10,
          quality: 'Excellent', notes: 'Fluent recitation.'),
      _hifzRecord('hzt_02', 'stu_demo_03', 'Hifz 1', '2026-12-24T00:00:00.000Z',
          sabaqSurah: 'Aal-e-Imran', sabaqFrom: '1', sabaqTo: '8', sabaqLines: 8,
          quality: 'Good', loggedByName: 'Ustadh Yusuf'),
      _hifzRecord('hzt_03', 'stu_demo_07', 'Hifz 1', '2026-12-24T00:00:00.000Z',
          sabaqSurah: 'Al-Baqarah', sabaqFrom: '31', sabaqTo: '40', sabaqLines: 10,
          quality: 'Needs Revision', notes: 'Shaky on the last two lines.'),
    ];

// ── Exams ────────────────────────────────────────────────────────────────────
/// GET /exams → bare list (examsListProvider) / envelope (examsPageProvider).
/// Mirrors Exam.fromJson: one published, one approved-not-published, one draft.
List<Map<String, dynamic>> sampleExams() => [
      {
        'id': 'exam_01',
        'name': 'Term 1 Examination',
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'term': 'Term 1',
        'date': '2026-12-15T00:00:00.000Z',
        'subjects': [
          {'name': 'Hifz', 'maxMarks': 100, 'teacher': 'Ustadh Ibrahim', 'internalEnabled': true},
          {'name': 'Tajweed', 'maxMarks': 50, 'teacher': 'Ustadh Yusuf', 'internalEnabled': true},
          {'name': 'Arabic', 'maxMarks': 50, 'teacher': 'Ustadha Maryam', 'internalEnabled': false},
        ],
        'internalEnabled': true,
        'classInternalEnabled': true,
        'classInternalMax': 2,
        'subjectInternalMax': 3,
        'assignedTeacher': 'Ustadh Ibrahim',
        'createdByName': 'Ustadh Ibrahim',
        'createdAt': '2026-12-01T00:00:00.000Z',
        'classApproved': true,
        'classApprovedBy': 'Ustadh Ibrahim',
        'classApprovedAt': '2026-12-16T00:00:00.000Z',
        'published': true,
        'publishedBy': 'Principal',
        'publishedAt': '2026-12-17T00:00:00.000Z',
      },
      {
        'id': 'exam_02',
        'name': 'Term 1 Examination',
        'classroom': 'Nazirah 2',
        'shift': 'Shift-1',
        'term': 'Term 1',
        'date': '2026-12-15T00:00:00.000Z',
        'subjects': [
          {'name': 'Nazirah', 'maxMarks': 100, 'teacher': 'Ustadha Khadijah', 'internalEnabled': true},
          {'name': 'Du\u02bf\u0101\u02be & Adab', 'maxMarks': 50, 'teacher': 'Ustadha Khadijah', 'internalEnabled': false},
        ],
        'internalEnabled': true,
        'classInternalEnabled': true,
        'classInternalMax': 2,
        'subjectInternalMax': 3,
        'assignedTeacher': 'Ustadha Khadijah',
        'createdByName': 'Ustadha Khadijah',
        'createdAt': '2026-12-01T00:00:00.000Z',
        'classApproved': true,
        'classApprovedBy': 'Ustadha Khadijah',
        'classApprovedAt': '2026-12-16T00:00:00.000Z',
        'published': false,
        'publishedBy': '',
        'publishedAt': null,
      },
      {
        'id': 'exam_03',
        'name': 'Monthly Assessment \u2014 December',
        'classroom': 'Hifz 2',
        'shift': 'Shift-1',
        'term': 'Monthly',
        'date': '2026-12-10T00:00:00.000Z',
        'subjects': [
          {'name': 'Hifz', 'maxMarks': 100, 'teacher': 'Ustadh Yusuf', 'internalEnabled': false},
        ],
        'internalEnabled': false,
        'classInternalEnabled': true,
        'classInternalMax': 0,
        'subjectInternalMax': 0,
        'assignedTeacher': 'Ustadh Yusuf',
        'createdByName': 'Ustadh Yusuf',
        'createdAt': '2026-12-05T00:00:00.000Z',
        'classApproved': false,
        'classApprovedBy': '',
        'classApprovedAt': null,
        'published': false,
        'publishedBy': '',
        'publishedAt': null,
      },
    ];

/// Paged envelope for examsPageProvider.
Map<String, dynamic> sampleExamsPaged() {
  final data = sampleExams();
  return {
    'data': data,
    'total': data.length,
    'page': 1,
    'totalPages': 1,
    'hasMore': false,
  };
}

/// GET /exams/grade-scheme → GradeScheme { passMark, bands:[{grade,min}] }.
Map<String, dynamic> sampleGradeScheme() => {
      'passMark': 40,
      'bands': [
        {'grade': 'A+', 'min': 90},
        {'grade': 'A', 'min': 80},
        {'grade': 'B', 'min': 70},
        {'grade': 'C', 'min': 60},
        {'grade': 'D', 'min': 50},
        {'grade': 'F', 'min': 0},
      ],
    };

/// One ExamResult map (mirrors ExamResult.fromJson), optional embedded Exam.
Map<String, dynamic> _examResult(
  String id,
  String studentId, {
  required List<Map<String, dynamic>> marks,
  required num total,
  required num maxTotal,
  required num percentage,
  required String grade,
  String remarks = '',
  Map<String, dynamic>? exam,
}) =>
    {
      'id': id,
      'examId': 'exam_01',
      'studentId': studentId,
      'classroom': 'Hifz 1',
      'shift': 'Shift-1',
      'marks': marks,
      'total': total,
      'maxTotal': maxTotal,
      'percentage': percentage,
      'grade': grade,
      'remarks': remarks,
      'exam': ?exam,
      'hold': false,
    };

/// GET /exams/results/me → the signed-in student's results (with embedded exam).
List<Map<String, dynamic>> sampleMyExamResults() => [
      _examResult(
        'res_me_01',
        'stu_demo_01',
        marks: [
          {'subject': 'Hifz', 'score': 92, 'classInternal': 2, 'subjectInternal': 3},
          {'subject': 'Tajweed', 'score': 44, 'classInternal': 2, 'subjectInternal': 3},
          {'subject': 'Arabic', 'score': 40, 'classInternal': 0, 'subjectInternal': 0},
        ],
        total: 186,
        maxTotal: 210,
        percentage: 89,
        grade: 'A',
        remarks: 'MashaAllah, strong memorisation. Keep steady revision.',
        exam: sampleExams().first,
      ),
    ];

/// GET `/exams/<id>/results` -> results for a class (teacher marks view).
List<Map<String, dynamic>> sampleExamResults(String examId) => [
      _examResult('res_01', 'stu_demo_01',
          marks: [
            {'subject': 'Hifz', 'score': 92, 'classInternal': 2, 'subjectInternal': 3},
            {'subject': 'Tajweed', 'score': 44, 'classInternal': 2, 'subjectInternal': 3},
            {'subject': 'Arabic', 'score': 40, 'classInternal': 0, 'subjectInternal': 0},
          ],
          total: 186, maxTotal: 210, percentage: 89, grade: 'A'),
      _examResult('res_02', 'stu_demo_03',
          marks: [
            {'subject': 'Hifz', 'score': 70, 'classInternal': 1, 'subjectInternal': 2},
            {'subject': 'Tajweed', 'score': 33, 'classInternal': 1, 'subjectInternal': 2},
            {'subject': 'Arabic', 'score': 28, 'classInternal': 0, 'subjectInternal': 0},
          ],
          total: 137, maxTotal: 210, percentage: 65, grade: 'C'),
      _examResult('res_03', 'stu_demo_07',
          marks: [
            {'subject': 'Hifz', 'score': 55, 'classInternal': 1, 'subjectInternal': 1},
            {'subject': 'Tajweed', 'score': 20, 'classInternal': 0, 'subjectInternal': 1},
            {'subject': 'Arabic', 'score': 18, 'classInternal': 0, 'subjectInternal': 0},
          ],
          total: 96, maxTotal: 210, percentage: 46, grade: 'D'),
    ];

/// GET `/exams/<id>/my-access` -> the current user's workflow access (ExamAccess).
Map<String, dynamic> sampleExamAccess() => {
      'canEditAll': true,
      'editableSubjects': <String>[],
      'isClassTeacher': true,
      'canEditClassInternal': true,
      'canApprove': true,
      'canPublish': false,
      'isPrincipal': false,
    };

// ── Materials ──────────────────────────────────────────────────────────────────
/// GET /portal-content/materials → { items: [StudyMaterialItem] }. One of each
/// resource type (PDF / Audio / Video / Drive).
Map<String, dynamic> sampleMaterials() => {
      'items': [
        {'_id': 'mat_01', 'title': 'Tajweed Rules \u2014 Noon Sakinah & Tanween', 'subject': 'Tajweed', 'description': 'Reference notes covering the four rules with examples.', 'url': 'https://example.org/tajweed-noon-sakinah.pdf', 'grade': 'Hifz 1', 'resourceType': 'PDF', 'postedByName': 'Ustadh Yusuf', 'createdAt': '2026-12-18'},
        {'_id': 'mat_02', 'title': 'Surah Al-Baqarah 1\u201320 \u2014 Recitation', 'subject': 'Hifz', 'description': 'Audio recording for daily revision.', 'url': 'https://example.org/al-baqarah-1-20.mp3', 'grade': 'Hifz 1', 'resourceType': 'Audio', 'postedByName': 'Ustadh Ibrahim', 'createdAt': '2026-12-15'},
        {'_id': 'mat_03', 'title': 'Makharij al-Huruf \u2014 Explainer', 'subject': 'Tajweed', 'description': 'Short video on the articulation points of the letters.', 'url': 'https://www.youtube.com/watch?v=demo', 'grade': 'all', 'resourceType': 'Video', 'postedByName': 'Ustadh Yusuf', 'createdAt': '2026-12-12'},
        {'_id': 'mat_04', 'title': 'Arabic Alphabet Workbook', 'subject': 'Arabic', 'description': 'Printable practice sheets for the alphabet.', 'url': 'https://drive.google.com/file/d/demo/view', 'grade': 'Nazirah 1', 'resourceType': 'Drive', 'postedByName': 'Ustadha Maryam', 'createdAt': '2026-12-08'},
      ],
    };

// ── Books ────────────────────────────────────────────────────────────────────
/// GET /books → { books: [BookModel], stats: BookStats }. Varied stock levels so
/// the in-stock / low-stock / out-of-stock states all render.
Map<String, dynamic> sampleBooks() {
  Map<String, dynamic> book(
    String id,
    String title,
    String author,
    String subject,
    String grade,
    double price,
    int qty, {
    String publisher = '',
    String isbn = '',
    String code = '',
  }) =>
      {
        '_id': id,
        'instituteId': 'inst_demo',
        'title': title,
        'bookCode': code,
        'isbn': isbn,
        'subject': subject,
        'grade': grade,
        'price': price,
        'stockQuantity': qty,
        'author': author,
        'publisher': publisher,
        'edition': '1st',
        'description': '',
        'status': qty <= 0 ? 'Out of Stock' : (qty <= 5 ? 'Low Stock' : 'In Stock'),
      };
  final books = <Map<String, dynamic>>[
    book('bk_01', 'Qa\u02bfidah Nooraniyyah', 'Shaykh Noor Muhammad Haqqani', 'Qaidah', 'Nazirah 1', 15.0, 120, publisher: 'Maktaba', isbn: '978-0-00-000001-0', code: 'BK-001'),
    book('bk_02', 'Tajweed Made Easy', 'Dr. Abu Zahra', 'Tajweed', 'Hifz 1', 28.0, 42, publisher: 'Dar as-Salam', isbn: '978-0-00-000002-7', code: 'BK-002'),
    book('bk_03', 'Mushaf \u2014 15 Line (Hardcover)', 'King Fahd Complex', 'Quran', 'all', 45.0, 5, publisher: 'KFGQPC', isbn: '978-0-00-000003-4', code: 'BK-003'),
    book('bk_04', 'Arabic Reader \u2014 Book 1', 'Madinah Series', 'Arabic', 'Hifz 1', 32.0, 0, publisher: 'IUM', isbn: '978-0-00-000004-1', code: 'BK-004'),
    book('bk_05', 'Stories of the Prophets (Simplified)', 'Ibn Kathir (abr.)', 'Islamic Studies', 'all', 38.0, 60, publisher: 'Darussalam', isbn: '978-0-00-000005-8', code: 'BK-005'),
  ];
  double totalValue = 0;
  int totalQty = 0;
  int low = 0;
  int out = 0;
  for (final b in books) {
    final q = b['stockQuantity'] as int;
    totalValue += (b['price'] as num) * q;
    totalQty += q;
    if (q <= 0) {
      out++;
    } else if (q <= 5) {
      low++;
    }
  }
  return {
    'books': books,
    'stats': {
      'totalTitles': books.length,
      'totalQuantity': totalQty,
      'totalInventoryValue': totalValue,
      'lowStockCount': low,
      'outOfStockCount': out,
    },
  };
}

// ── Student leave ──────────────────────────────────────────────────────────────
/// GET /student-leave (staff queue), filtered by the `status` query param.
/// Mirrors StudentLeave.fromJson. Pending / Approved / Rejected all present.
List<Map<String, dynamic>> sampleStudentLeaves({String? status}) {
  final all = <Map<String, dynamic>>[
    {
      'id': 'lv_01',
      'studentId': 'stu_demo_01',
      'studentName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
      'classroom': 'Hifz 1',
      'fromDate': '2026-12-28T00:00:00.000Z',
      'toDate': '2026-12-30T00:00:00.000Z',
      'reason': 'Travelling with family for \u02bfumrah, inshaAllah.',
      'status': 'Pending',
      'decidedByName': '',
      'decisionNote': '',
      'createdAt': '2026-12-23T06:40:00.000Z',
    },
    {
      'id': 'lv_02',
      'studentId': 'stu_demo_07',
      'studentName': 'Ismail Haq',
      'classroom': 'Hifz 1',
      'fromDate': '2026-12-22T00:00:00.000Z',
      'toDate': '2026-12-22T00:00:00.000Z',
      'reason': 'Unwell \u2014 fever.',
      'status': 'Approved',
      'decidedByName': 'Ustadh Ibrahim',
      'decisionNote': 'Get well soon.',
      'createdAt': '2026-12-21T15:10:00.000Z',
    },
    {
      'id': 'lv_03',
      'studentId': 'stu_demo_03',
      'studentName': 'Bilal Khan',
      'classroom': 'Hifz 1',
      'fromDate': '2026-12-18T00:00:00.000Z',
      'toDate': '2026-12-19T00:00:00.000Z',
      'reason': 'Family function.',
      'status': 'Rejected',
      'decidedByName': 'Ustadh Ibrahim',
      'decisionNote': 'Assessment week \u2014 please reschedule.',
      'createdAt': '2026-12-16T09:00:00.000Z',
    },
    {
      'id': 'lv_04',
      'studentId': 'stu_demo_11',
      'studentName': 'Umar Faruq',
      'classroom': 'Hifz 1',
      'fromDate': '2026-12-29T00:00:00.000Z',
      'toDate': '2026-12-31T00:00:00.000Z',
      'reason': 'Out of town for a wedding.',
      'status': 'Pending',
      'decidedByName': '',
      'decisionNote': '',
      'createdAt': '2026-12-23T10:05:00.000Z',
    },
  ];
  if (status == null || status.isEmpty || status == 'All') return all;
  return all
      .where((l) => (l['status'] as String).toLowerCase() == status.toLowerCase())
      .toList();
}

/// Paged envelope for staffLeavesPageProvider, wrapping an already-filtered list.
Map<String, dynamic> sampleStudentLeavesPaged(List<Map<String, dynamic>> items) => {
      'data': items,
      'total': items.length,
      'page': 1,
      'totalPages': 1,
      'hasMore': false,
    };

/// GET /student-leave/me → the signed-in student's own requests.
List<Map<String, dynamic>> sampleMyStudentLeaves() => [
      {
        'id': 'lv_me_01',
        'studentId': 'stu_demo_01',
        'studentName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
        'classroom': 'Hifz 1',
        'fromDate': '2026-12-28T00:00:00.000Z',
        'toDate': '2026-12-30T00:00:00.000Z',
        'reason': 'Travelling with family for \u02bfumrah, inshaAllah.',
        'status': 'Pending',
        'decidedByName': '',
        'decisionNote': '',
        'createdAt': '2026-12-23T06:40:00.000Z',
      },
      {
        'id': 'lv_me_02',
        'studentId': 'stu_demo_01',
        'studentName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
        'classroom': 'Hifz 1',
        'fromDate': '2026-11-10T00:00:00.000Z',
        'toDate': '2026-11-11T00:00:00.000Z',
        'reason': 'Medical appointment.',
        'status': 'Approved',
        'decidedByName': 'Ustadh Ibrahim',
        'decisionNote': 'Approved.',
        'createdAt': '2026-11-08T08:00:00.000Z',
      },
    ];

// ── Progress reports ───────────────────────────────────────────────────────────
/// GET /progress-reports → bare list of term reports. The list screen reads a
/// populated `studentId` object, `term`, `academicYear`, `remarks`,
/// `evaluationStatus` and a `grades` array of { subject, mark, grade }. The card
/// derives pass/fail from the average mark, so averages agree with
/// evaluationStatus (pr_03 averages < 50 and is Failed).
List<Map<String, dynamic>> sampleProgressReports() => [
      {
        '_id': 'pr_01',
        'studentId': {
          'fullName': 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
          'studentId': 'ABM-1001',
          'grade': 'Hifz 1',
          'shift': 'Shift-1',
        },
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'academicYear': '2026-2027',
        'term': 'Term 1',
        'evaluationStatus': 'Passed',
        'remarks':
            'MashaAllah, excellent progress in memorisation. Encourage steady daily revision.',
        'grades': [
          {'subject': 'Hifz', 'mark': 92, 'grade': 'A+'},
          {'subject': 'Tajweed', 'mark': 85, 'grade': 'A'},
          {'subject': 'Arabic', 'mark': 78, 'grade': 'B+'},
          {'subject': 'Fiqh', 'mark': 81, 'grade': 'A'},
        ],
      },
      {
        '_id': 'pr_02',
        'studentId': {
          'fullName': 'Bilal Khan',
          'studentId': 'ABM-1003',
          'grade': 'Hifz 1',
          'shift': 'Shift-1',
        },
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'academicYear': '2026-2027',
        'term': 'Term 1',
        'evaluationStatus': 'Passed',
        'remarks':
            'Good effort. Tajweed is improving; keep practising the makharij.',
        'grades': [
          {'subject': 'Hifz', 'mark': 70, 'grade': 'B'},
          {'subject': 'Tajweed', 'mark': 64, 'grade': 'C'},
          {'subject': 'Arabic', 'mark': 58, 'grade': 'D'},
          {'subject': 'Fiqh', 'mark': 66, 'grade': 'C'},
        ],
      },
      {
        '_id': 'pr_03',
        'studentId': {
          'fullName': 'Ismail Haq',
          'studentId': 'ABM-1007',
          'grade': 'Hifz 1',
          'shift': 'Shift-1',
        },
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'academicYear': '2026-2027',
        'term': 'Term 1',
        'evaluationStatus': 'Failed',
        'remarks':
            'Needs remedial support. Attendance and revision to be followed up with the family.',
        'grades': [
          {'subject': 'Hifz', 'mark': 48, 'grade': 'F'},
          {'subject': 'Tajweed', 'mark': 40, 'grade': 'F'},
          {'subject': 'Arabic', 'mark': 44, 'grade': 'F'},
          {'subject': 'Fiqh', 'mark': 52, 'grade': 'D'},
        ],
      },
    ];

// ── Staff check-in ─────────────────────────────────────────────────────────────
/// GET /staff-checkin/me → MyCheckinSummary { month, checkedInToday, todayStatus,
/// presentDays, records:[StaffCheckin] }. `date` must be a parseable string.
Map<String, dynamic> sampleStaffCheckin() {
  Map<String, dynamic> rec(String date, String status, {String note = ''}) =>
      {'date': date, 'status': status, 'name': 'Ustadh Ibrahim', 'note': note};
  final records = [
    rec('2026-12-24T08:05:00.000Z', 'Present'),
    rec('2026-12-23T08:02:00.000Z', 'Present'),
    rec('2026-12-22T08:20:00.000Z', 'Late', note: 'Traffic on the ring road.'),
    rec('2026-12-21T08:00:00.000Z', 'Present'),
    rec('2026-12-20T08:04:00.000Z', 'Present'),
    rec('2026-12-18T07:58:00.000Z', 'Present'),
    rec('2026-12-17T08:01:00.000Z', 'Present'),
    rec('2026-12-16T08:30:00.000Z', 'Absent', note: 'On approved leave.'),
    rec('2026-12-15T08:03:00.000Z', 'Present'),
    rec('2026-12-14T08:06:00.000Z', 'Present'),
    rec('2026-12-13T08:00:00.000Z', 'Present'),
    rec('2026-12-11T08:09:00.000Z', 'Late'),
    rec('2026-12-10T08:00:00.000Z', 'Present'),
    rec('2026-12-09T08:02:00.000Z', 'Present'),
  ];
  final present = records.where((r) => r['status'] == 'Present').length;
  return {
    'month': '2026-12',
    'checkedInToday': true,
    'todayStatus': 'Present',
    'presentDays': present,
    'records': records,
  };
}

// ── Phase-5 Section E admin screens (preview-only) ─────────────────────────────
// Each helper below mirrors exactly one screen's repository/model parsing (see
// the source noted on each), so the screen renders the fixture without error.
// Ids/names reuse kSampleStudents where a record refers to a student. Dates sit
// around 2026-12 (today = 2026-12-24, Thursday).

// ── Teachers ───────────────────────────────────────────────────────────────────
/// One TeacherModel map (mirrors TeacherModel.fromJson in
/// features/teachers/domain/teacher_model.dart).
Map<String, dynamic> _teacher(
  String id,
  String employeeId,
  String fullName,
  String title,
  String specialty, {
  required List<String> subjects,
  required List<String> classes,
  required List<String> shift,
  double monthlySalary = 6000,
  bool isActive = true,
  String teacherType = 'Teacher',
  String nationality = 'India',
  List<Map<String, dynamic>> schedule = const [],
}) =>
    {
      '_id': id,
      'employeeId': employeeId,
      'fullName': fullName,
      'title': title,
      'phone': '+966 50 000 0000',
      'email': '${employeeId.toLowerCase()}@demo.abm',
      'specialty': specialty,
      'joinedDate': '2024-06-01T00:00:00.000Z',
      'monthlySalary': monthlySalary,
      'subjects': subjects,
      'classes': classes,
      'schedule': schedule,
      'photoUrl': null,
      'isActive': isActive,
      'instituteId': 'inst_demo',
      'whatsappNumber': '+966 50 000 0000',
      'nationality': nationality,
      'motherTongue': 'Malayalam',
      'qualificationIslamic': 'Aalim Course',
      'qualificationAcademics': 'B.A.',
      'shift': shift,
      'teacherType': teacherType,
    };

/// One TeacherScheduleEntry map (day, startTime, endTime, className, subject, room).
Map<String, dynamic> _scheduleEntry(
        String day, String start, String end, String className, String subject,
        {String room = ''}) =>
    {
      'day': day,
      'startTime': start,
      'endTime': end,
      'className': className,
      'subject': subject,
      'room': room,
    };

/// GET /teachers → bare list (teacherListProvider) / envelope (TeacherDirectory,
/// when `page` is present). A Head Master, active + one inactive, Shift-1 /
/// Shift-2 / dual-shift, some with subjects + classes.
final List<Map<String, dynamic>> kSampleTeachers = [
  _teacher('tch_01', 'EMP-001', 'Ustadh Ibrahim al-Hafiz', 'Head Master',
      'Administration & Hifz',
      subjects: ['Hifz', 'Tajweed'],
      classes: ['Hifz 1', 'Hifz 2'],
      shift: ['Shift-1'],
      monthlySalary: 12000,
      teacherType: 'Head Master',
      schedule: [
        _scheduleEntry('Sunday', '08:00', '08:45', 'Hifz 1', 'Hifz', room: 'Room 2'),
        _scheduleEntry('Sunday', '08:50', '09:35', 'Hifz 2', 'Revision', room: 'Room 5'),
      ]),
  _teacher('tch_02', 'EMP-002', 'Ustadh Yusuf Rahman', 'Senior Hifz Teacher',
      'Hifz & Tajweed',
      subjects: ['Hifz', 'Tajweed'],
      classes: ['Hifz 1', 'Hifz 2'],
      shift: ['Shift-1'],
      monthlySalary: 8000,
      schedule: [
        _scheduleEntry('Sunday', '09:40', '10:25', 'Hifz 1', 'Tajweed', room: 'Room 2'),
        _scheduleEntry('Monday', '08:00', '08:45', 'Hifz 2', 'Hifz', room: 'Room 5'),
        _scheduleEntry('Monday', '08:50', '09:35', 'Hifz 1', 'Hifz', room: 'Room 2'),
      ]),
  _teacher('tch_03', 'EMP-003', 'Ustadha Maryam Noor', 'Nazirah Teacher',
      'Nazirah & Adab',
      subjects: ['Nazirah', 'Duʿāʾ & Adab'],
      classes: ['Nazirah 1'],
      shift: ['Shift-2'],
      monthlySalary: 7000,
      nationality: 'India'),
  _teacher('tch_04', 'EMP-004', 'Ustadha Khadijah Suleiman al-Ansariyyah',
      'Nazirah & Arabic Teacher', 'Arabic Language',
      subjects: ['Arabic', 'Nazirah'],
      classes: ['Nazirah 1', 'Nazirah 2'],
      shift: ['Shift-1', 'Shift-2'],
      monthlySalary: 9000),
  _teacher('tch_05', 'EMP-005', 'Ustadh Bilal Haq', 'Relief Teacher',
      'Fiqh & Islamic Studies',
      subjects: ['Fiqh'],
      classes: ['Hifz 2'],
      shift: ['Shift-1'],
      monthlySalary: 6500,
      isActive: false),
];

/// Paged envelope ({data,total,page,totalPages,hasMore}) for TeacherDirectory.
Map<String, dynamic> sampleTeachersPaged() => {
      'data': kSampleTeachers,
      'total': kSampleTeachers.length,
      'page': 1,
      'totalPages': 1,
      'hasMore': false,
    };

/// GET `/teachers/<id>/schedule` → a small list of TeacherScheduleEntry. (The
/// shipped app reads the schedule embedded in each TeacherModel; this is here
/// for completeness so the path is never a bare 404.)
List<Map<String, dynamic>> sampleTeacherScheduleEntries() => [
      _scheduleEntry('Sunday', '08:00', '08:45', 'Hifz 1', 'Hifz', room: 'Room 2'),
      _scheduleEntry('Sunday', '08:50', '09:35', 'Hifz 2', 'Revision', room: 'Room 5'),
      _scheduleEntry('Monday', '08:00', '08:45', 'Hifz 1', 'Tajweed', room: 'Room 2'),
    ];

// ── User management (role assignment) ───────────────────────────────────────────
/// GET /admin/users → bare list of AdminUser (features/user_admin). `id`,
/// `username`, `role`, `createdAt` (parseable) required; `instituteId` optional.
/// Roles use AppRoles labels; one global (Super Admin, no institute).
List<Map<String, dynamic>> sampleAdminUsers() => [
      {'id': 'usr_01', 'username': 'superadmin', 'role': 'Super Admin', 'createdAt': '2024-06-01T09:00:00.000Z'},
      {'id': 'usr_02', 'username': 'principal.demo', 'role': 'Principal', 'createdAt': '2024-07-12T09:00:00.000Z', 'instituteId': 'inst_demo'},
      {'id': 'usr_03', 'username': 'ibrahim.hifz', 'role': 'Teacher', 'createdAt': '2024-08-01T09:00:00.000Z', 'instituteId': 'inst_demo'},
      {'id': 'usr_04', 'username': 'accounts.demo', 'role': 'Treasurer', 'createdAt': '2024-09-03T09:00:00.000Z', 'instituteId': 'inst_demo'},
      {'id': 'usr_05', 'username': 'office.falah', 'role': 'Staff', 'createdAt': '2025-01-15T09:00:00.000Z', 'instituteId': 'inst_demo_2'},
      {'id': 'usr_06', 'username': 'headmaster.demo', 'role': 'Head Master', 'createdAt': '2024-06-20T09:00:00.000Z', 'instituteId': 'inst_demo'},
    ];

/// GET /roles → bare list of { name } (AdminService.getRoles reads `role['name']`).
/// A few custom roles beyond AppRoles.coreRoles (the screen merges + dedupes).
List<Map<String, dynamic>> sampleRoles() => [
      {'name': 'Office Admin', 'key': 'office_admin', 'permissions': <String>[]},
      {'name': 'Organisation Bearer', 'key': 'org_bearer', 'permissions': <String>[]},
      {'name': 'Accountant', 'key': 'accountant', 'permissions': <String>[]},
    ];

// ── Student schedule (student dashboard "Today's Timetable") ─────────────────────
/// GET /student/schedule → { periods: [StudentPeriod] } (planner_repository
/// getStudentSchedule; StudentPeriod in timetable/domain/planning_models.dart).
/// A day of periods for 2026-12-24.
Map<String, dynamic> sampleStudentDaySchedule() {
  const date = '2026-12-24T00:00:00.000Z';
  Map<String, dynamic> period(int p, String subject, String teacher,
          String start, String end, String room,
          {String status = 'Published'}) =>
      {
        'id': 'sp_$p',
        'date': date,
        'classroomName': 'Hifz 1',
        'period': p,
        'subjectName': subject,
        'teacherName': teacher,
        'startTime': start,
        'endTime': end,
        'room': room,
        'status': status,
      };
  return {
    'periods': [
      period(1, 'Hifz — New Sabaq', 'Ustadh Ibrahim al-Hafiz', '08:00', '08:45', 'Room 2'),
      period(2, 'Tajweed', 'Ustadh Yusuf Rahman', '08:50', '09:35', 'Room 2'),
      period(3, 'Revision (Manzil)', 'Ustadh Ibrahim al-Hafiz', '09:40', '10:25', 'Room 2'),
      period(4, 'Arabic', 'Ustadha Khadijah Suleiman al-Ansariyyah', '10:45', '11:30', 'Room 4'),
      period(5, 'Fiqh', 'Ustadh Bilal Haq', '11:35', '12:20', 'Room 4', status: 'Cancelled'),
    ],
  };
}

// ── Attendance reports (attendance_report_screen) ───────────────────────────────
// The report list providers hit `/attendance/report` (students) and
// `/attendance/teacher-report` (teachers) — NOT `/attendance` (that is the
// attendance-MARK screen, mocked by sampleAttendance()). The drill-downs hit
// `/attendance/student-report/<id>` and `/attendance/teacher-report/<id>`.

/// GET /attendance/report (type=student). One map that serves both the day-wise
/// view (classroom rows carry a `students` list with `status`) and the monthly
/// view (`summary` aggregates + `studentSummary` + `counts`). Keys mirror
/// _attendanceReportProvider consumers in attendance_report_screen.dart.
Map<String, dynamic> sampleStudentAttendanceReport() {
  const today = '2026-12-24T00:00:00.000Z';
  List<Map<String, dynamic>> days(int present, int absent, int late) {
    // A short per-day history (used by the classroom "Date Breakdown" + drill-down).
    final out = <Map<String, dynamic>>[];
    const dates = [
      '2026-12-24', '2026-12-23', '2026-12-22', '2026-12-21', '2026-12-20'
    ];
    for (var i = 0; i < dates.length; i++) {
      final status = i == 2 && late > 0
          ? 'Late'
          : (i == 3 && absent > 0 ? 'Absent' : 'Present');
      out.add({'date': '${dates[i]}T00:00:00.000Z', 'status': status});
    }
    return out;
  }

  Map<String, dynamic> stu(String id, String name, String adm, String contact,
          String status, int present, int absent, int late) =>
      {
        '_id': id,
        'studentId': adm,
        'admissionNumber': adm,
        'fullName': name,
        'grade': 'Hifz 1',
        'classroom': 'Hifz 1',
        'shift': 'Shift-1',
        'parentContact': contact,
        'status': status,
        'remarks': status == 'Absent' ? 'No intimation' : '',
        'present': present,
        'absent': absent,
        'late': late,
        'total': present + absent + late,
        'rate': ((present / (present + absent + late)) * 100).round(),
        'days': days(present, absent, late),
      };

  final hifz1Students = [
    stu('stu_demo_01', 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari', 'ABM-1001',
        '+966 50 123 4567', 'Present', 21, 1, 0),
    stu('stu_demo_03', 'Bilal Khan', 'ABM-1003', '+91 90000 10003', 'Absent', 16, 5, 1),
    stu('stu_demo_07', 'Ismail Haq', 'ABM-1007', '+91 90000 10007', 'Late', 18, 2, 2),
    stu('stu_demo_11', 'Umar Faruq', 'ABM-1011', '+91 90000 10011', 'Present', 20, 1, 1),
  ];
  final naz2Students = [
    stu('stu_demo_02', 'عائشة بنت إبراهيم', 'ABM-1002', '+966 50 765 4321', 'Present', 22, 0, 0),
    stu('stu_demo_06', 'Maryam Noor', 'ABM-1006', '+91 90000 10006', 'Present', 19, 2, 1),
  ];

  Map<String, dynamic> classroom(String name, String shift,
      List<Map<String, dynamic>> students) {
    final present = students.where((s) => s['status'] == 'Present').length;
    final late = students.where((s) => s['status'] == 'Late').length;
    final absent = students.where((s) => s['status'] == 'Absent').length;
    final total = students.length;
    return {
      'classroom': name,
      'shift': shift,
      'present': present,
      'absent': absent,
      'late': late,
      'total': total,
      'rate': total > 0 ? (((present + late) / total) * 100).round() : 0,
      'isMarked': true,
      'students': students,
    };
  }

  final summary = [
    classroom('Hifz 1', 'Shift-1', hifz1Students),
    classroom('Nazirah 2', 'Shift-2', naz2Students),
  ];

  // Per-student monthly rows (classroom sheet "Monthly Totals").
  final studentSummary = [...hifz1Students, ...naz2Students];

  final totalPresent = summary.fold<int>(0, (a, c) => a + (c['present'] as int));
  final totalAbsent = summary.fold<int>(0, (a, c) => a + (c['absent'] as int));
  final totalLate = summary.fold<int>(0, (a, c) => a + (c['late'] as int));
  final totalRecords = totalPresent + totalAbsent + totalLate;

  return {
    'date': today,
    'summary': summary,
    'studentSummary': studentSummary,
    'counts': {
      'total': totalRecords,
      'present': totalPresent,
      'absent': totalAbsent,
      'late': totalLate,
      'rate': totalRecords > 0
          ? (((totalPresent + totalLate) / totalRecords) * 100).round()
          : 0,
    },
    'totalRecords': totalRecords,
    'instituteWorkingDays': 22,
  };
}

/// GET /attendance/teacher-report (type=teacher). One map serving both the
/// day-wise view (`teachers` list, read via _stateOf → status/isScheduled) and
/// the monthly view (`summary` list of per-teacher aggregates).
Map<String, dynamic> sampleTeacherAttendanceReport() {
  Map<String, dynamic> dayRow(String id, String emp, String name, String status,
          {String? checkInAt,
          List<String> shifts = const ['Shift-1'],
          List<String> classes = const [],
          List<String> subjects = const [],
          String remarks = ''}) =>
      {
        '_id': id,
        'employeeId': emp,
        'fullName': name,
        'status': status,
        'isScheduled': true,
        'shifts': shifts,
        'classes': classes,
        'subjects': subjects,
        'checkInAt': ?checkInAt,
        'verificationMethod': checkInAt != null ? 'Biometric' : null,
        'remarks': remarks,
      };

  Map<String, dynamic> monthRow(String id, String emp, String name,
          int present, int late, int absent, int total,
          {List<String> shifts = const ['Shift-1'],
          List<String> classes = const [],
          List<String> subjects = const []}) =>
      {
        '_id': id,
        'employeeId': emp,
        'fullName': name,
        'present': present,
        'late': late,
        'absent': absent,
        'total': total,
        'rate': total > 0 ? ((present / total) * 100).round() : 0,
        'shifts': shifts,
        'classes': classes,
        'subjects': subjects,
      };

  return {
    'teachers': [
      dayRow('tch_01', 'EMP-001', 'Ustadh Ibrahim al-Hafiz', 'Present',
          checkInAt: '2026-12-24T08:02:00.000Z',
          classes: ['Hifz 1', 'Hifz 2'], subjects: ['Hifz', 'Tajweed']),
      dayRow('tch_02', 'EMP-002', 'Ustadh Yusuf Rahman', 'Late',
          checkInAt: '2026-12-24T08:24:00.000Z',
          classes: ['Hifz 1', 'Hifz 2'], subjects: ['Hifz', 'Tajweed'],
          remarks: 'Traffic on the ring road.'),
      dayRow('tch_03', 'EMP-003', 'Ustadha Maryam Noor', 'On Leave',
          shifts: ['Shift-2'], classes: ['Nazirah 1'], subjects: ['Nazirah']),
      dayRow('tch_04', 'EMP-004', 'Ustadha Khadijah Suleiman al-Ansariyyah', 'Present',
          checkInAt: '2026-12-24T07:58:00.000Z',
          shifts: ['Shift-1', 'Shift-2'],
          classes: ['Nazirah 1', 'Nazirah 2'], subjects: ['Arabic', 'Nazirah']),
    ],
    'summary': [
      monthRow('tch_01', 'EMP-001', 'Ustadh Ibrahim al-Hafiz', 21, 1, 0, 22,
          classes: ['Hifz 1', 'Hifz 2'], subjects: ['Hifz', 'Tajweed']),
      monthRow('tch_02', 'EMP-002', 'Ustadh Yusuf Rahman', 19, 2, 1, 22,
          classes: ['Hifz 1', 'Hifz 2'], subjects: ['Hifz', 'Tajweed']),
      monthRow('tch_03', 'EMP-003', 'Ustadha Maryam Noor', 18, 0, 4, 22,
          shifts: ['Shift-2'], classes: ['Nazirah 1'], subjects: ['Nazirah']),
      monthRow('tch_04', 'EMP-004', 'Ustadha Khadijah Suleiman al-Ansariyyah', 22, 0, 0, 22,
          shifts: ['Shift-1', 'Shift-2'],
          classes: ['Nazirah 1', 'Nazirah 2'], subjects: ['Arabic', 'Nazirah']),
    ],
    'counts': {'total': 4, 'present': 2, 'late': 1, 'absent': 0, 'leave': 1},
  };
}

/// GET `/attendance/student-report/<id>` → { student, summary, days } for the
/// per-student drill-down (_studentReportProvider).
Map<String, dynamic> sampleStudentAttendanceDrilldown(String studentId) {
  final match = kSampleStudents.firstWhere(
    (s) => s['_id'] == studentId,
    orElse: () => kSampleStudents.first,
  );
  final days = <Map<String, dynamic>>[];
  const records = [
    ['2026-12-24', 'Present'],
    ['2026-12-23', 'Present'],
    ['2026-12-22', 'Late'],
    ['2026-12-21', 'Absent'],
    ['2026-12-20', 'Present'],
    ['2026-12-18', 'Present'],
    ['2026-12-17', 'Present'],
    ['2026-12-16', 'Present'],
  ];
  for (final r in records) {
    days.add({
      'date': '${r[0]}T00:00:00.000Z',
      'status': r[1],
      'remarks': r[1] == 'Absent' ? 'No intimation' : '',
    });
  }
  final present = days.where((d) => d['status'] == 'Present').length;
  final late = days.where((d) => d['status'] == 'Late').length;
  final absent = days.where((d) => d['status'] == 'Absent').length;
  final total = days.length;
  return {
    'student': {
      '_id': match['_id'],
      'fullName': match['fullName'],
      'admissionNumber': match['studentId'],
      'grade': match['grade'],
      'shift': match['shift'],
      'parentContact': match['parentContact'],
    },
    'summary': {
      'present': present,
      'absent': absent,
      'late': late,
      'total': total,
      'rate': total > 0 ? (((present + late) / total) * 100).round() : 0,
    },
    'days': days,
  };
}

/// GET `/attendance/teacher-report/<id>` → { days } for the per-teacher
/// drill-down (_teacherDaysProvider).
Map<String, dynamic> sampleTeacherAttendanceDrilldown(String teacherId) {
  final days = <Map<String, dynamic>>[];
  const records = [
    ['2026-12-24', 'Present'],
    ['2026-12-23', 'Present'],
    ['2026-12-22', 'Late'],
    ['2026-12-21', 'Present'],
    ['2026-12-20', 'Present'],
    ['2026-12-18', 'Absent'],
    ['2026-12-17', 'Present'],
  ];
  for (final r in records) {
    days.add({'date': '${r[0]}T00:00:00.000Z', 'status': r[1], 'shift': 'Shift-1'});
  }
  return {'days': days};
}

// ── Transportation (fleet management) ───────────────────────────────────────────
/// GET /transport/vehicles → bare list of VehicleModel. `driver` is a plain id
/// (VehicleModel._readDriverId accepts an id or a populated object). One
/// inactive (in maintenance), varied capacities.
List<Map<String, dynamic>> sampleVehicles() => [
      {'_id': 'veh_01', 'plateNumber': 'RUH 4821', 'model': 'Toyota Coaster', 'capacity': 22, 'driver': 'drv_01', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'veh_02', 'plateNumber': 'RUH 1190', 'model': 'Hyundai County', 'capacity': 18, 'driver': 'drv_02', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'veh_03', 'plateNumber': 'RUH 7705', 'model': 'Toyota Hiace', 'capacity': 14, 'driver': null, 'isActive': false, 'instituteId': 'inst_demo'},
    ];

/// GET /transport/drivers → bare list of DriverModel. One off-duty (inactive).
List<Map<String, dynamic>> sampleDrivers() => [
      {'_id': 'drv_01', 'fullName': 'Abdul Kareem', 'phone': '+966 50 111 2233', 'licenseNumber': 'DL-55120', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'drv_02', 'fullName': 'Sulaiman Farooq', 'phone': '+966 50 444 5566', 'licenseNumber': 'DL-77341', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'drv_03', 'fullName': 'Rashid Ali', 'phone': '+966 50 777 8899', 'licenseNumber': 'DL-90218', 'isActive': false, 'instituteId': 'inst_demo'},
    ];

/// GET /transport/routes → bare list of RouteModel. `assignedVehicle` is a plain
/// id (RouteModel._readVehicleId accepts an id or a populated object).
List<Map<String, dynamic>> sampleRoutes() => [
      {'_id': 'rt_01', 'name': 'North Loop — Al Olaya', 'pickupPoints': ['Al Olaya Tower', 'King Fahd Rd', 'Tahlia St'], 'assignedVehicle': 'veh_01', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'rt_02', 'name': 'South Loop — Al Malaz', 'pickupPoints': ['Al Malaz Park', 'Salahuddin Rd'], 'assignedVehicle': 'veh_02', 'isActive': true, 'instituteId': 'inst_demo'},
      {'_id': 'rt_03', 'name': 'East Loop — Al Naseem', 'pickupPoints': ['Al Naseem Square', 'Khurais Rd', 'Second Ring Rd'], 'assignedVehicle': null, 'isActive': true, 'instituteId': 'inst_demo'},
    ];

/// GET /transport/assignments → bare list of raw maps (the screen reads
/// `a['studentId']` and `a['routeId']` as populated objects). `routeId._id` is
/// matched against a route to count per-vehicle occupancy.
List<Map<String, dynamic>> sampleTransportAssignments() {
  Map<String, dynamic> assign(String id, String stuId, String name, String adm,
          String grade, String routeId, String routeName, String plate) =>
      {
        '_id': id,
        'studentId': {'_id': stuId, 'fullName': name, 'studentId': adm, 'grade': grade},
        'routeId': {
          '_id': routeId,
          'name': routeName,
          'assignedVehicle': {'plateNumber': plate},
        },
        'instituteId': 'inst_demo',
      };
  return [
    assign('asg_01', 'stu_demo_05', 'Yusuf Adeyemi Olatunji-Abdallah', 'ABM-1005',
        'Hifz 2', 'rt_01', 'North Loop — Al Olaya', 'RUH 4821'),
    assign('asg_02', 'stu_demo_01', 'Muhammad Abdur-Rahman ibn Yusuf al-Ansari',
        'ABM-1001', 'Hifz 1', 'rt_01', 'North Loop — Al Olaya', 'RUH 4821'),
    assign('asg_03', 'stu_demo_06', 'Maryam Noor', 'ABM-1006', 'Nazirah 2',
        'rt_02', 'South Loop — Al Malaz', 'RUH 1190'),
  ];
}

// ── Events ───────────────────────────────────────────────────────────────────
/// GET /events → bare list of EventModel (features/events/domain/event_model.dart).
/// `status` is one of 'Upcoming' / 'Completed' / 'Cancelled'. Dates around
/// 2026-12-24.
List<Map<String, dynamic>> sampleEvents() => [
      {
        '_id': 'ev_01',
        'title': 'Annual Hifz Convocation',
        'description': 'Certificates for students who completed their Hifz this year, with a short bayan after Maghrib.',
        'imageUrls': <String>[],
        'date': '2026-12-30T17:30:00.000Z',
        'location': 'Main Hall, Anas Bin Malik Centre',
        'status': 'Upcoming',
      },
      {
        '_id': 'ev_02',
        'title': 'Parent–Teacher Meeting (Term 1)',
        'description': 'Term 1 progress discussion for all classes. Please confirm attendance with the office.',
        'imageUrls': <String>[],
        'date': '2027-01-10T09:00:00.000Z',
        'location': 'Anas Bin Malik Centre',
        'status': 'Upcoming',
      },
      {
        '_id': 'ev_03',
        'title': 'Monthly Tajweed Competition',
        'description': 'Inter-class tajweed and recitation competition. Winners announced the same day, inshaAllah.',
        'imageUrls': <String>[],
        'date': '2026-12-12T10:00:00.000Z',
        'location': 'Room 2, Anas Bin Malik Centre',
        'status': 'Completed',
      },
      {
        '_id': 'ev_04',
        'title': 'Community Iftar Gathering',
        'description': 'Postponed owing to the winter schedule change; a new date will be announced.',
        'imageUrls': <String>[],
        'date': '2026-12-05T16:00:00.000Z',
        'location': 'Al-Falah Branch',
        'status': 'Cancelled',
      },
    ];

// ── Backup ───────────────────────────────────────────────────────────────────
/// GET /admin/backup/status → BackupStatus.fromJson (features/backup). A backup
/// is due this month; last backup was done for November.
Map<String, dynamic> sampleBackupStatus() => {
      'currentMonth': 'December 2026',
      'needsMonthlyBackup': true,
      'lastBackup': {
        'monthLabel': 'November 2026',
        'at': '2026-11-30T21:15:00.000Z',
        'records': 1485,
        'by': 'superadmin',
      },
    };

/// GET /admin/backup/schemas → { schemas: [{key,name,category,count}], totalRecords }.
Map<String, dynamic> sampleBackupSchemas() {
  final schemas = <Map<String, dynamic>>[
    {'key': 'students', 'name': 'Students', 'category': 'Academics', 'count': 418},
    {'key': 'teachers', 'name': 'Teachers & Staff', 'category': 'Academics', 'count': 36},
    {'key': 'attendance', 'name': 'Attendance Records', 'category': 'Academics', 'count': 9120},
    {'key': 'hifz', 'name': 'Hifz Progress', 'category': 'Academics', 'count': 2740},
    {'key': 'exams', 'name': 'Exams & Results', 'category': 'Academics', 'count': 1360},
    {'key': 'fees', 'name': 'Fee Ledger', 'category': 'Finance', 'count': 3180},
    {'key': 'payroll', 'name': 'Payroll', 'category': 'Finance', 'count': 432},
    {'key': 'events', 'name': 'Events', 'category': 'General', 'count': 48},
    {'key': 'notifications', 'name': 'Notifications', 'category': 'General', 'count': 612},
    {'key': 'transport', 'name': 'Transport', 'category': 'Operations', 'count': 96},
  ];
  final total = schemas.fold<int>(0, (a, s) => a + (s['count'] as int));
  return {'schemas': schemas, 'totalRecords': total};
}

// Public parent-portal lookup (GET /students/public-portal/<id>) — feeds the
// public ParentPortalScreen. Shape: { student, finance, reports, attendance }.
Map<String, dynamic> samplePublicPortal(String id) {
  return {
    'student': {
      'fullName': 'Muhammad Abdur-Rahman',
      'grade': 'Hifz 1',
      'shift': 'Shift-1',
      'studentId': 'ABM-1024',
      'guardianName': 'Abdur-Rahman Siddiqui',
      'photoUrl': null,
      'isActive': true,
    },
    'attendance': [
      {'date': '2026-12-24T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-23T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-22T00:00:00.000Z', 'status': 'Late'},
      {'date': '2026-12-21T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-20T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-18T00:00:00.000Z', 'status': 'Absent'},
      {'date': '2026-12-17T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-16T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-15T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-14T00:00:00.000Z', 'status': 'Late'},
      {'date': '2026-12-13T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-11T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-10T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-09T00:00:00.000Z', 'status': 'Present'},
      {'date': '2026-12-08T00:00:00.000Z', 'status': 'Present'},
    ],
    'finance': [
      {'monthLabel': 'December 2026', 'totalPaid': 0, 'totalDue': 150, 'status': 'Pending'},
      {'monthLabel': 'November 2026', 'totalPaid': 100, 'totalDue': 150, 'status': 'Partially Paid'},
      {'monthLabel': 'October 2026', 'totalPaid': 150, 'totalDue': 150, 'status': 'Paid'},
      {'monthLabel': 'September 2026', 'totalPaid': 150, 'totalDue': 150, 'status': 'Paid'},
    ],
    'reports': [
      {
        'term': 'Term 1 — 2026',
        'evaluationStatus': 'Passed',
        'remarks': 'Excellent memorization and consistent tajweed.',
        'grades': [
          {'subject': 'Hifz', 'mark': 92},
          {'subject': 'Tajweed', 'mark': 88},
          {'subject': 'Adab', 'mark': 95},
        ],
      },
      {
        'term': 'Mid-Term — 2026',
        'evaluationStatus': 'Passed',
        'remarks': 'Good progress; keep revising older sabaq.',
        'grades': [
          {'subject': 'Hifz', 'mark': 85},
          {'subject': 'Tajweed', 'mark': 90},
        ],
      },
    ],
  };
}

// ─── Phase 6: Finance (accounts/* + finance/*) ───────────────────────────────
// Dev-only sample data so the fee-collection, family-fees, outstanding-dues,
// income, expenditure, payroll and fee-structure screens render in preview.
// Amounts are plain SAR numbers; the UI adds the "SAR" label via core/utils/money.dart.
// All dates are ISO strings (the offline adapter re-encodes the body as JSON).

List<Map<String, dynamic>> _financeAccountStudents() => [
      {'studentId': 'stuF1', 'fullName': 'Abdullah Rahman', 'admissionNumber': 'ABM-1001', 'classroom': 'Hifz 1', 'guardianName': 'Abdul Rahman Siddiqui', 'parentContact': '+966 50 123 4567', 'currentMonth': 'December 2026', 'totalDue': 300, 'totalPaid': 300, 'balance': 0, 'status': 'Paid', 'photoUrl': null},
      {'studentId': 'stuF2', 'fullName': 'Bilal Ahmed', 'admissionNumber': 'ABM-1002', 'classroom': 'Hifz 1', 'guardianName': 'Mushtaq Ahmed', 'parentContact': '+966 55 222 1188', 'currentMonth': 'December 2026', 'totalDue': 300, 'totalPaid': 150, 'balance': 150, 'status': 'Partially Paid', 'photoUrl': null},
      {'studentId': 'stuF3', 'fullName': 'Dawud Yusuf', 'admissionNumber': 'ABM-1003', 'classroom': 'Nazirah 2', 'guardianName': 'Yusuf Ali', 'parentContact': '+966 53 909 7766', 'currentMonth': 'December 2026', 'totalDue': 250, 'totalPaid': 0, 'balance': 250, 'status': 'Pending', 'photoUrl': null},
      {'studentId': 'stuF4', 'fullName': 'Fatima Rahman', 'admissionNumber': 'ABM-1004', 'classroom': 'Nazirah 1', 'guardianName': 'Abdul Rahman Siddiqui', 'parentContact': '+966 50 123 4567', 'currentMonth': 'December 2026', 'totalDue': 250, 'totalPaid': 100, 'balance': 150, 'status': 'Partially Paid', 'photoUrl': null},
      {'studentId': 'stuF5', 'fullName': 'Hamza Tariq', 'admissionNumber': 'ABM-1005', 'classroom': 'Hifz 2', 'guardianName': 'Tariq Mahmood', 'parentContact': '+966 56 440 3321', 'currentMonth': 'December 2026', 'totalDue': 300, 'totalPaid': 300, 'balance': 0, 'status': 'Paid', 'photoUrl': null},
      {'studentId': 'stuF6', 'fullName': 'Ibrahim Saleh', 'admissionNumber': 'ABM-1006', 'classroom': 'Nazirah 2', 'guardianName': 'Saleh Omar', 'parentContact': '+966 59 771 9900', 'currentMonth': 'December 2026', 'totalDue': 250, 'totalPaid': 0, 'balance': 250, 'status': 'Pending', 'photoUrl': null},
    ];

/// GET /accounts/students — paged envelope (infinite scroll) vs bare array.
Map<String, dynamic> sampleAccountStudentsPaged() {
  final s = _financeAccountStudents();
  return {'data': s, 'total': s.length, 'page': 1, 'totalPages': 1, 'hasMore': false};
}

List<Map<String, dynamic>> sampleAccountStudents() => _financeAccountStudents();

List<Map<String, dynamic>> _financeFamilies() => [
      {
        'key': 'famA', 'guardianName': 'Abdul Rahman Siddiqui', 'parentContact': '+966 50 123 4567', 'parentIqamaId': '2412345678', 'childCount': 2, 'totalBalance': 150,
        'children': [
          {'studentId': 'stuF1', 'fullName': 'Abdullah Rahman', 'admissionNumber': 'ABM-1001', 'classroom': 'Hifz 1', 'balance': 0, 'status': 'Paid', 'photoUrl': null},
          {'studentId': 'stuF4', 'fullName': 'Fatima Rahman', 'admissionNumber': 'ABM-1004', 'classroom': 'Nazirah 1', 'balance': 150, 'status': 'Partially Paid', 'photoUrl': null},
        ],
      },
      {
        'key': 'famB', 'guardianName': 'Mushtaq Ahmed', 'parentContact': '+966 55 222 1188', 'parentIqamaId': '2498765432', 'childCount': 2, 'totalBalance': 150,
        'children': [
          {'studentId': 'stuF2', 'fullName': 'Bilal Ahmed', 'admissionNumber': 'ABM-1002', 'classroom': 'Hifz 1', 'balance': 150, 'status': 'Partially Paid', 'photoUrl': null},
          {'studentId': 'stuF7', 'fullName': 'Zainab Ahmed', 'admissionNumber': 'ABM-1007', 'classroom': 'Nazirah 1', 'balance': 0, 'status': 'Paid', 'photoUrl': null},
        ],
      },
      {
        'key': 'famC', 'guardianName': 'Yusuf Ali', 'parentContact': '+966 53 909 7766', 'parentIqamaId': '2455512399', 'childCount': 3, 'totalBalance': 500,
        'children': [
          {'studentId': 'stuF3', 'fullName': 'Dawud Yusuf', 'admissionNumber': 'ABM-1003', 'classroom': 'Nazirah 2', 'balance': 250, 'status': 'Pending', 'photoUrl': null},
          {'studentId': 'stuF8', 'fullName': 'Maryam Yusuf', 'admissionNumber': 'ABM-1008', 'classroom': 'Hifz 1', 'balance': 150, 'status': 'Partially Paid', 'photoUrl': null},
          {'studentId': 'stuF9', 'fullName': 'Yahya Yusuf', 'admissionNumber': 'ABM-1009', 'classroom': 'Nazirah 1', 'balance': 100, 'status': 'Partially Paid', 'photoUrl': null},
        ],
      },
    ];

/// GET /accounts/families — paged envelope vs { families: [...] } wrapper.
Map<String, dynamic> sampleFamiliesPaged() {
  final f = _financeFamilies();
  return {'data': f, 'total': f.length, 'page': 1, 'totalPages': 1, 'hasMore': false};
}

Map<String, dynamic> sampleFamiliesWrapped() => {'families': _financeFamilies()};

/// GET /accounts/family/detail?key=... — one family's full breakdown.
Map<String, dynamic> sampleFamilyDetail() => {
      'key': 'famC', 'guardianName': 'Yusuf Ali', 'parentContact': '+966 53 909 7766', 'parentIqamaId': '2455512399', 'childCount': 3,
      'siblingDiscount': {'enabled': true, 'fromChild': 3, 'amount': 50},
      'totals': {'totalOutstanding': 500, 'totalCurrentDue': 500, 'totalArrears': 0, 'totalAdvance': 0},
      'children': [
        {'studentId': 'stuF3', 'fullName': 'Dawud Yusuf', 'admissionNumber': 'ABM-1003', 'classroom': 'Nazirah 2', 'currentMonth': 'December 2026', 'lineItems': [{'title': 'Monthly Tuition', 'amount': 200, 'months': [], 'optional': false}, {'title': 'Transport', 'amount': 50, 'months': [], 'optional': false}], 'currentBalance': 250, 'arrears': 0, 'advanceBalance': 0, 'totalOutstanding': 250, 'status': 'Pending', 'photoUrl': null, 'feeDiscount': 0, 'effectiveDiscount': 0},
        {'studentId': 'stuF8', 'fullName': 'Maryam Yusuf', 'admissionNumber': 'ABM-1008', 'classroom': 'Hifz 1', 'currentMonth': 'December 2026', 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250, 'months': [], 'optional': false}], 'currentBalance': 150, 'arrears': 0, 'advanceBalance': 0, 'totalOutstanding': 150, 'status': 'Partially Paid', 'photoUrl': null, 'feeDiscount': 0, 'effectiveDiscount': 0},
        {'studentId': 'stuF9', 'fullName': 'Yahya Yusuf', 'admissionNumber': 'ABM-1009', 'classroom': 'Nazirah 1', 'currentMonth': 'December 2026', 'lineItems': [{'title': 'Monthly Tuition', 'amount': 200, 'months': [], 'optional': false}], 'currentBalance': 100, 'arrears': 0, 'advanceBalance': 0, 'totalOutstanding': 100, 'status': 'Partially Paid', 'photoUrl': null, 'feeDiscount': 50, 'effectiveDiscount': 50},
      ],
    };

/// GET /accounts/family/login?key=... — parent-login status (default: none set).
Map<String, dynamic> sampleFamilyLogin() => {'hasLogin': false, 'username': null, 'enabled': false, 'phoneLoginEnabled': false};

/// GET `/accounts/student/<id>` — one student's current bill + receipt history.
Map<String, dynamic> sampleStudentAccountDetails(String id) => {
      'student': {'id': id, 'fullName': 'Bilal Ahmed', 'admissionNumber': 'ABM-1002', 'classroom': 'Hifz 1', 'guardianName': 'Mushtaq Ahmed', 'guardianContact': '+966 55 222 1188', 'photoUrl': null, 'feeDiscount': 0, 'effectiveDiscount': 0, 'hasConcession': false},
      'currentDue': {
        'monthLabel': 'December 2026', 'totalDue': 300, 'totalPaid': 150, 'balance': 150, 'status': 'Partially Paid', 'receiptNumber': null,
        'lineItems': [{'title': 'Monthly Tuition', 'amount': 250, 'months': [], 'optional': false}, {'title': 'Transport', 'amount': 50, 'months': [], 'optional': false}],
        'feeHistory': [{'action': 'add', 'title': 'Transport', 'amount': 50, 'by': 'Treasurer', 'at': '2026-12-01T09:00:00.000Z'}],
      },
      'history': [
        {'id': 'rcpt1', 'monthLabel': 'November 2026', 'totalDue': 300, 'totalPaid': 300, 'status': 'Paid', 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250}, {'title': 'Transport', 'amount': 50}], 'receiptNumber': 'RCPT-2026-1121', 'paidOn': '2026-11-05T10:30:00.000Z', 'monthsCount': 1},
        {'id': 'rcpt2', 'monthLabel': 'October 2026', 'totalDue': 300, 'totalPaid': 300, 'status': 'Paid', 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250}, {'title': 'Transport', 'amount': 50}], 'receiptNumber': 'RCPT-2026-1005', 'paidOn': '2026-10-04T11:15:00.000Z', 'monthsCount': 1},
      ],
    };

/// GET `/accounts/student/<id>/ledger` — month-by-month ledger.
Map<String, dynamic> sampleAccountLedger(String id) => {
      'arrears': 0, 'currentDue': 150, 'advanceBalance': 0, 'totalOutstanding': 150,
      'months': [
        {'monthLabel': 'December 2026', 'totalDue': 300, 'totalPaid': 150, 'balance': 150, 'status': 'Partially Paid', 'waived': false, 'isCurrent': true, 'isPast': false, 'receiptNumber': null, 'paidOn': null, 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250}, {'title': 'Transport', 'amount': 50}]},
        {'monthLabel': 'November 2026', 'totalDue': 300, 'totalPaid': 300, 'balance': 0, 'status': 'Paid', 'waived': false, 'isCurrent': false, 'isPast': true, 'receiptNumber': 'RCPT-2026-1121', 'paidOn': '2026-11-05T10:30:00.000Z', 'lineItems': []},
        {'monthLabel': 'October 2026', 'totalDue': 300, 'totalPaid': 300, 'balance': 0, 'status': 'Paid', 'waived': false, 'isCurrent': false, 'isPast': true, 'receiptNumber': 'RCPT-2026-1005', 'paidOn': '2026-10-04T11:15:00.000Z', 'lineItems': []},
        {'monthLabel': 'September 2026', 'totalDue': 0, 'totalPaid': 0, 'balance': 0, 'status': 'Waived', 'waived': true, 'isCurrent': false, 'isPast': true, 'receiptNumber': null, 'paidOn': null, 'lineItems': []},
      ],
    };

/// GET /accounts/outstanding-dues — summary + the students who still owe.
Map<String, dynamic> sampleOutstandingDues() {
  final all = _financeAccountStudents();
  final due = all.where((s) => (s['balance'] as num) > 0).map((s) => {
        'studentId': s['studentId'], 'fullName': s['fullName'], 'classroom': s['classroom'], 'guardianName': s['guardianName'], 'guardianContact': s['parentContact'], 'photoUrl': null, 'monthLabel': 'December 2026', 'totalDue': s['totalDue'], 'totalPaid': s['totalPaid'], 'balance': s['balance'], 'status': s['status'],
      }).toList();
  final totalOutstanding = due.fold<num>(0, (a, s) => a + (s['balance'] as num));
  return {
    'summary': {'totalOutstanding': totalOutstanding, 'totalCollected': 1150, 'studentsWithDues': due.length, 'totalStudents': all.length},
    'students': due,
  };
}

/// GET /accounts/daily-income — income entries for the month.
Map<String, dynamic> sampleDailyIncome() => {
      'total': 4300,
      'entries': [
        {'_id': 'inc1', 'category': 'Fee Collection', 'amount': 3000, 'description': 'Monthly tuition — Hifz & Nazirah', 'date': '2026-12-24T09:30:00.000Z', 'accountSegment': 'Madrasa'},
        {'_id': 'inc2', 'category': 'Donation', 'amount': 1000, 'description': 'General donation', 'date': '2026-12-23T14:00:00.000Z', 'accountSegment': 'Organization'},
        {'_id': 'inc3', 'category': 'Books', 'amount': 300, 'description': 'Textbook sales', 'date': '2026-12-22T11:20:00.000Z', 'accountSegment': 'Madrasa'},
      ],
    };

List<Map<String, dynamic>> _financeExpenses() => [
      {'_id': 'exp1', 'category': 'Monthly Salary', 'amount': 42500, 'date': '2026-12-01T08:00:00.000Z', 'description': 'Salary for December 2026', 'processedBy': 'Treasurer', 'instituteId': 'inst_demo', 'accountSegment': 'Madrasa'},
      {'_id': 'exp2', 'category': 'Utilities', 'amount': 1800, 'date': '2026-12-05T10:00:00.000Z', 'description': 'Electricity & water', 'processedBy': 'Treasurer', 'instituteId': 'inst_demo', 'accountSegment': 'Organization'},
      {'_id': 'exp3', 'category': 'Maintenance', 'amount': 950, 'date': '2026-12-10T13:30:00.000Z', 'description': 'Classroom repairs', 'processedBy': 'Treasurer', 'instituteId': 'inst_demo', 'accountSegment': 'Madrasa'},
      {'_id': 'exp4', 'category': 'Transport', 'amount': 2200, 'date': '2026-12-12T09:00:00.000Z', 'description': 'Bus fuel & servicing', 'processedBy': 'Treasurer', 'instituteId': 'inst_demo', 'accountSegment': 'Madrasa'},
    ];

/// GET /finance — expenses, paged envelope vs bare array.
Map<String, dynamic> sampleExpensesPaged() {
  final e = _financeExpenses();
  return {'data': e, 'total': e.length, 'page': 1, 'totalPages': 1, 'hasMore': false};
}

List<Map<String, dynamic>> sampleExpenses() => _financeExpenses();

/// GET /finance/categories — income + expense categories.
List<Map<String, dynamic>> sampleFinanceCategories() => [
      {'_id': 'cat1', 'name': 'Monthly Salary', 'description': 'Staff payroll', 'isSystem': true, 'type': 'Expense', 'amount': 0},
      {'_id': 'cat2', 'name': 'Utilities', 'description': 'Electricity, water, internet', 'isSystem': false, 'type': 'Expense', 'amount': 0},
      {'_id': 'cat3', 'name': 'Maintenance', 'description': 'Repairs & upkeep', 'isSystem': false, 'type': 'Expense', 'amount': 0},
      {'_id': 'cat4', 'name': 'Transport', 'description': 'Fuel & vehicle servicing', 'isSystem': false, 'type': 'Expense', 'amount': 0},
      {'_id': 'cat5', 'name': 'Fee Collection', 'description': 'Student fees', 'isSystem': true, 'type': 'Income', 'amount': 0},
      {'_id': 'cat6', 'name': 'Donation', 'description': 'Donations & sponsorship', 'isSystem': false, 'type': 'Income', 'amount': 0},
    ];

/// GET /finance/salary-preview — attendance-driven payroll for the month.
Map<String, dynamic> samplePayrollPreview() => {
      'month': '2026-12',
      'teachers': [
        {'teacherId': 'tch1', 'teacherName': 'Ustadh Omar Faruq', 'employeeId': 'EMP-001', 'shifts': ['Shift-1'], 'isDualShift': false, 'shiftsBreakdown': [], 'gross': 5000, 'expected': 24, 'attended': 24, 'missed': 0, 'onLeave': 0, 'deduction': 0, 'net': 5000, 'alreadyPaid': true, 'fullyAttended': true, 'basis': 'classes', 'presentDays': null},
        {'teacherId': 'tch2', 'teacherName': 'Ustadh Yusuf Adam', 'employeeId': 'EMP-002', 'shifts': ['Shift-1', 'Shift-2'], 'isDualShift': true, 'shiftsBreakdown': [{'shift': 'Shift-1', 'gross': 3000, 'expected': 24, 'attended': 22, 'missed': 2, 'onLeave': 0, 'deduction': 250, 'net': 2750}, {'shift': 'Shift-2', 'gross': 2500, 'expected': 24, 'attended': 24, 'missed': 0, 'onLeave': 0, 'deduction': 0, 'net': 2500}], 'gross': 5500, 'expected': 48, 'attended': 46, 'missed': 2, 'onLeave': 0, 'deduction': 250, 'net': 5250, 'alreadyPaid': false, 'fullyAttended': false, 'basis': 'classes', 'presentDays': null},
        {'teacherId': 'tch3', 'teacherName': 'Sr. Aisha Rahman', 'employeeId': 'EMP-010', 'shifts': ['Shift-1'], 'isDualShift': false, 'shiftsBreakdown': [], 'gross': 4000, 'expected': 22, 'attended': 20, 'missed': 0, 'onLeave': 2, 'deduction': 0, 'net': 4000, 'alreadyPaid': false, 'fullyAttended': false, 'basis': 'checkin', 'presentDays': 20},
      ],
      'totals': {'gross': 14500, 'deduction': 250, 'net': 14250},
    };

/// GET /finance/report — P&L for the month (income vs expense).
Map<String, dynamic> sampleFinanceReport() => {
      'totalIncomes': 52000, 'totalExpenses': 47450, 'netBalance': 4550,
      'expenseSummary': {'Monthly Salary': 42500, 'Utilities': 1800, 'Maintenance': 950, 'Transport': 2200},
      'expenses': _financeExpenses(),
    };

/// GET /fee-structures — per-grade fee templates.
List<Map<String, dynamic>> sampleFeeStructures() => [
      {'_id': 'fs1', 'instituteId': 'inst_demo', 'grade': 'Hifz 1', 'totalAmount': 300, 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250, 'months': [], 'optional': false}, {'title': 'Transport', 'amount': 50, 'months': [], 'optional': true}]},
      {'_id': 'fs2', 'instituteId': 'inst_demo', 'grade': 'Hifz 2', 'totalAmount': 300, 'lineItems': [{'title': 'Monthly Tuition', 'amount': 250, 'months': [], 'optional': false}, {'title': 'Transport', 'amount': 50, 'months': [], 'optional': true}]},
      {'_id': 'fs3', 'instituteId': 'inst_demo', 'grade': 'Nazirah 1', 'totalAmount': 250, 'lineItems': [{'title': 'Monthly Tuition', 'amount': 200, 'months': [], 'optional': false}, {'title': 'Transport', 'amount': 50, 'months': [], 'optional': true}]},
      {'_id': 'fs4', 'instituteId': 'inst_demo', 'grade': 'Nazirah 2', 'totalAmount': 250, 'lineItems': [{'title': 'Monthly Tuition', 'amount': 200, 'months': [], 'optional': false}, {'title': 'Books', 'amount': 50, 'months': [7], 'optional': false}]},
    ];

/// GET `/institutes/<id>/fee-config` — fee calendar + sibling-discount rule.
Map<String, dynamic> sampleInstituteFeeConfig() => {
      'feesStartMonth': '2026-04-01T00:00:00.000Z',
      'waivedMonths': ['September 2026'],
      'vacationPeriods': [{'name': 'Summer Break', 'from': '2026-06-15T00:00:00.000Z', 'to': '2026-07-15T00:00:00.000Z'}],
      'siblingDiscount': {'enabled': true, 'fromChild': 3, 'amount': 50},
    };
