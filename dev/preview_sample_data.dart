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
      'shift': shift,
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
      'attendanceRate': 0.89,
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
        {'type': 'fee', 'title': 'Fee received', 'subtitle': 'Umar Faruq • ₹2,500', 'time': '2026-12-23T08:20:00.000Z'},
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
      {'_id': 'cls_hifz1', 'name': 'Hifz 1', 'shift': 'Morning', 'classTeacherName': 'Ustadh Ibrahim', 'subjects': ['Hifz', 'Tajweed']},
      {'_id': 'cls_hifz2', 'name': 'Hifz 2', 'shift': 'Morning', 'classTeacherName': 'Ustadh Yusuf', 'subjects': ['Hifz', 'Tajweed']},
      {'_id': 'cls_naz1', 'name': 'Nazirah 1', 'shift': 'Morning', 'classTeacherName': 'Ustadha Maryam', 'subjects': ['Nazirah', 'Duʿāʾ']},
      {'_id': 'cls_naz2', 'name': 'Nazirah 2', 'shift': 'Evening', 'classTeacherName': 'Ustadha Khadijah', 'subjects': ['Nazirah', 'Adab']},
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
