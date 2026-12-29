import 'dart:convert';
import 'dart:io';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/web_download.dart';
import 'package:abm_madrasa/features/backup/data/backup_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// IT-Admin data backup: exports every collection as one JSON file, and runs
/// automatically once a month (when this month's backup hasn't been taken yet).
class DataBackupScreen extends ConsumerStatefulWidget {
  const DataBackupScreen({super.key});

  @override
  ConsumerState<DataBackupScreen> createState() => _DataBackupScreenState();
}

class _DataBackupScreenState extends ConsumerState<DataBackupScreen> {
  bool _busy = false;
  bool _autoChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoBackup());
  }

  // Monthly-automatic: the first time an IT Admin opens this screen in a new
  // month, the backup downloads on its own.
  Future<void> _maybeAutoBackup() async {
    // Web browsers block downloads triggered without a direct user gesture.
    if (kIsWeb) return;
    if (_autoChecked) return;
    _autoChecked = true;
    try {
      final status = await ref.read(backupRepositoryProvider).getStatus();
      if (mounted && status.needsMonthlyBackup) {
        await _runBackup(auto: true);
      }
    } catch (_) {
      // Silent — the manual button and status card still work.
    }
  }

  Future<void> _runBackup({bool auto = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(backupRepositoryProvider);
      final overview = await repo.getSchemas();
      final json = await repo.exportAllJson();

      final month = DateFormat('MMMM_yyyy').format(DateTime.now());
      final fname = 'madrasa_backup_$month.json';
      final bytes = utf8.encode(json);

      if (kIsWeb) {
        triggerBrowserDownload(bytes, fname, 'application/json');
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$fname');
        await file.writeAsString(json);

        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'application/json', name: fname)],
            subject: 'Anas Bin Malik Madrasa — data backup ($month)',
          ),
        );
      }

      await repo.markMonthly(records: overview.totalRecords, collections: overview.schemas.length);
      ref.invalidate(backupStatusProvider);

      messenger.showSnackBar(SnackBar(
        content: Text(auto
            ? 'Monthly backup ready — ${overview.totalRecords} records across ${overview.schemas.length} collections.'
            : 'Backup ready — ${overview.totalRecords} records across ${overview.schemas.length} collections.'),
        backgroundColor: AbmTokens.success,
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(backupStatusProvider);
    final schemasAsync = ref.watch(backupSchemasProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const AbmTopBar(
              title: 'Data Backup',
              subtitle: 'Export every record as JSON · runs automatically each month',
              showBack: true,
            ),
            const AbmHairline(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AbmTokens.s16),
                children: [
                  // Status card
                  statusAsync.when(
                    data: (s) => _StatusCard(status: s),
                    loading: () => const _StatusSkeleton(),
                    error: (e, _) => AbmError(
                      message: friendlyErrorMessage(e),
                      onRetry: () => ref.invalidate(backupStatusProvider),
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s16),
                  AbmButton(
                    label: _busy ? 'Preparing backup…' : 'Download full backup (JSON)',
                    icon: LucideIcons.download,
                    expand: true,
                    onPressed: _busy ? null : () => _runBackup(),
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  Text(
                    'The backup is a single JSON file containing every collection. '
                    'Save it somewhere safe (Files, Drive, email).',
                    style: AbmType.secondary,
                  ),
                  const SizedBox(height: AbmTokens.s24),
                  Text('What gets backed up', style: AbmType.section),
                  const SizedBox(height: AbmTokens.s12),
                  schemasAsync.when(
                    data: (o) => _SchemaList(overview: o),
                    loading: () => const AbmListSkeleton(rows: 5),
                    error: (e, _) => AbmError(
                      message: friendlyErrorMessage(e),
                      onRetry: () => ref.invalidate(backupSchemasProvider),
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});
  final BackupStatus status;

  @override
  Widget build(BuildContext context) {
    final due = status.needsMonthlyBackup;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.databaseBackup, color: AbmTokens.brand, size: 22),
              const SizedBox(width: AbmTokens.s8),
              Expanded(child: Text('This month · ${status.currentMonth}', style: AbmType.name)),
              AbmStatusPill(
                label: due ? 'Backup due' : 'Backed up',
                color: due ? AbmTokens.warning : AbmTokens.success,
                icon: due ? LucideIcons.clock : LucideIcons.check,
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          Row(
            children: [
              const Icon(LucideIcons.history, size: 15, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s8),
              Expanded(
                child: Text(
                  status.lastMonth == null
                      ? 'No previous backup on record.'
                      : 'Last backup: ${status.lastMonth}'
                          '${status.lastAt != null ? ' · ${DateFormat('dd MMM, h:mm a').format(status.lastAt!.toLocal())}' : ''}'
                          '${status.lastRecords > 0 ? ' · ${status.lastRecords} records' : ''}',
                  style: AbmType.secondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SchemaList extends StatelessWidget {
  const _SchemaList({required this.overview});
  final BackupOverview overview;

  @override
  Widget build(BuildContext context) {
    // Group schemas by category.
    final byCategory = <String, List<BackupSchemaInfo>>{};
    for (final s in overview.schemas) {
      byCategory.putIfAbsent(s.category, () => []).add(s);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${overview.totalRecords} records · ${overview.schemas.length} collections',
            style: AbmType.name.copyWith(color: AbmTokens.brand)),
        const SizedBox(height: AbmTokens.s12),
        for (final entry in byCategory.entries) ...[
          Container(
            decoration: BoxDecoration(
              color: AbmTokens.canvas,
              borderRadius: AbmTokens.br12,
              border: Border.all(color: AbmTokens.hairline),
            ),
            padding: const EdgeInsets.all(AbmTokens.s16),
            // Tighten: cluster the collection → count pairs so the counts
            // don't strand at the far edge of the full-width card on wide
            // monitors (card stays edge-to-edge; inert below contentForm).
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.folder, size: 18, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(child: Text(entry.key, style: AbmType.name)),
                  ],
                ),
                const SizedBox(height: AbmTokens.s12),
                for (final s in entry.value)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                    child: Row(
                      children: [
                        Expanded(child: Text(s.name, style: AbmType.body)),
                        Text('${s.count}', style: AbmType.name.copyWith(color: AbmTokens.muted)),
                      ],
                    ),
                  ),
              ],
            ),
              ),
            ),
          ),
          const SizedBox(height: AbmTokens.s12),
        ],
      ],
    );
  }
}

class _StatusSkeleton extends StatelessWidget {
  const _StatusSkeleton();
  @override
  Widget build(BuildContext context) => const AbmSkeleton(height: 96, radius: AbmTokens.r12);
}
