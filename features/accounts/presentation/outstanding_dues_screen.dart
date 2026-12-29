import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// ─── Models ────────────────────────────────────────────────────────────────────

class _DueStudent {
  final String studentId;
  final String fullName;
  final String classroom;
  final String guardianName;
  final String guardianContact;
  final String? photoUrl;
  final String monthLabel;
  final double totalDue;
  final double totalPaid;
  final double balance;
  final String status;

  const _DueStudent({
    required this.studentId,
    required this.fullName,
    required this.classroom,
    required this.guardianName,
    required this.guardianContact,
    required this.photoUrl,
    required this.monthLabel,
    required this.totalDue,
    required this.totalPaid,
    required this.balance,
    required this.status,
  });

  factory _DueStudent.fromJson(Map<String, dynamic> j) => _DueStudent(
        studentId: (j['studentId'] as String?) ?? (j['_id'] as String?) ?? '',
        fullName: j['fullName'] as String? ?? '',
        classroom: j['classroom'] as String? ?? '',
        guardianName: j['guardianName'] as String? ?? '',
        guardianContact: j['guardianContact'] as String? ?? '',
        photoUrl: j['photoUrl'] as String?,
        monthLabel: j['monthLabel'] as String? ?? '',
        totalDue: (j['totalDue'] as num?)?.toDouble() ?? 0,
        totalPaid: (j['totalPaid'] as num?)?.toDouble() ?? 0,
        balance: (j['balance'] as num?)?.toDouble() ?? 0,
        status: j['status'] as String? ?? 'Pending',
      );
}

class _DuesSummary {
  final double totalOutstanding;
  final double totalCollected;
  final int studentsWithDues;
  final int totalStudents;
  final List<_DueStudent> students;

  const _DuesSummary({
    required this.totalOutstanding,
    required this.totalCollected,
    required this.studentsWithDues,
    required this.totalStudents,
    required this.students,
  });
}

// ─── Provider ──────────────────────────────────────────────────────────────────

class _DuesParams {
  const _DuesParams({required this.instituteId, required this.month});
  final String instituteId;
  final String month;
  
  @override
  bool operator ==(Object other) =>
      other is _DuesParams &&
      instituteId == other.instituteId &&
      month == other.month;
      
  @override
  int get hashCode => Object.hash(instituteId, month);
}

final _outstandingDuesProvider = FutureProvider.autoDispose.family<_DuesSummary, _DuesParams>((ref, params) async {
  final dio = ref.read(dioProvider);
  final response = await dio.get('/accounts/outstanding-dues', queryParameters: {
    if (params.instituteId.isNotEmpty) 'instituteId': params.instituteId,
    'month': params.month,
  });
  final data = response.data as Map<String, dynamic>;
  final summary = data['summary'] as Map<String, dynamic>;
  final rawStudents = (data['students'] as List?) ?? [];
  return _DuesSummary(
    totalOutstanding: (summary['totalOutstanding'] as num?)?.toDouble() ?? 0,
    totalCollected: (summary['totalCollected'] as num?)?.toDouble() ?? 0,
    studentsWithDues: (summary['studentsWithDues'] as int?) ?? 0,
    totalStudents: (summary['totalStudents'] as int?) ?? 0,
    students: rawStudents.map((e) => _DueStudent.fromJson(e as Map<String, dynamic>)).toList(),
  );
});

// ─── Screen ─────────────────────────────────────────────────────────────────────

class OutstandingDuesScreen extends ConsumerStatefulWidget {
  const OutstandingDuesScreen({super.key});

  @override
  ConsumerState<OutstandingDuesScreen> createState() => _OutstandingDuesScreenState();
}

class _OutstandingDuesScreenState extends ConsumerState<OutstandingDuesScreen> {
  String _search = '';
  DateTime _selectedDate = DateTime.now();
  
  String get _monthKey => "${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}";
  String get _monthLabel => "${_monthNames[_selectedDate.month - 1]} ${_selectedDate.year}";
  
