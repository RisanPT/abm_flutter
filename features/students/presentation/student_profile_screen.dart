import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/features/accounts/presentation/finance_controller.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/features/students/presentation/student_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

/// Student profile — redesigned (Phase 2). A profile header (avatar, name,
/// class·shift), two numbers, then flat, hairline-separated facts and actions.
/// Same data/logic: [studentDetailsProvider], [studentAccountDetailsProvider],
/// and the unchanged activate/delete, call, message and ID-card methods.
class StudentProfileScreen extends ConsumerWidget {
  final String studentId;
  final StudentModel? initialStudent;

  const StudentProfileScreen({
    super.key,
    required this.studentId,
    this.initialStudent,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStudent = ref.watch(studentDetailsProvider(studentId));

    return asyncStudent.when(
      data: (student) => _StudentProfileBody(student: student),
      loading: () => initialStudent != null
          ? _StudentProfileBody(student: initialStudent!)
          : const SafeArea(
              bottom: false,
              child: Column(
                children: [
                  AbmTopBar(title: 'Student', showBack: true),
                  Expanded(child: Center(child: CircularProgressIndicator(color: AbmTokens.brand))),
                ],
              ),
            ),
      error: (error, _) => SafeArea(
        bottom: false,
        child: Column(
          children: [
            const AbmTopBar(title: 'Student', showBack: true),
            Expanded(
              child: AbmError(message: 'Unable to load student details.\n${friendlyErrorMessage(error)}'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentProfileBody extends ConsumerWidget {
  const _StudentProfileBody({required this.student});
  final StudentModel student;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feeAsync = ref.watch(studentAccountDetailsProvider(student.id));
    final feeStatus = feeAsync.maybeWhen(data: (d) => d.status, orElse: () => '…');
    final feeColor = feeAsync.maybeWhen(
      data: (d) {
        switch (d.status) {
          case 'Paid':
            return AbmTokens.success;
          case 'Partially Paid':
            return AbmTokens.warning;
          default:
            return AbmTokens.danger;
        }
      },
      orElse: () => AbmTokens.muted,
    );

    final subtitle =
        'Class ${student.classroom.isNotEmpty ? student.classroom : '—'} · ${student.shift?.isNotEmpty == true ? student.shift! : 'No shift'}';

    final header = AbmProfileHeader(
      name: student.fullName,
      subtitle: subtitle,
      photoUrl: student.photoUrl,
      statusChild: student.isActive
          ? null
          : const AbmStatusPill(label: 'Inactive', color: AbmTokens.muted, icon: LucideIcons.userX),
      stats: [
        AbmStat(value: '${(student.attendancePercentage ?? 0).toInt()}%', label: 'Attendance'),
        AbmStat(
          value: feeStatus,
          label: 'Fee status',
          color: feeColor,
          onTap: () => context.go('${RouteNames.accounts}?studentId=${student.id}'),
        ),
      ],
      primaryLabel: 'Fees & collection',
      onPrimary: () => context.go('${RouteNames.accounts}?studentId=${student.id}'),
      secondaryLabel: 'Call parent',
      onSecondary: () => _callParent(context),
    );

    final body = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: AbmTokens.s32),
      children: [
        header,
        const AbmHairline(),

        // Concise Pending Fees Summary Card (Req #4)
        _PendingFeesSummaryCard(studentId: student.id),
        // Compact Siblings / Family Context Panel (Req #6)
        _ProfileSiblingsCard(studentId: student.id),

        const AbmSectionHeader(title: 'Personal'),
        _Field(label: 'Admission no.', value: student.admissionNumber),
        _Field(label: 'Class', value: student.classroom.isNotEmpty ? student.classroom : '—'),
        _Field(label: 'Shift', value: student.shift?.isNotEmpty == true ? student.shift! : 'Not assigned'),
        _Field(label: 'Date of birth', value: DateFormat('dd MMM yyyy').format(student.dateOfBirth)),
        _Field(label: 'Gender', value: student.gender.name.toUpperCase()),
        _Field(label: 'Blood group', value: student.bloodGroup ?? '—'),

        const AbmSectionHeader(title: 'Guardian & contact'),
        _Field(label: 'Guardian', value: student.guardianName),
        _Field(
          label: 'Contact',
          value: student.guardianContact.isNotEmpty ? student.guardianContact : '—',
          trailing: student.guardianContact.replaceAll(RegExp(r'[^0-9]'), '').isNotEmpty
              ? _FieldAction(icon: LucideIcons.phoneCall, tooltip: 'Call guardian', onTap: () => _callParent(context))
              : null,
        ),
        _Field(label: 'Address', value: student.address.isNotEmpty ? student.address : '—'),

        const AbmSectionHeader(title: 'Parent identification'),
        _Field(label: 'Passport ID', value: student.parentPassportId?.isNotEmpty == true ? student.parentPassportId! : 'Not provided'),
        _Field(label: 'Iqama ID', value: student.parentIqamaId?.isNotEmpty == true ? student.parentIqamaId! : 'Not provided'),

        const AbmSectionHeader(title: 'Transportation'),
        _Field(
          label: 'Status',
          value: student.needsTransportation ? 'Opted in' : 'Opted out',
          valueColor: student.needsTransportation ? AbmTokens.success : AbmTokens.muted,
        ),
        if (student.needsTransportation)
          _Field(label: 'Monthly fee', value: 'SAR ${student.transportationFee.toStringAsFixed(2)}'),

        const SizedBox(height: AbmTokens.s24),
        Padding(
          padding: AbmTokens.screenPad,
          child: Column(
            children: [
              AbmButton(
                label: 'Message parent',
                icon: LucideIcons.messageCircle,
                kind: AbmButtonKind.secondary,
                expand: true,
                onPressed: () => _messageParent(context),
              ),
              const SizedBox(height: AbmTokens.s12),
              AbmButton(
                label: 'Download ID card',
                icon: LucideIcons.download,
                kind: AbmButtonKind.secondary,
                expand: true,
                onPressed: () => _downloadIdCard(context),
              ),
            ],
          ),
        ),
      ],
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          AbmTopBar(
            title: student.fullName,
            showBack: true,
            actions: [
              AbmIconButton(
                icon: LucideIcons.edit3,
                tooltip: 'Edit',
                onTap: () => context.push('${RouteNames.editStudent}/${student.id}', extra: student),
              ),
              AbmIconButton(
                icon: LucideIcons.moreVertical,
                tooltip: 'More actions',
                onTap: () => _openMore(context, ref),
              ),
            ],
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm), child: body),
            ),
          ),
        ],
      ),
    );
  }

  void _openMore(BuildContext context, WidgetRef ref) {
    showAbmSheet(
      context,
      title: student.fullName,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AbmListRow(
            leading: const Icon(LucideIcons.edit3, size: 22, color: AbmTokens.ink),
            title: 'Edit student',
            onTap: () {
              Navigator.pop(context);
              context.push('${RouteNames.editStudent}/${student.id}', extra: student);
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: Icon(student.isActive ? LucideIcons.userX : LucideIcons.userCheck, size: 22, color: AbmTokens.ink),
            title: student.isActive ? 'Deactivate student' : 'Reactivate student',
            onTap: () {
              Navigator.pop(context);
              _confirmToggleActive(context, ref);
            },
          ),
          const AbmHairline(indent: 52),
          AbmListRow(
            leading: const Icon(LucideIcons.trash2, size: 22, color: AbmTokens.danger),
            title: 'Delete student',
            onTap: () {
              Navigator.pop(context);
              _confirmDelete(context, ref);
            },
          ),
        ],
      ),
    );
  }

