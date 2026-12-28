import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/location/location_service.dart';
import 'package:abm_madrasa/features/attendance/data/staff_checkin_repository.dart';
import 'package:abm_madrasa/features/attendance/domain/staff_checkin_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

Color _statusColor(String s) => switch (s) {
      'Present' => AbmTokens.success,
      'Late' => AbmTokens.warning,
      _ => AbmTokens.danger,
    };

class StaffCheckinScreen extends ConsumerWidget {
  const StaffCheckinScreen({super.key});

  Future<void> _checkIn(BuildContext context, WidgetRef ref, {String status = 'Present'}) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(staffCheckinRepositoryProvider);
    final instituteId = ref.read(authControllerProvider).value?.instituteId ?? '';

    // If the madrasa restricts attendance to its premises, capture the device
    // location first; the server verifies it is inside the perimeter.
    double? lat, lng;
    if (instituteId.isNotEmpty) {
      final geofence = await repo.getGeofence(instituteId);
      if (geofence.enabled) {
        messenger.showSnackBar(const SnackBar(content: Text('Checking your location…')));
        final loc = await LocationService.getCurrent();
        if (!loc.ok) {
          messenger.showSnackBar(SnackBar(
            content: Text(loc.error ?? 'Location unavailable'),
            backgroundColor: AbmTokens.danger,
          ));
          return;
        }
        lat = loc.position!.latitude;
        lng = loc.position!.longitude;
      }
    }

    try {
      await repo.checkIn(status: status, latitude: lat, longitude: lng);
      ref.invalidate(myCheckinProvider);
      messenger.showSnackBar(SnackBar(content: Text('Checked in — $status'), backgroundColor: AbmTokens.success));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(friendlyErrorMessage(e)),
        backgroundColor: AbmTokens.danger,
      ));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myCheckinProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'My Attendance',
        subtitle: DateFormat('EEEE, dd MMMM yyyy').format(DateTime.now()),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
        error: (e, _) => AbmError(
          message: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(myCheckinProvider),
        ),
        data: (s) => RefreshIndicator(
          color: AbmTokens.brand,
          onRefresh: () async => ref.invalidate(myCheckinProvider),
          child: ListView(
            padding: const EdgeInsets.only(top: AbmTokens.s16, bottom: AbmTokens.s24),
            children: [
              Padding(
                padding: AbmTokens.screenPad,
                child: _checkinCard(context, ref, s),
              ),
              const AbmSectionHeader(title: 'This month'),
              if (s.records.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
                  child: Text('No check-ins yet this month.', style: AbmType.secondary),
                )
              else
                ...s.records.map(_historyRow),
            ],
          ),
        ),
      ),
    );
  }

  Widget _checkinCard(BuildContext context, WidgetRef ref, MyCheckinSummary s) {
    if (s.checkedInToday) {
      final color = _statusColor(s.todayStatus ?? 'Present');
      return Container(
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: AbmTokens.br12,
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.checkCircle2, color: color, size: 32),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("You're checked in today", style: AbmType.name),
                  const SizedBox(height: 2),
                  Text('Marked ${s.todayStatus ?? 'Present'} · ${s.presentDays} present days this month',
                      style: AbmType.secondary),
                ],
              ),
            ),
            AbmButton(
              label: s.todayStatus == 'Late' ? 'Mark Present' : 'Mark Late',
              kind: AbmButtonKind.text,
              onPressed: () => _checkIn(context, ref, status: s.todayStatus == 'Late' ? 'Present' : 'Late'),
            ),
          ],
        ),
      );
    }

    // Not checked in yet — the big primary action.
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
          Text('You haven’t checked in today', style: AbmType.name),
          const SizedBox(height: 2),
          Text('Mark your attendance for ${DateFormat('EEE, dd MMM').format(DateTime.now())}.',
              style: AbmType.secondary),
          const SizedBox(height: AbmTokens.s16),
          AbmButton(
            label: 'Check in for today',
            icon: LucideIcons.check,
            expand: true,
            onPressed: () => _checkIn(context, ref, status: 'Present'),
          ),
          const SizedBox(height: AbmTokens.s8),
          Center(
            child: AbmButton(
              label: 'Check in as Late',
              kind: AbmButtonKind.text,
              onPressed: () => _checkIn(context, ref, status: 'Late'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyRow(StaffCheckin r) {
    final color = _statusColor(r.status);
    return Container(
      constraints: const BoxConstraints(minHeight: AbmTokens.rowMin),
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: const BoxDecoration(border: AbmTokens.hairTop),
      child: Align(
        alignment: Alignment.centerLeft,
        // Tighten: keep the date and status a comfortable distance apart on
        // wide monitors instead of stranding the pill at the far edge.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
          child: Row(
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Text(DateFormat('EEEE, dd MMM').format(r.date), style: AbmType.body),
          ),
          AbmStatusPill.status(r.status),
        ],
      ),
        ),
      ),
    );
  }
}
