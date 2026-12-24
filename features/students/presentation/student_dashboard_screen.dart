import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/institute_time.dart';
import 'package:abm_madrasa/features/timetable/presentation/planner_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

class StudentDashboardScreen extends ConsumerWidget {
  const StudentDashboardScreen({super.key, this.studentId, this.classroom});

  final String? studentId;
  final String? classroom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = instituteToday();
    final provider = studentScheduleProvider(studentId: studentId, classroom: classroom, date: today);
    final async = ref.watch(provider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Today’s Timetable',
        subtitle: DateFormat('EEEE, dd MMMM yyyy').format(today),
        showBack: true,
      ),
      body: async.when(
        loading: () => const AbmListSkeleton(rows: 6),
        error: (e, _) => AbmError(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(provider),
        ),
        data: (periods) {
          if (periods.isEmpty) {
            return const AbmEmpty(
              icon: LucideIcons.coffee,
              title: 'No classes scheduled today',
            );
          }
          return RefreshIndicator(
            color: AbmTokens.brand,
            onRefresh: () async => ref.invalidate(provider),
            child: ListView.builder(
              padding: const EdgeInsets.all(AbmTokens.s16),
              itemCount: periods.length,
              itemBuilder: (_, i) {
                final p = periods[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: AbmTokens.s12),
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  decoration: BoxDecoration(
                    color: AbmTokens.canvas,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AbmTokens.brand.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Text('${p.period}', style: AbmType.name.copyWith(color: AbmTokens.brand)),
                      ),
                      const SizedBox(width: AbmTokens.s16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(p.subjectName, style: AbmType.name),
                            if (p.teacherName != null) ...[
                              const SizedBox(height: 2),
                              Text(p.teacherName!, style: AbmType.secondary),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Text(
                        p.startTime.isEmpty ? '' : '${p.startTime} - ${p.endTime}',
                        style: AbmType.tiny.copyWith(color: AbmTokens.brand),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
