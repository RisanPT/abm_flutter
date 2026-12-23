// PREVIEW-ONLY sample identities. NOT part of the shipped app.
//
// Clearly invented demo people — never real users. Used to boot preview mode as
// a chosen role. More sample people (long names, Arabic names, no photo, empty
// lists, large amounts, 40-student classes, a parent with 3 children) will be
// added as fixtures in Phase 1.
import 'package:abm_madrasa/features/auth/domain/user_model.dart';

/// Maps a `--dart-define=PREVIEW_ROLE=...` value to a canonical [AppRoles]
/// string. Accepts the exact role names ("Head Master") as well as forgiving
/// variants ("headmaster", "head_master"). Unknown values fall back to Teacher.
String resolvePreviewRole(String raw) {
  final key = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  switch (key) {
    case 'superadmin':
      return AppRoles.superAdmin;
    case 'itadmin':
      return AppRoles.itAdmin;
    case 'headmaster':
      return AppRoles.headMaster;
    case 'principal':
      return AppRoles.principal;
    case 'teacher':
      return AppRoles.teacher;
    case 'treasurer':
      return AppRoles.treasurer;
    case 'staff':
      return AppRoles.staff;
    case 'student':
      return AppRoles.student;
    case 'parent':
      return AppRoles.parent;
    default:
      return AppRoles.teacher;
  }
}

/// A clearly-invented demo user for the given role, as the JSON the app's
/// `/auth/me` response would carry. Keys match [UserModel]'s JSON shape.
Map<String, dynamic> previewUserFor(String role) {
  switch (role) {
    case AppRoles.superAdmin:
      return _user('u_demo_superadmin', 'superadmin.demo', role);
    case AppRoles.itAdmin:
      return _user('u_demo_itadmin', 'itadmin.demo', role);
    case AppRoles.headMaster:
      return _user('u_demo_headmaster', 'headmaster.demo', role);
    case AppRoles.principal:
      return _user('u_demo_principal', 'principal.demo', role);
    case AppRoles.teacher:
      return _user('u_demo_teacher', 'ustadh.demo', role);
    case AppRoles.treasurer:
      return _user('u_demo_treasurer', 'treasurer.demo', role);
    case AppRoles.staff:
      return _user('u_demo_staff', 'staff.demo', role);
    case AppRoles.student:
      return _user('u_demo_student', 'student.demo', role,
          studentRef: 'stu_demo_01');
    case AppRoles.parent:
      return _user('u_demo_parent', 'parent.demo', role,
          phone: '+91 90000 00000');
    default:
      return _user('u_demo_teacher', 'ustadh.demo', AppRoles.teacher);
  }
}

Map<String, dynamic> _user(
  String id,
  String username,
  String role, {
  String? phone,
  String? studentRef,
}) =>
    <String, dynamic>{
      'id': id,
      'username': username,
      'role': role,
      'photoUrl': null,
      'phoneNumber': phone,
      'instituteId': 'inst_demo',
      'studentRef': studentRef,
    };
