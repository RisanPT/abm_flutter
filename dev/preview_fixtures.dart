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
