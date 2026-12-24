import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

// ─── Model ─────────────────────────────────────────────────────────────────────

class _PortalData {
  final Map<String, dynamic> student;
  final List<dynamic> finance;
  final List<dynamic> reports;
  final List<dynamic> attendance;
  const _PortalData({
    required this.student,
    required this.finance,
    required this.reports,
    required this.attendance,
  });
}

// ─── Provider ──────────────────────────────────────────────────────────────────

final _portalProvider = FutureProvider.family<_PortalData, String>((ref, studentId) async {
  final dio = ref.read(dioProvider);
  final response = await dio.get('/students/public-portal/$studentId');
  final data = response.data as Map<String, dynamic>;
  return _PortalData(
    student: data['student'] as Map<String, dynamic>,
    finance: (data['finance'] as List?) ?? [],
    reports: (data['reports'] as List?) ?? [],
    attendance: (data['attendance'] as List?) ?? [],
  );
});

// ─── Shared field decoration ─────────────────────────────────────────────────────

InputDecoration _portalFieldDec(String hint, {Widget? prefixIcon}) => InputDecoration(
      hintText: hint,
      hintStyle: AbmType.body.copyWith(color: AbmTokens.muted),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AbmTokens.fill,
      contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        borderSide: const BorderSide(color: AbmTokens.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AbmTokens.r12),
        borderSide: const BorderSide(color: AbmTokens.brand, width: 1.5),
      ),
    );

// ─── Screen ────────────────────────────────────────────────────────────────────

class ParentPortalScreen extends ConsumerStatefulWidget {
  const ParentPortalScreen({super.key});

  @override
  ConsumerState<ParentPortalScreen> createState() => _ParentPortalScreenState();
}

