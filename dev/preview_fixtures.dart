// PREVIEW-ONLY fixtures. NOT part of the shipped app.
//
// Resolves each in-app API request to an in-memory response. Phase 0 keeps this
// deliberately small: enough to boot "already signed in" as any role and prove
// no network is used. Richer per-screen fixtures (students, attendance, fees,
// Hifz, notices, ...) are added screen-by-screen from Phase 1 — every unknown
// path is logged by the adapter so the missing fixture is obvious.
import 'package:dio/dio.dart';

import 'preview_backend.dart';
import 'preview_sample_data.dart';

/// Resolve a single request to an [OfflineResponse], using in-memory data only.
OfflineResponse resolvePreviewRequest(
  RequestOptions options, {
  required Map<String, dynamic> currentUser,
}) {
  final method = options.method.toUpperCase();
  final path = options.path.split('?').first;

  // --- Auth -----------------------------------------------------------------
  // The app restores its session by calling GET /auth/me on startup; return the
  // current preview user so it boots signed in as the chosen role.
  if (method == 'GET' && path == '/auth/me') {
    return OfflineResponse(200, currentUser);
  }

  // --- Permissions ----------------------------------------------------------
  // An empty list is fine: PermissionController falls back to the built-in
  // kDefaultRolePermissions for the role, so every role still lands on a valid
  // route with its correct modules.
  if (method == 'GET' && path == '/permissions') {
    return OfflineResponse(200, const <dynamic>[]);
  }

  // --- Main-screen sample data (added screen-by-screen) ---------------------
  if (method == 'GET') {
    switch (path) {
      case '/institutes':
        return OfflineResponse(200, sampleInstitutes());
      case '/classrooms':
        return OfflineResponse(200, sampleClassrooms());
      case '/notifications/me':
        return OfflineResponse(200, sampleNotifications());
      case '/teacher/schedule':
        return OfflineResponse(200, sampleTeacherSchedule());
      case '/dashboard':
        return OfflineResponse(200, sampleDashboard());
      case '/timetable':
        return OfflineResponse(200, sampleTimetable());
      case '/timetable/scheduled-dates':
        return OfflineResponse(200, sampleScheduledDates());
      case '/attendance':
        return OfflineResponse(200, sampleAttendance());
      case '/parent-portal/overview':
      case '/accounts/parent/overview':
        return OfflineResponse(200, sampleParentOverview());
      case '/student-portal/me':
        return OfflineResponse(200, sampleStudentPortal());
      case '/student-portal/me/timetable':
        return OfflineResponse(200, sampleStudentTimetable());
      case '/student-portal/me/materials':
        return OfflineResponse(200, sampleStudentMaterials());
      case '/student-portal/edit-window':
        return OfflineResponse(200, const {'enabled': false, 'until': null});
      case '/students':
        // Paged (directory infinite-scroll) vs bare array, by query param.
        final paged = options.uri.queryParameters.containsKey('page');
        return OfflineResponse(
            200, paged ? sampleStudentsPaged() : kSampleStudents);

      // --- Phase-4 teacher screens -----------------------------------------
      // Homework: bare list vs paged envelope, by query param (like /students).
      case '/homework':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleHomeworkPaged()
                : sampleHomework());
      // Hifz: student's own / specific-student history, and the teacher's
      // class-day review (bare array).
      case '/hifz/me':
        return OfflineResponse(200, sampleHifzHistory());
      case '/hifz':
        return OfflineResponse(200, sampleClassHifzToday());
      // Exams: list (bare vs paged), grade scheme, and the student's own results.
      case '/exams':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleExamsPaged()
                : sampleExams());
      case '/exams/grade-scheme':
        return OfflineResponse(200, sampleGradeScheme());
      case '/exams/results/me':
        return OfflineResponse(200, sampleMyExamResults());
      // Study materials (envelope with `items`).
      case '/portal-content/materials':
        return OfflineResponse(200, sampleMaterials());
      // Books inventory ({ books, stats }).
      case '/books':
        return OfflineResponse(200, sampleBooks());
      // Student leave: staff queue (bare vs paged), filtered by status.
      case '/student-leave':
        {
          final leaveStatus = options.uri.queryParameters['status'];
          final leaveList = sampleStudentLeaves(status: leaveStatus);
          return OfflineResponse(
              200,
              options.uri.queryParameters.containsKey('page')
                  ? sampleStudentLeavesPaged(leaveList)
                  : leaveList);
        }
      case '/student-leave/me':
        return OfflineResponse(200, sampleMyStudentLeaves());
      // Progress reports (bare list of populated reports).
      case '/progress-reports':
        return OfflineResponse(200, sampleProgressReports());
      // Staff check-in: today's status + the month's history.
      case '/staff-checkin/me':
        return OfflineResponse(200, sampleStaffCheckin());

      // --- Phase-5 Section E admin screens ---------------------------------
      // Teachers: bare list vs paged envelope, by query param (like /students).
      case '/teachers':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleTeachersPaged()
                : kSampleTeachers);
      // User management (role assignment).
      case '/admin/users':
        return OfflineResponse(200, sampleAdminUsers());
      case '/roles':
        return OfflineResponse(200, sampleRoles());
      // Student dashboard — today's timetable.
      case '/student/schedule':
        return OfflineResponse(200, sampleStudentDaySchedule());
      // Attendance report list (NOT /attendance — that is the marking screen).
      // One map each serves both the day-wise and monthly views.
      case '/attendance/report':
        return OfflineResponse(200, sampleStudentAttendanceReport());
      case '/attendance/teacher-report':
        return OfflineResponse(200, sampleTeacherAttendanceReport());
      // Transportation (fleet management) tabs + KPIs.
      case '/transport/vehicles':
        return OfflineResponse(200, sampleVehicles());
      case '/transport/drivers':
        return OfflineResponse(200, sampleDrivers());
      case '/transport/routes':
        return OfflineResponse(200, sampleRoutes());
      case '/transport/assignments':
        return OfflineResponse(200, sampleTransportAssignments());
      // Events.
      case '/events':
        return OfflineResponse(200, sampleEvents());
      // Data backup.
      case '/admin/backup/status':
        return OfflineResponse(200, sampleBackupStatus());
      case '/admin/backup/schemas':
        return OfflineResponse(200, sampleBackupSchemas());

      // --- Phase-6 finance (accounts/* + finance/*) ------------------------
      // Fee-collection directory: paged envelope vs bare array (like /students).
      case '/accounts/students':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleAccountStudentsPaged()
                : sampleAccountStudents());
      // Family fees: paged envelope vs { families: [...] } wrapper.
      case '/accounts/families':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleFamiliesPaged()
                : sampleFamiliesWrapped());
      case '/accounts/family/detail':
        return OfflineResponse(200, sampleFamilyDetail());
      case '/accounts/family/login':
        return OfflineResponse(200, sampleFamilyLogin());
      case '/accounts/outstanding-dues':
        return OfflineResponse(200, sampleOutstandingDues());
      case '/accounts/daily-income':
        return OfflineResponse(200, sampleDailyIncome());
      // Expenditure list: paged envelope vs bare array.
      case '/finance':
        return OfflineResponse(
            200,
            options.uri.queryParameters.containsKey('page')
                ? sampleExpensesPaged()
                : sampleExpenses());
      case '/finance/categories':
        return OfflineResponse(200, sampleFinanceCategories());
      case '/finance/salary-preview':
        return OfflineResponse(200, samplePayrollPreview());
      case '/finance/report':
        return OfflineResponse(200, sampleFinanceReport());
      case '/fee-structures':
        return OfflineResponse(200, sampleFeeStructures());
    }

    // Parent portal child detail + ledger (path carries the student id).
    final pc = RegExp(r'^/parent-portal/child/([^/]+)$').firstMatch(path);
    if (pc != null) {
      return OfflineResponse(200, sampleParentChildDetails(pc.group(1)!));
    }
    final pl =
        RegExp(r'^/accounts/parent/child/([^/]+)/ledger$').firstMatch(path);
    if (pl != null) {
      return OfflineResponse(200, sampleParentLedger(pl.group(1)!));
    }
    // GET /students/public-portal/<id> — the public parent-portal lookup.
    final pp = RegExp(r'^/students/public-portal/([^/]+)$').firstMatch(path);
    if (pp != null) {
      return OfflineResponse(200, samplePublicPortal(pp.group(1)!));
    }

    // GET /students/<id> (single student) — but not the known sub-actions.
    final m = RegExp(r'^/students/([^/]+)$').firstMatch(path);
    if (m != null &&
        !const {'bulk', 'promote-students', 'public-admission'}
            .contains(m.group(1))) {
      final id = m.group(1);
      final match = kSampleStudents.firstWhere(
        (s) => s['_id'] == id,
        orElse: () => kSampleStudents.first,
      );
      return OfflineResponse(200, match);
    }

    // Hifz: a specific student's history (staff/parent view).
    if (RegExp(r'^/hifz/student/([^/]+)$').hasMatch(path)) {
      return OfflineResponse(200, sampleHifzHistory());
    }
    // Exam results + the current user's access (path carries the exam id).
    final er = RegExp(r'^/exams/([^/]+)/results$').firstMatch(path);
    if (er != null) {
      return OfflineResponse(200, sampleExamResults(er.group(1)!));
    }
    if (RegExp(r'^/exams/([^/]+)/my-access$').hasMatch(path)) {
      return OfflineResponse(200, sampleExamAccess());
    }

    // --- Phase-5 Section E (id-bearing paths) ------------------------------
    // Teacher schedule (path carries the teacher id). The exact '/teachers'
    // list case above is matched first, so this only catches '.../schedule'.
    if (RegExp(r'^/teachers/([^/]+)/schedule$').hasMatch(path)) {
      return OfflineResponse(200, sampleTeacherScheduleEntries());
    }
    // Attendance drill-downs (path carries the student / teacher id). The exact
    // '/attendance/teacher-report' list case above is matched first, so this
    // only catches the id-bearing form.
    final asr = RegExp(r'^/attendance/student-report/([^/]+)$').firstMatch(path);
    if (asr != null) {
      return OfflineResponse(200, sampleStudentAttendanceDrilldown(asr.group(1)!));
    }
    final atr = RegExp(r'^/attendance/teacher-report/([^/]+)$').firstMatch(path);
    if (atr != null) {
      return OfflineResponse(200, sampleTeacherAttendanceDrilldown(atr.group(1)!));
    }

    // --- Phase-6 finance (id-bearing paths) --------------------------------
    // The ledger sub-path must be tested before the single-student detail.
    final sl = RegExp(r'^/accounts/student/([^/]+)/ledger$').firstMatch(path);
    if (sl != null) {
      return OfflineResponse(200, sampleAccountLedger(sl.group(1)!));
    }
    final sad = RegExp(r'^/accounts/student/([^/]+)$').firstMatch(path);
    if (sad != null) {
      return OfflineResponse(200, sampleStudentAccountDetails(sad.group(1)!));
    }
    // Institute fee-config (the exact '/institutes' list case is matched first).
    final ifc = RegExp(r'^/institutes/([^/]+)/fee-config$').firstMatch(path);
    if (ifc != null) {
      return OfflineResponse(200, sampleInstituteFeeConfig());
    }
  }

  // --- Writes ---------------------------------------------------------------
  // Saves/edits "succeed" and change nothing beyond memory. This keeps the UI
  // responsive while we redesign, without a backend.
  if (method == 'POST' ||
      method == 'PUT' ||
      method == 'PATCH' ||
      method == 'DELETE') {
    return OfflineResponse(200, const {'success': true});
  }

  // --- Unknown GET ----------------------------------------------------------
  // 404 so the screen shows its empty/error state (never fake data), and the
  // adapter logs it so we know which fixture to add next.
  return OfflineResponse(
    404,
    {'message': 'No preview fixture yet for $method $path'},
  );
}