  // Dial the parent's phone number using tel: URI.
  Future<void> _callParent(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final raw = student.guardianContact.trim();
    final digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.replaceAll('+', '').isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('No parent phone number is on file.')));
      return;
    }
    final uri = Uri(scheme: 'tel', path: digits);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Could not open phone dialer.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  // Open WhatsApp to the parent's number on file.
  Future<void> _messageParent(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final digits = student.guardianContact.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('No parent contact is on file for this student.')));
      return;
    }
    final uri = Uri.parse('https://wa.me/$digits');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Could not open WhatsApp.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  // Generate and share/print a simple student ID card.
  Future<void> _downloadIdCard(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doc = pw.Document();
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a6.landscape,
          build: (_) => pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColor.fromInt(0xFF1B3D2F), width: 2),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Anas Bin Malik Madrasa',
                    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF1B3D2F))),
                pw.Text('Student Identity Card', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                pw.Divider(color: PdfColor.fromInt(0xFFB8860B)),
                pw.SizedBox(height: 6),
                _idRow('Name', student.fullName),
                _idRow('Student ID', student.admissionNumber),
                _idRow('Class', student.classroom),
                _idRow('Shift', student.shift?.isNotEmpty == true ? student.shift! : 'Not Assigned'),
                _idRow('Guardian Contact', student.guardianContact),
              ],
            ),
          ),
        ),
      );
      await Printing.layoutPdf(onLayout: (_) => doc.save());
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  static pw.Widget _idRow(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(children: [
          pw.SizedBox(
            width: 100,
            child: pw.Text('$label:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ),
          pw.Expanded(child: pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold))),
        ]),
      );

  Future<void> _confirmToggleActive(BuildContext context, WidgetRef ref) async {
    final deactivating = student.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(deactivating ? 'Deactivate Student' : 'Reactivate Student'),
        content: Text(deactivating
            ? '${student.fullName} will be marked inactive and hidden from active lists, counts and attendance. You can reactivate anytime.'
            : 'Reactivate ${student.fullName} and include them in active lists again?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: deactivating ? Colors.orange.shade700 : Colors.green),
            child: Text(deactivating ? 'Deactivate' : 'Reactivate', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(studentControllerProvider.notifier).setActive(student.id, !student.isActive);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(deactivating ? 'Student deactivated' : 'Student reactivated')),
          );
          context.go(RouteNames.students);
        }
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Student'),
        content: Text('Are you sure you want to delete ${student.fullName}? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(studentControllerProvider.notifier).deleteStudent(student.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student deleted successfully')));
          context.go(RouteNames.students);
        }
      } catch (e) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }
}