class _ParentPortalScreenState extends ConsumerState<ParentPortalScreen> {
  final _idController = TextEditingController();
  String? _searchedId;
  bool _hasSearched = false;

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  void _search() {
    final id = _idController.text.trim();
    if (id.isEmpty) return;
    setState(() {
      _searchedId = id;
      _hasSearched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 168,
            pinned: true,
            backgroundColor: AbmTokens.brand,
            foregroundColor: AbmTokens.onBrand,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                color: AbmTokens.brand,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(AbmTokens.s24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(AbmTokens.s12),
                              decoration: BoxDecoration(
                                color: AbmTokens.onBrand.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(AbmTokens.r12),
                              ),
                              child: const Icon(LucideIcons.bookOpen, color: AbmTokens.onBrand, size: 26),
                            ),
                            const SizedBox(width: AbmTokens.s16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Parent Portal',
                                      style: AbmType.title.copyWith(color: AbmTokens.onBrand)),
                                  Text('Anas Bin Malik Madrasa',
                                      style: AbmType.body
                                          .copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.85))),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(AbmTokens.s24),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Search card
                      Container(
                        padding: const EdgeInsets.all(AbmTokens.s24),
                        decoration: BoxDecoration(
                          color: AbmTokens.canvas,
                          borderRadius: BorderRadius.circular(AbmTokens.r20),
                          border: Border.all(color: AbmTokens.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("Track Your Child's Progress", style: AbmType.section),
                            const SizedBox(height: AbmTokens.s4),
                            Text(
                              'Enter the student ID provided at admission to view attendance, fees and reports.',
                              style: AbmType.secondary,
                            ),
                            const SizedBox(height: AbmTokens.s24),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _idController,
                                    onSubmitted: (_) => _search(),
                                    style: AbmType.body,
                                    decoration: _portalFieldDec(
                                      'Enter Student ID (e.g. S1001)',
                                      prefixIcon: const Icon(LucideIcons.search,
                                          size: 20, color: AbmTokens.muted),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AbmTokens.s12),
                                AbmButton(label: 'Search', onPressed: _search),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AbmTokens.s24),
                      if (_hasSearched && _searchedId != null)
                        _PortalResults(studentId: _searchedId!)
                      else
                        const _InfoCards(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCards extends StatelessWidget {
  const _InfoCards();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: const [
        SizedBox(height: AbmTokens.s8),
        Row(
          children: [
            Expanded(
                child: _InfoTile(
                    icon: LucideIcons.calendarCheck2,
                    label: 'Attendance',
                    desc: 'Daily attendance records',
                    color: AbmTokens.brand)),
            SizedBox(width: AbmTokens.s16),
            Expanded(
                child: _InfoTile(
                    icon: LucideIcons.wallet,
                    label: 'Fee Status',
                    desc: 'Monthly payment history',
                    color: AbmTokens.success)),
          ],
        ),
        SizedBox(height: AbmTokens.s16),
        Row(
          children: [
            Expanded(
                child: _InfoTile(
                    icon: LucideIcons.fileBarChart,
                    label: 'Progress',
                    desc: 'Academic reports & grades',
                    color: AbmTokens.gold)),
            SizedBox(width: AbmTokens.s16),
            Expanded(
                child: _InfoTile(
                    icon: LucideIcons.user,
                    label: 'Profile',
                    desc: 'Student information',
                    color: AbmTokens.warning)),
          ],
        ),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String desc;
  final Color color;
  const _InfoTile({required this.icon, required this.label, required this.desc, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: AbmTokens.s12),
          Text(label, style: AbmType.name),
          const SizedBox(height: AbmTokens.s4),
          Text(desc, style: AbmType.secondary),
        ],
      ),
    );
  }
}

// ─── Results Widget ─────────────────────────────────────────────────────────────

class _PortalResults extends ConsumerWidget {
  const _PortalResults({required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(_portalProvider(studentId));

    return asyncData.when(
      loading: () => const AbmListSkeleton(rows: 4),
      error: (e, _) {
        if (e.toString().contains('404')) {
          return const AbmEmpty(
            icon: LucideIcons.userX,
            title: 'Student not found',
            message: 'Please check the Student ID and try again.',
          );
        }
        return AbmError(
          message: 'Could not load the portal. Please try again.',
          onRetry: () => ref.invalidate(_portalProvider(studentId)),
        );
      },
      data: (data) => Column(
        children: [
          _StudentCard(student: data.student),
          const SizedBox(height: AbmTokens.s16),
          _AttendanceCard(records: data.attendance),
          const SizedBox(height: AbmTokens.s16),
          _FeeCard(records: data.finance),
          const SizedBox(height: AbmTokens.s16),
          _ReportsCard(reports: data.reports),
        ],
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  const _StudentCard({required this.student});
  final Map<String, dynamic> student;

  @override
  Widget build(BuildContext context) {
    final photoUrl = student['photoUrl'] as String?;
    final name = student['fullName'] as String? ?? 'Unknown';
    final grade = student['grade'] as String? ?? '';
    final admNo = student['studentId'] as String? ?? '';
    final guardian = student['guardianName'] as String? ?? '';

    final shift = student['shift'] as String? ?? '';
    final gradeShift = [
      if (grade.isNotEmpty) grade,
      if (shift.isNotEmpty) shift,
      if (admNo.isNotEmpty) '#$admNo',
    ].join(' • ');

    // Reflect the student's REAL status, defaulting to active only when the field
    // is genuinely absent — never show a deactivated student as "Active".
    final isActive = student['isActive'] != false;

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          AbmAvatar(name: name, photoUrl: photoUrl, radius: 30),
          const SizedBox(width: AbmTokens.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AbmType.section),
                if (gradeShift.isNotEmpty) ...[
                  const SizedBox(height: AbmTokens.s4),
                  Text(gradeShift, style: AbmType.secondary),
                ],
                if (guardian.isNotEmpty)
                  Text('Guardian: $guardian', style: AbmType.secondary),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s8),
          AbmStatusPill(
            label: isActive ? 'Active' : 'Inactive',
            color: isActive ? AbmTokens.success : AbmTokens.muted,
          ),
        ],
      ),
    );
  }
}

class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({required this.records});
  final List<dynamic> records;

  @override
  Widget build(BuildContext context) {
    int present = 0, absent = 0, late = 0;
    for (final r in records) {
      final status = (r['status'] as String? ?? '').toLowerCase();
      if (status == 'present') {
        present++;
      } else if (status == 'absent') {
        absent++;
      } else if (status == 'late') {
        late++;
      }
    }
    final total = records.length;
    final rate = total > 0 ? (present / total * 100).toInt() : 0;

    return _SectionCard(
      icon: LucideIcons.calendarCheck2,
      title: 'Attendance (Last 30 Days)',
      iconColor: AbmTokens.brand,
      child: Column(
        children: [
          Row(
            children: [
              _StatBadge(label: 'Present', value: '$present', color: AbmTokens.success),
              const SizedBox(width: AbmTokens.s12),
              _StatBadge(label: 'Absent', value: '$absent', color: AbmTokens.danger),
              const SizedBox(width: AbmTokens.s12),
              _StatBadge(label: 'Late', value: '$late', color: AbmTokens.warning),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$rate%', style: AbmType.stat.copyWith(color: AbmTokens.brand)),
                  Text('Attendance Rate', style: AbmType.tiny),
                ],
              ),
            ],
          ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s16),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s8),
            ...records.take(5).map((r) {
              final date = r['date'] as String?;
              final status = r['status'] as String? ?? '';
              final s = status.toLowerCase();
              final color = s == 'present'
                  ? AbmTokens.success
                  : s == 'absent'
                      ? AbmTokens.danger
                      : AbmTokens.warning;
              return Padding(
                padding: const EdgeInsets.only(bottom: AbmTokens.s8),
                child: Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                    const SizedBox(width: AbmTokens.s12),
                    Text(
                      date != null
                          ? DateFormat('dd MMM').format(DateTime.tryParse(date) ?? DateTime.now())
                          : '',
                      style: AbmType.secondary,
                    ),
                    const Spacer(),
                    Text(status, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700)),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _FeeCard extends StatelessWidget {
  const _FeeCard({required this.records});
  final List<dynamic> records;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: LucideIcons.wallet,
      title: 'Fee History',
      iconColor: AbmTokens.success,
      child: records.isEmpty
          ? Text('No fee records found', style: AbmType.secondary)
          : Column(
              children: records.take(6).map<Widget>((r) {
                final label = r['monthLabel'] as String? ?? '';
                final paid = (r['totalPaid'] as num?)?.toDouble() ?? 0;
                final due = (r['totalDue'] as num?)?.toDouble() ?? 0;
                final status = r['status'] as String? ?? 'Pending';
                final isPaid = status == 'Paid';
                final color = isPaid
                    ? AbmTokens.success
                    : status == 'Partially Paid'
                        ? AbmTokens.warning
                        : AbmTokens.danger;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: AbmType.name),
                            Text(
                              'Due: SAR ${due.toStringAsFixed(0)} • Paid: SAR ${paid.toStringAsFixed(0)}',
                              style: AbmType.secondary,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      AbmStatusPill(label: status, color: color),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class _ReportsCard extends StatelessWidget {
  const _ReportsCard({required this.reports});
  final List<dynamic> reports;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      icon: LucideIcons.fileBarChart,
      title: 'Academic Progress Reports',
      iconColor: AbmTokens.gold,
      child: reports.isEmpty
          ? Text('No progress reports yet', style: AbmType.secondary)
          : Column(
              children: reports.take(5).map<Widget>((r) {
                final term = r['term'] as String? ?? '';
                final grades = (r['grades'] as List?) ?? [];
                final status = r['evaluationStatus'] as String? ?? '';
                final remarks = r['remarks'] as String? ?? '';
                final statusColor = status == 'Passed' ? AbmTokens.success : AbmTokens.danger;
                double avg = 0;
                if (grades.isNotEmpty) {
                  avg = grades.fold<double>(0.0, (s, g) => s + ((g['mark'] as num?)?.toDouble() ?? 0)) /
                      grades.length;
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: AbmTokens.s12),
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  decoration: BoxDecoration(
                    color: AbmTokens.fill,
                    borderRadius: BorderRadius.circular(AbmTokens.r12),
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(term, style: AbmType.name)),
                          if (status.isNotEmpty) AbmStatusPill(label: status, color: statusColor),
                        ],
                      ),
                      const SizedBox(height: AbmTokens.s8),
                      Text('Average: ${avg.toStringAsFixed(1)}%',
                          style: AbmType.secondary
                              .copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                      if (remarks.isNotEmpty) ...[
                        const SizedBox(height: AbmTokens.s4),
                        Text('Remarks: $remarks', style: AbmType.secondary),
                      ],
                      if (grades.isNotEmpty) ...[
                        const SizedBox(height: AbmTokens.s8),
                        Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s4,
                          children: grades.map<Widget>((g) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                              decoration: BoxDecoration(
                                color: AbmTokens.brandSoft,
                                borderRadius: BorderRadius.circular(AbmTokens.r8),
                              ),
                              child: Text('${g['subject']}: ${g['mark']}',
                                  style: AbmType.tiny
                                      .copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.icon, required this.title, required this.iconColor, required this.child});
  final IconData icon;
  final String title;
  final Color iconColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AbmTokens.r8),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text(title, style: AbmType.section),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          child,
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: AbmType.title.copyWith(color: color)),
        Text(label, style: AbmType.tiny),
      ],
    );
  }
}