  static const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  @override
  Widget build(BuildContext context) {
    final institute = ref.watch(selectedInstituteProvider);
    final asyncData = ref.watch(_outstandingDuesProvider(_DuesParams(
      instituteId: institute.id,
      month: _monthKey,
    )));

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AbmTopBar(
                  title: 'Outstanding Dues',
                  actions: [
                    AbmIconButton(
                      icon: LucideIcons.bellRing,
                      tooltip: 'Send fee reminders',
                      onTap: _sendFeeReminders,
                    ),
                    asyncData.whenData((data) => AbmIconButton(
                          icon: LucideIcons.download,
                          tooltip: 'Export PDF',
                          onTap: () => _exportPdf(data),
                        )).value ?? const SizedBox.shrink(),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AbmPressable(
                      onTap: _pickMonth,
                      borderRadius: AbmTokens.brFull,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                        decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.brFull),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.calendar, size: 16, color: AbmTokens.ink),
                            const SizedBox(width: AbmTokens.s8),
                            Text(_monthLabel, style: AbmType.name),
                            const SizedBox(width: AbmTokens.s4),
                            const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const AbmHairline(),
              ],
            ),
          ),
          Expanded(
            child: asyncData.when(
              loading: () => const AbmListSkeleton(),
              error: (e, _) => AbmError(message: friendlyErrorMessage(e)),
              data: (data) => _buildBody(context, data),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, _DuesSummary data) {
    final filtered = data.students.where((s) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return s.fullName.toLowerCase().contains(q) ||
          s.classroom.toLowerCase().contains(q) ||
          s.guardianName.toLowerCase().contains(q) ||
          s.guardianContact.replaceAll(' ', '').contains(q.replaceAll(' ', ''));
    }).toList();

    // Group children by their parent's contact so a parent with 2+ enrolled
    // children can get one consolidated invoice.
    final families = <String, List<_DueStudent>>{};
    for (final s in data.students) {
      final key = s.guardianContact.replaceAll(' ', '');
      if (key.isNotEmpty) (families[key] ??= []).add(s);
    }
    List<_DueStudent> familyOf(_DueStudent s) => families[s.guardianContact.replaceAll(' ', '')] ?? [s];

    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = constraints.maxWidth < 600 ? AbmTokens.s16 : AbmTokens.s24;
        final isWide = constraints.maxWidth > 600;
        final cards = [
          _SummaryCard(
            title: 'Total Outstanding',
            value: sar(data.totalOutstanding),
            icon: LucideIcons.alertCircle,
            color: AbmTokens.danger,
          ),
          _SummaryCard(
            title: 'Students with Dues',
            value: '${data.studentsWithDues}',
            icon: LucideIcons.users,
            color: AbmTokens.warning,
          ),
          _SummaryCard(
            title: 'Total Collected',
            value: sar(data.totalCollected),
            icon: LucideIcons.checkCircle,
            color: AbmTokens.success,
          ),
        ];

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isWide)
                      Row(
                        children: cards
                            .expand((c) => [Expanded(child: c), const Gap(AbmTokens.s16)])
                            .toList()
                          ..removeLast(),
                      )
                    else
                      Column(
                        children: cards
                            .expand((c) => [c, const Gap(AbmTokens.s12)])
                            .toList()
                          ..removeLast(),
                      ),
                    const Gap(AbmTokens.s24),
                    Container(
                      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        style: AbmType.body,
                        decoration: InputDecoration(
                          hintText: 'Search by name, class or guardian...',
                          hintStyle: AbmType.body.copyWith(color: AbmTokens.muted),
                          prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: 14),
                        ),
                      ),
                    ),
                    const Gap(AbmTokens.s16),
                    Text('${filtered.length} Students with Outstanding Fees', style: AbmType.section),
                    const Gap(AbmTokens.s12),
                  ],
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  child: AbmEmpty(
                    icon: LucideIcons.checkCircle2,
                    title: _search.isEmpty ? 'All fees are cleared! 🎉' : 'No matching students found',
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, pad),
                sliver: SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final fam = familyOf(filtered[index]);
                    return _DueCard(
                      student: filtered[index],
                      onTap: () => context.push(RouteNames.accounts),
                      onFamilyInvoice: fam.length >= 2 ? () => _familyInvoice(fam) : null,
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _exportPdf(_DuesSummary data) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Outstanding Dues Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Total Outstanding: SAR ${data.totalOutstanding.toStringAsFixed(2)}'),
          pw.Text('Students with Dues: ${data.studentsWithDues}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['Name', 'Class', 'Guardian', 'Due', 'Paid', 'Balance', 'Status'],
            data: data.students.map((s) => [
              s.fullName,
              s.classroom,
              s.guardianName,
              'SAR ${s.totalDue.toStringAsFixed(0)}',
              'SAR ${s.totalPaid.toStringAsFixed(0)}',
              'SAR ${s.balance.toStringAsFixed(0)}',
              s.status,
            ]).toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  /// One consolidated invoice for a parent with several enrolled children —
  /// each child's dues listed, with a family grand total.
  Future<void> _familyInvoice(List<_DueStudent> family) async {
    final parent = family.first;
    final grandTotal = family.fold<double>(0, (s, c) => s + c.balance);
    final pdf = pw.Document();
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Center(
            child: pw.Column(children: [
              pw.Text('ANAS BIN MALIK MADRASA', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16)),
              pw.SizedBox(height: 4),
              pw.Text('FAMILY FEE INVOICE', style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600)),
            ]),
          ),
          pw.SizedBox(height: 14),
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Text('Guardian: ${parent.guardianName}', style: const pw.TextStyle(fontSize: 11)),
          if (parent.guardianContact.isNotEmpty)
            pw.Text('Contact: ${parent.guardianContact}', style: const pw.TextStyle(fontSize: 11)),
          pw.Text('Children enrolled: ${family.length}', style: const pw.TextStyle(fontSize: 11)),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: ['Student', 'Class', 'Month', 'Balance (SAR)'],
            cellStyle: const pw.TextStyle(fontSize: 10),
            headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
            cellAlignments: {3: pw.Alignment.centerRight},
            data: family
                .map((c) => [c.fullName, c.classroom, c.monthLabel, c.balance.toStringAsFixed(0)])
                .toList(),
          ),
          pw.SizedBox(height: 12),
          pw.Divider(thickness: 1.2),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Grand Total', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
              pw.Text('SAR ${grandTotal.toStringAsFixed(0)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Center(
            child: pw.Text('Please clear the total at the office. JazakAllah khair.',
                style: pw.TextStyle(fontStyle: pw.FontStyle.italic, color: PdfColors.grey600, fontSize: 10)),
          ),
        ],
      ),
    ));
    await Printing.layoutPdf(
      onLayout: (_) => pdf.save(),
      name: 'FamilyInvoice_${parent.guardianName.replaceAll(RegExp(r'[^A-Za-z0-9]'), '')}.pdf',
    );
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_selectedDate.year, _selectedDate.month, 1),
      firstDate: DateTime(2023),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Select Month',
    );
    if (picked != null) {
      final newMonth = DateTime(picked.year, picked.month, 1);
      if (newMonth.year != _selectedDate.year || newMonth.month != _selectedDate.month) {
        setState(() {
          _selectedDate = newMonth;
        });
      }
    }
  }

  /// Generate a personal in-app fee-due notice for every student who still owes
  /// for the selected month. Confirms first (it fans out to many students) and
  /// is idempotent server-side, so a re-run only notifies newly-due students.
  Future<void> _sendFeeReminders() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send fee reminders?'),
        content: Text('Each student with a pending balance for $_monthLabel will get an in-app fee-due notification.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Send')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ref.read(notificationRepositoryProvider).sendFeeReminders(month: _monthKey);
      final created = res['created'] ?? 0;
      final skipped = res['skipped'] ?? 0;
      messenger.showSnackBar(SnackBar(content: Text('Fee reminders: $created sent, $skipped already notified.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Failed to send reminders. ${friendlyErrorMessage(e)}')));
    }
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.value, required this.icon, required this.color});
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
            child: Icon(icon, color: color, size: 20),
          ),
          const Gap(AbmTokens.s12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AbmType.title, maxLines: 1),
          ),
          const Gap(AbmTokens.s4),
          Text(title, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _DueCard extends StatelessWidget {
  const _DueCard({required this.student, required this.onTap, this.onFamilyInvoice});
  final _DueStudent student;
  final VoidCallback onTap;
  final VoidCallback? onFamilyInvoice;

  @override
  Widget build(BuildContext context) {
    final isPending = student.status == 'Pending';
    final statusColor = isPending ? AbmTokens.danger : AbmTokens.warning;

    return AbmPressable(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: AbmTokens.s12),
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: AbmTokens.hairAll,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          // Tighten: cluster the row content so the balance/status don't strand
          // far from the student's name on wide monitors.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
            child: Row(
          children: [
            AbmAvatar(
              name: student.fullName,
              photoUrl: student.photoUrl,
              radius: 24,
              tint: statusColor,
            ),
            const Gap(AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(student.fullName, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('${student.classroom} • ${student.monthLabel}', style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('Guardian: ${student.guardianName}', style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Gap(AbmTokens.s8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(sar(student.balance), style: AbmType.name.copyWith(color: statusColor)),
                const Gap(AbmTokens.s4),
                AbmStatusPill(label: student.status, color: statusColor),
                if (onFamilyInvoice != null) ...[
                  const Gap(AbmTokens.s8),
                  AbmPressable(
                    onTap: onFamilyInvoice,
                    semanticLabel: 'Family invoice',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.users, size: 13, color: AbmTokens.brand),
                        const Gap(AbmTokens.s4),
                        Text('Family invoice',
                            style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
            ),
          ),
      ),
    );
  }
}
