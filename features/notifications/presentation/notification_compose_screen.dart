import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/class_sort.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/features/notifications/presentation/notifications_screen.dart';
import 'package:abm_madrasa/features/students/data/student_repository.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/features/teachers/domain/teacher_model.dart';
import 'package:abm_madrasa/features/teachers/presentation/teacher_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

enum NotificationTarget { broadcast, teacher, student }

/// Admin/staff screen to compose a broadcast notification or 1-to-1 message.
class NotificationComposeScreen extends ConsumerStatefulWidget {
  const NotificationComposeScreen({super.key});

  @override
  ConsumerState<NotificationComposeScreen> createState() => _NotificationComposeScreenState();
}

class _NotificationComposeScreenState extends ConsumerState<NotificationComposeScreen> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();

  static const _types = ['Announcement', 'General', 'Event', 'Holiday'];
  static const _audiences = [('all', 'Everyone'), ('students', 'Students'), ('teachers', 'Teachers')];

  NotificationTarget _target = NotificationTarget.broadcast;
  String _type = 'Announcement';
  String _audience = 'all';
  String _grade = ''; // '' = all grades
  bool _important = false;
  bool _sending = false;

  // 1-to-1 state
  TeacherModel? _selectedTeacher;
  String _selectedClassForStudent = '';
  StudentModel? _selectedStudent;
  List<StudentModel> _studentsInClass = [];
  bool _loadingStudents = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _onClassForStudentChanged(String className) async {
    setState(() {
      _selectedClassForStudent = className;
      _selectedStudent = null;
      _studentsInClass = [];
      _loadingStudents = className.isNotEmpty;
    });

    if (className.isEmpty) return;

    try {
      final list = await ref.read(studentRepositoryProvider).getStudents(classroom: className);
      if (!mounted) return;
      setState(() {
        _studentsInClass = list;
        _loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingStudents = false);
    }
  }

  Future<void> _send() async {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A title or subject is required.')));
      return;
    }

    if (_target == NotificationTarget.teacher && _selectedTeacher == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a teacher.')));
      return;
    }

    if (_target == NotificationTarget.student && _selectedStudent == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a student.')));
      return;
    }

    setState(() => _sending = true);
    try {
      if (_target == NotificationTarget.teacher) {
        await ref.read(notificationRepositoryProvider).sendDirect(
              recipientType: 'teacher',
              recipientId: _selectedTeacher!.id,
              title: title,
              body: _bodyCtrl.text.trim(),
              priority: _important ? 'Important' : 'Normal',
            );
      } else if (_target == NotificationTarget.student) {
        await ref.read(notificationRepositoryProvider).sendDirect(
              recipientType: 'student',
              recipientId: _selectedStudent!.id,
              title: title,
              body: _bodyCtrl.text.trim(),
              priority: _important ? 'Important' : 'Normal',
            );
      } else {
        await ref.read(notificationRepositoryProvider).compose(
              title: title,
              body: _bodyCtrl.text.trim(),
              type: _type,
              priority: _important ? 'Important' : 'Normal',
              audienceRole: _audience,
              grade: _audience == 'students' ? _grade : '',
            );
      }

      ref.invalidate(adminNotificationsProvider);
      ref.invalidate(myNotificationsProvider);
      if (!mounted) return;
      _titleCtrl.clear();
      _bodyCtrl.clear();
      setState(() {
        _important = false;
        _sending = false;
        _selectedTeacher = null;
        _selectedStudent = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_target == NotificationTarget.broadcast ? 'Notification sent.' : 'Direct message sent.'),
          backgroundColor: AbmTokens.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to send. ${friendlyErrorMessage(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(adminNotificationsProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(
        title: 'Compose',
        subtitle: 'Broadcast notices or send direct messages',
        showBack: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
        children: [
          _card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Send to'),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s8,
                  children: [
                    _pill('Broadcast notice',
                        _target == NotificationTarget.broadcast,
                        () => setState(() => _target = NotificationTarget.broadcast),
                        icon: LucideIcons.megaphone),
                    _pill('Specific teacher',
                        _target == NotificationTarget.teacher,
                        () => setState(() => _target = NotificationTarget.teacher),
                        icon: LucideIcons.userCheck),
                    _pill('Specific student',
                        _target == NotificationTarget.student,
                        () => setState(() => _target = NotificationTarget.student),
                        icon: LucideIcons.graduationCap),
                  ],
                ),
                const SizedBox(height: AbmTokens.s16),

                if (_target == NotificationTarget.teacher) ...[
                  _label('Select teacher'),
                  _teacherDropdown(),
                  const SizedBox(height: AbmTokens.s16),
                ],

                if (_target == NotificationTarget.student) ...[
                  _label('1. Select class'),
                  _studentClassDropdown(),
                  const SizedBox(height: AbmTokens.s12),
                  _label('2. Select student'),
                  _studentDropdown(),
                  const SizedBox(height: AbmTokens.s16),
                ],

                _label(_target == NotificationTarget.broadcast ? 'Notice title' : 'Subject'),
                TextField(
                  controller: _titleCtrl,
                  decoration: _dec(
                    _target == NotificationTarget.broadcast
                        ? 'e.g. Parent meeting on Friday'
                        : 'e.g. Directive regarding Qur’an class attendance',
                  ),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: AbmTokens.s16),

                _label('Message content'),
                TextField(
                  controller: _bodyCtrl,
                  decoration: _dec('Write your message details here…'),
                  minLines: 3,
                  maxLines: 6,
                ),

                if (_target == NotificationTarget.broadcast) ...[
                  const SizedBox(height: AbmTokens.s16),
                  _label('Type'),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: [
                      for (final ty in _types)
                        _pill(ty, _type == ty, () => setState(() => _type = ty)),
                    ],
                  ),
                  const SizedBox(height: AbmTokens.s16),
                  _label('Audience'),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: [
                      for (final a in _audiences)
                        _pill(a.$2, _audience == a.$1,
                            () => setState(() => _audience = a.$1)),
                    ],
                  ),
                  if (_audience == 'students') ...[
                    const SizedBox(height: AbmTokens.s16),
                    _label('Class (optional)'),
                    _gradeDropdown(),
                  ],
                ],

                const SizedBox(height: AbmTokens.s12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Mark as important / urgent', style: AbmType.name),
                  subtitle: Text(
                    _target == NotificationTarget.broadcast
                        ? 'Highlights the notice with high priority.'
                        : 'Delivers as an urgent direct notification to the recipient.',
                    style: AbmType.secondary,
                  ),
                  value: _important,
                  activeThumbColor: AbmTokens.brand,
                  onChanged: (v) => setState(() => _important = v),
                ),
                const SizedBox(height: AbmTokens.s12),
                AbmButton(
                  label: _sending
                      ? 'Sending…'
                      : (_target == NotificationTarget.broadcast
                          ? 'Send broadcast notice'
                          : (_target == NotificationTarget.teacher
                              ? 'Send direct to teacher'
                              : 'Send direct to student')),
                  icon: _sending ? null : LucideIcons.send,
                  expand: true,
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s24),
          const AbmSectionHeader(title: 'Recently sent'),
          const SizedBox(height: AbmTokens.s12),
          recent.when(
            loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text('Couldn’t load recent notices.',
                style: AbmType.secondary),
            data: (items) => items.isEmpty
                ? _card(
                    child: Row(children: [
                    const Icon(LucideIcons.inbox, size: 18, color: AbmTokens.muted),
                    const SizedBox(width: AbmTokens.s12),
                    Text('Nothing sent yet.', style: AbmType.secondary),
                  ]))
                : Column(children: [for (final n in items) _recentTile(context, n)]),
          ),
        ],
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

  Widget _pill(String label, bool selected, VoidCallback onTap, {IconData? icon}) {
    return AbmPressable(
      onTap: onTap,
      borderRadius: AbmTokens.brFull,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brandSoft : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
          border: Border.all(
              color: selected ? AbmTokens.brand : AbmTokens.hairline,
              width: selected ? 1.4 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 15, color: selected ? AbmTokens.brand : AbmTokens.muted),
              const SizedBox(width: AbmTokens.s8),
            ],
            Text(label,
                style: AbmType.secondary.copyWith(
                  color: selected ? AbmTokens.brand : AbmTokens.muted,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                )),
          ],
        ),
      ),
    );
  }

  Widget _teacherDropdown() {
    final teachersAsync = ref.watch(teacherListProvider(''));
    return teachersAsync.when(
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator())),
      error: (e, _) => Text('Failed to load teachers: $e',
          style: AbmType.secondary.copyWith(color: AbmTokens.danger)),
      data: (teachers) {
        if (teachers.isEmpty) {
          return Text('No teachers found.', style: AbmType.secondary);
        }
        return DropdownButtonFormField<TeacherModel>(
          initialValue: _selectedTeacher,
          decoration: _dec('Choose a teacher to message'),
          isExpanded: true,
          items: [
            for (final t in teachers)
              DropdownMenuItem(
                value: t,
                child: Text(
                  '${t.fullName} (${t.employeeId})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => _selectedTeacher = v),
        );
      },
    );
  }

  Widget _studentClassDropdown() {
    final classes = ref.watch(classroomControllerProvider);
    return classes.maybeWhen(
      data: (list) {
        final names = sortClassNames(list.map((c) => c.name).toSet());
        return DropdownButtonFormField<String>(
          initialValue: _selectedClassForStudent.isEmpty ? null : _selectedClassForStudent,
          decoration: _dec('Choose classroom first'),
          items: [
            for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
          ],
          onChanged: (v) {
            if (v != null) _onClassForStudentChanged(v);
          },
        );
      },
      orElse: () => Text('Loading classes…', style: AbmType.secondary),
    );
  }

  Widget _studentDropdown() {
    if (_selectedClassForStudent.isEmpty) {
      return Text('Please select a class above first to see students.',
          style: AbmType.secondary);
    }
    if (_loadingStudents) {
      return const Padding(
        padding: EdgeInsets.all(8.0),
        child: Center(child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (_studentsInClass.isEmpty) {
      return Text('No students found in this class.', style: AbmType.secondary);
    }

    return DropdownButtonFormField<StudentModel>(
      key: ValueKey('students_in_$_selectedClassForStudent'),
      initialValue: _selectedStudent,
      decoration: _dec('Choose a student'),
      isExpanded: true,
      items: [
        for (final s in _studentsInClass)
          DropdownMenuItem(
            value: s,
            child: Text(
              '${s.fullName}${s.admissionNumber.isNotEmpty ? ' (${s.admissionNumber})' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) => setState(() => _selectedStudent = v),
    );
  }

  Widget _gradeDropdown() {
    final classes = ref.watch(classroomControllerProvider);
    return classes.maybeWhen(
      data: (list) {
        final names = sortClassNames(list.map((c) => c.name).toSet());
        return DropdownButtonFormField<String>(
          initialValue: _grade,
          decoration: _dec('All classes'),
          items: [
            const DropdownMenuItem(value: '', child: Text('All classes')),
            for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
          ],
          onChanged: (v) => setState(() => _grade = v ?? ''),
        );
      },
      orElse: () => Text('Loading classes…', style: AbmType.secondary),
    );
  }

  Widget _recentTile(BuildContext context, NotificationItem n) {
    final v = notificationVisual(n.type);

    String recipientLabel;
    if (n.isDirectMessage) {
      if (n.recipientType == 'teacher') {
        recipientLabel = n.teacherName.isNotEmpty ? 'Ustadh ${n.teacherName}' : 'Teacher (Direct)';
      } else if (n.recipientType == 'student') {
        recipientLabel = n.studentName.isNotEmpty ? '${n.studentName} (Student)' : 'Student (Direct)';
      } else {
        recipientLabel = 'Direct Message';
      }
    } else {
      recipientLabel = n.audienceRole == 'students'
          ? (n.grade.isEmpty ? 'All Students' : n.grade)
          : n.audienceRole == 'teachers'
              ? 'All Teachers'
              : 'Everyone';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline)),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: v.color.withValues(alpha: 0.12),
                borderRadius: AbmTokens.br8),
            child: Icon(v.icon, size: 18, color: v.color),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(n.title,
                          style: AbmType.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (n.isDirectMessage) ...[
                      const SizedBox(width: AbmTokens.s8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AbmTokens.s8, vertical: 2),
                        decoration: const BoxDecoration(
                          color: AbmTokens.goldSoft,
                          borderRadius: AbmTokens.brFull,
                        ),
                        child: Text('1-to-1',
                            style: AbmType.tiny.copyWith(
                                color: AbmTokens.gold,
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    'To: $recipientLabel',
                    if (n.createdAt != null) DateFormat('dd MMM').format(n.createdAt!.toLocal()),
                    if (n.readCount > 0) 'Seen (${n.readCount})',
                  ].join('  ·  '),
                  style: AbmType.tiny,
                ),
              ],
            ),
          ),
          AbmIconButton(
            icon: LucideIcons.trash2,
            tooltip: 'Delete notification',
            color: AbmTokens.danger,
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await confirmActionDialog(
                context,
                title: 'Delete Notification',
                message: 'Delete "${n.title}"? This cannot be undone.',
                icon: LucideIcons.trash2,
              );
              if (!ok) return;
              try {
                await ref.read(notificationRepositoryProvider).delete(n.id);
                ref.invalidate(adminNotificationsProvider);
                ref.invalidate(myNotificationsProvider);
                messenger.showSnackBar(const SnackBar(content: Text('Notification deleted.')));
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(bottom: AbmTokens.s8),
        child: Text(s, style: AbmType.name),
      );

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AbmTokens.fill,
        border: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.brand)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      );
}