/// A flat label/value fact row, hairline-separated by stacking.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.valueColor, this.trailing});
  final String label;
  final String value;
  final Color? valueColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: AbmTokens.rowMin),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: const BoxDecoration(border: AbmTokens.hairTop),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 128, child: Text(label, style: AbmType.secondary)),
          const SizedBox(width: AbmTokens.s12),
          Expanded(child: Text(value, style: AbmType.body.copyWith(color: valueColor))),
          if (trailing != null) ...[const SizedBox(width: AbmTokens.s8), trailing!],
        ],
      ),
    );
  }
}

class _FieldAction extends StatelessWidget {
  const _FieldAction({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: AbmPressable(
        onTap: onTap,
        semanticLabel: tooltip,
        child: SizedBox(width: 28, height: 28, child: Icon(icon, size: 18, color: AbmTokens.success)),
      ),
    );
  }
}

/// Concise pending-fees card displaying total due, advance balance, and pending months.
class _PendingFeesSummaryCard extends ConsumerWidget {
  const _PendingFeesSummaryCard({required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledgerAsync = ref.watch(feeLedgerProvider(studentId));

    return ledgerAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (ledger) {
        final pendingMonths = ledger.months
            .where((m) => !m.waived && m.balance > 0)
            .toList();
        final cleared = ledger.totalOutstanding <= 0 && pendingMonths.isEmpty;

        return Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, 0),
          child: Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: BoxDecoration(
              color: cleared ? AbmTokens.successSoft : AbmTokens.warningSoft,
              borderRadius: AbmTokens.br12,
              border: Border.all(
                color: (cleared ? AbmTokens.success : AbmTokens.warning).withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      cleared ? LucideIcons.checkCircle2 : LucideIcons.wallet,
                      size: 16,
                      color: cleared ? AbmTokens.success : AbmTokens.warning,
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Text(
                        cleared
                            ? 'All Fees Cleared'
                            : 'Pending Fees · ${sar(ledger.totalOutstanding.toDouble())}',
                        style: AbmType.name.copyWith(
                          color: cleared ? AbmTokens.success : AbmTokens.danger,
                        ),
                      ),
                    ),
                    if (!cleared)
                      AbmButton(
                        label: 'Collect',
                        kind: AbmButtonKind.text,
                        icon: LucideIcons.creditCard,
                        onPressed: () => context.go('${RouteNames.accounts}?studentId=$studentId'),
                      ),
                  ],
                ),
                if (ledger.advanceBalance > 0) ...[
                  const SizedBox(height: AbmTokens.s4),
                  Text(
                    'Advance credit: ${sar(ledger.advanceBalance.toDouble())}',
                    style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w600),
                  ),
                ],
                if (pendingMonths.isNotEmpty) ...[
                  const SizedBox(height: AbmTokens.s8),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: pendingMonths.map((m) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AbmTokens.canvas,
                          borderRadius: AbmTokens.br8,
                          border: AbmTokens.hairAll,
                        ),
                        child: Text(
                          '${m.monthLabel} · ${sar(m.balance.toDouble())}',
                          style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, color: AbmTokens.ink),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Compact siblings / family context panel showing linked siblings and quick navigation.
class _ProfileSiblingsCard extends ConsumerWidget {
  const _ProfileSiblingsCard({required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sibsAsync = ref.watch(studentSiblingsProvider(studentId));

    return sibsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (siblings) {
        if (siblings.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 0),
          child: Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br12,
              border: AbmTokens.hairAll,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.users, size: 16, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Text(
                        'Family / Siblings (${siblings.length})',
                        style: AbmType.name.copyWith(color: AbmTokens.brand),
                      ),
                    ),
                    AbmButton(
                      label: 'Family Fees',
                      kind: AbmButtonKind.text,
                      icon: LucideIcons.arrowUpRight,
                      onPressed: () => context.push(RouteNames.familyFees),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s8),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s8,
                  children: siblings.map((sib) {
                    final cleared = sib.balance <= 0;
                    final statusColor = cleared ? AbmTokens.success : AbmTokens.warning;
                    return InkWell(
                      onTap: () => context.push('${RouteNames.studentProfile}/${sib.id}'),
                      borderRadius: AbmTokens.br8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                        decoration: BoxDecoration(
                          color: AbmTokens.canvas,
                          borderRadius: AbmTokens.br8,
                          border: AbmTokens.hairAll,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AbmAvatar(name: sib.fullName, photoUrl: sib.photoUrl, radius: 13),
                            const SizedBox(width: AbmTokens.s8),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sib.fullName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.ink),
                                  ),
                                  Text(
                                    '${sib.classroom}${sib.shift.isNotEmpty ? ' • ${sib.shift}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AbmType.tiny,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.12),
                                borderRadius: AbmTokens.br8,
                              ),
                              child: Text(
                                cleared ? 'Paid' : 'Due ${sar(sib.balance)}',
                                style: AbmType.tiny.copyWith(color: statusColor, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
