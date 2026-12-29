import 'dart:async';
import 'dart:io';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:abm_madrasa/core/network/paged_result.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/whatsapp/whatsapp_service.dart';
import 'package:abm_madrasa/features/accounts/data/finance_repository.dart';
import 'package:abm_madrasa/features/accounts/domain/account_models.dart';
import 'package:abm_madrasa/features/accounts/presentation/finance_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:abm_madrasa/features/accounts/presentation/widgets/charge_dialogs.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class FamilyQuery {
  const FamilyQuery({this.search = '', this.page = 1, this.status = 'all'});
  final String search;
  final int page;
  final String status; // 'all' | 'pending' | 'paid'

  @override
  bool operator ==(Object other) =>
      other is FamilyQuery && search == other.search && page == other.page && status == other.status;

  @override
  int get hashCode => Object.hash(search, page, status);
}

final familiesPageProvider =
    FutureProvider.autoDispose.family<PagedResult<FamilySummary>, FamilyQuery>((ref, q) {
  final instituteId = ref.watch(selectedInstituteProvider).id;
  return ref.read(accountRepositoryProvider).getFamiliesPage(
        instituteId: instituteId,
        search: q.search.isEmpty ? null : q.search,
        status: q.status,
        page: q.page,
        limit: 20,
      );
});

// Families matching a (debounced) parent/child search. Empty search browses real
// sibling groups (2+ children).
final familiesProvider =
    FutureProvider.autoDispose.family<List<FamilySummary>, String>((ref, search) {
  final instituteId = ref.watch(selectedInstituteProvider).id;
  return ref.read(accountRepositoryProvider).getFamilies(instituteId: instituteId, search: search);
});

final familyDetailProvider =
    FutureProvider.autoDispose.family<FamilyDetail, String>((ref, key) {
  final instituteId = ref.watch(selectedInstituteProvider).id;
  return ref.read(accountRepositoryProvider).getFamilyDetail(key, instituteId: instituteId);
});

// Centres content on wide screens so lists/forms don't stretch edge-to-edge.
Widget _centerWide(BuildContext context, Widget child) {
  return Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AbmTokens.contentWide),
      child: child,
    ),
  );
}

// ─── Family list screen ──────────────────────────────────────────────────────

class FamilyFeesScreen extends ConsumerStatefulWidget {
  const FamilyFeesScreen({super.key});

  @override
  ConsumerState<FamilyFeesScreen> createState() => _FamilyFeesScreenState();
}

class _FamilyFeesScreenState extends ConsumerState<FamilyFeesScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  int _page = 1;
  String _status = 'all'; // 'all' | 'pending' | 'paid'
  Timer? _debounce;
  bool _bulkBusy = false;

  void _onStatusChanged(String s) => setState(() {
        _status = s;
        _page = 1;
      });

  Future<void> _bulkEnablePhoneLogin() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enable phone login for all families?'),
        content: const Text(
          'Every family with a mobile number on file will be able to sign in to the parent portal using just their phone number — no password.\n\n'
          'Anyone who knows an enabled family’s number could view that family’s fees & attendance. You can turn it off per family anytime.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Enable all')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _bulkBusy = true);
    try {
      final res = await ref.read(accountRepositoryProvider).enablePhoneLoginForAll();
      if (!mounted) return;
      setState(() => _bulkBusy = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Phone login enabled'),
          content: Text(
            '${res.activeTotal} of ${res.totalFamilies} families can now sign in with their mobile number.\n\n'
            '• ${res.created} new logins created\n'
            '• ${res.enabled} existing logins enabled'
            '${res.skippedCount > 0 ? '\n• ${res.skippedCount} skipped (no phone number on file)' : ''}',
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Done'))],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _bulkBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _configureSiblingDiscount() async {
    final instituteId = ref.read(selectedInstituteProvider).id;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final cfg = await ref.read(accountRepositoryProvider).getInstituteFeeConfig(instituteId);
      if (!mounted) return;
      var enabled = cfg.siblingDiscountEnabled;
      final fromCtrl = TextEditingController(text: cfg.siblingDiscountFromChild.toString());
      final amtCtrl = TextEditingController(
        text: cfg.siblingDiscountAmount > 0 ? cfg.siblingDiscountAmount.toStringAsFixed(0) : '35',
      );
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Text('3rd+ Child Auto-Discount'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable automatic sibling discount'),
                  subtitle: const Text('Applies automatically to the Nth+ child and updates Pending bills'),
                  value: enabled,
                  onChanged: (v) => setDlg(() => enabled = v),
                ),
                const Gap(8),
                TextField(
                  controller: fromCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Applies starting from child #',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const Gap(12),
                TextField(
                  controller: amtCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Discount amount (SAR / month)',
                    prefixText: 'SAR ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save & Sync')),
            ],
          ),
        ),
      );
      final fromChild = int.tryParse(fromCtrl.text.trim()) ?? 3;
      final amt = double.tryParse(amtCtrl.text.trim()) ?? 0;
      fromCtrl.dispose();
      amtCtrl.dispose();
      if (saved != true || !mounted) return;
      await ref.read(accountRepositoryProvider).setInstituteFeeConfig(
            instituteId,
            feesStartMonth: cfg.feesStartMonth,
            waivedMonths: cfg.waivedMonths,
            vacationPeriods: cfg.vacationPeriods,
            siblingDiscountEnabled: enabled,
            siblingDiscountFromChild: fromChild,
            siblingDiscountAmount: amt,
          );
      ref.invalidate(familiesPageProvider);
      ref.invalidate(familyDetailProvider);
      messenger.showSnackBar(
        SnackBar(content: Text(enabled ? 'Sibling rule saved & pending family bills synced!' : 'Sibling discount turned off.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {
          _query = v.trim();
          _page = 1;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final familyQuery = FamilyQuery(search: _query, page: _page, status: _status);
    final familiesAsync = ref.watch(familiesPageProvider(familyQuery));

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: _centerWide(
          context,
          Column(
            children: [
              AbmTopBar(
                title: 'Family Fees',
                subtitle: 'Pay for all a parent\'s children together',
                showBack: true,
                onBack: () => Navigator.of(context).maybePop(),
                actions: _bulkBusy
                    ? const [
                        Padding(
                          padding: EdgeInsets.all(AbmTokens.s12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AbmTokens.brand),
                          ),
                        ),
                      ]
                    : [
                        AbmIconButton(
                          icon: LucideIcons.badgePercent,
                          tooltip: '3rd child auto-discount settings',
                          onTap: _configureSiblingDiscount,
                        ),
                        AbmIconButton(
                          icon: LucideIcons.keyRound,
                          tooltip: 'Enable phone login for all families',
                          onTap: _bulkEnablePhoneLogin,
                        ),
                      ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s8),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onQueryChanged,
                  style: AbmType.body,
                  decoration: InputDecoration(
                    hintText: 'Search parent name, phone, Iqama or child…',
                    hintStyle: AbmType.secondary,
                    prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                    filled: true,
                    fillColor: AbmTokens.fill,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: AbmTokens.br8,
                      borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s8),
                child: Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Fees', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700)),
                    for (final opt in const [('All', 'all'), ('Pending', 'pending'), ('Paid', 'paid')])
                      AbmChip(
                        label: opt.$1,
                        selected: _status == opt.$2,
                        onTap: () => _onStatusChanged(opt.$2),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: familiesAsync.when(
                  loading: () => const AbmListSkeleton(rows: 6),
                  error: (e, _) => AbmError(
                    message: friendlyErrorMessage(e),
                    onRetry: () {
                      ref.invalidate(familiesPageProvider);
                      ref.invalidate(familiesProvider);
                    },
                  ),
                  data: (pagedResult) {
                    final families = pagedResult.items;
                    if (families.isEmpty) {
                      return AbmEmpty(
                        icon: _query.isEmpty ? LucideIcons.users : LucideIcons.searchX,
                        title: _query.isEmpty ? 'No sibling families yet' : 'No families found',
                        message: _query.isEmpty
                            ? 'Families with two or more enrolled children appear here. Search a parent to collect for a single child too.'
                            : 'Try a different parent name, phone number, Iqama ID or child name.',
                      );
                    }
                    return Column(
                      children: [
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s24),
                            itemCount: families.length,
                            separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
                            itemBuilder: (context, i) => _FamilyCard(
                              family: families[i],
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => FamilyDetailScreen(familyKey: families[i].key),
                              )),
                            ),
                          ),
                        ),
                        if (pagedResult.totalPages > 1)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s16),
                            child: _PaginationBar(
                              page: pagedResult.page,
                              totalPages: pagedResult.totalPages,
                              onPage: (p) => setState(() => _page = p),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Token-styled page navigator (replaces the legacy AbmPaginationBar).
class _PaginationBar extends StatelessWidget {
  const _PaginationBar({required this.page, required this.totalPages, required this.onPage});
  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final canPrev = page > 1;
    final canNext = page < totalPages;
    Widget btn(IconData icon, bool enabled, int target, String tip) => IconButton(
          icon: Icon(icon, size: 20),
          tooltip: tip,
          color: AbmTokens.brand,
          disabledColor: AbmTokens.muted.withValues(alpha: 0.35),
          visualDensity: VisualDensity.compact,
          onPressed: enabled ? () => onPage(target) : null,
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          btn(LucideIcons.chevronsLeft, canPrev, 1, 'First page'),
          btn(LucideIcons.chevronLeft, canPrev, page - 1, 'Previous'),
          Flexible(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
              child: Text(
                'Page $page of ${totalPages < 1 ? 1 : totalPages}',
                style: AbmType.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          btn(LucideIcons.chevronRight, canNext, page + 1, 'Next'),
          btn(LucideIcons.chevronsRight, canNext, totalPages, 'Last page'),
        ],
      ),
    );
  }
}

class _FamilyCard extends StatelessWidget {
  const _FamilyCard({required this.family, required this.onTap});
  final FamilySummary family;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cleared = family.totalBalance <= 0;

    return AbmPressable(
      onTap: onTap,
      borderRadius: AbmTokens.br12,
      semanticLabel: family.guardianName,
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: AbmTokens.hairAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AbmAvatar(name: family.guardianName, radius: 20),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(family.guardianName,
                          style: AbmType.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(LucideIcons.users, size: 12, color: AbmTokens.muted),
                          const SizedBox(width: AbmTokens.s4),
                          Flexible(
                            child: Text(
                              '${family.childCount} children'
                              '${family.parentContact.isNotEmpty ? ' • ${family.parentContact}' : ''}',
                              style: AbmType.secondary,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AbmTokens.s8),
                // Balance pill.
                AbmStatusPill(
                  label: cleared ? 'Cleared' : sar(family.totalBalance),
                  color: cleared ? AbmTokens.success : AbmTokens.danger,
                ),
                const SizedBox(width: AbmTokens.s4),
                const Icon(LucideIcons.chevronRight, size: 18, color: AbmTokens.muted),
              ],
            ),
            const SizedBox(height: AbmTokens.s12),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: family.children
                  .map((c) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
                        decoration: const BoxDecoration(
                          color: AbmTokens.fill,
                          borderRadius: AbmTokens.brFull,
                        ),
                        child: Text(
                          '${c.fullName.split(' ').first} · ${c.classroom}',
                          style: AbmType.tiny,
                        ),
                      ))
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Family detail + combined collection ─────────────────────────────────────

enum _FamilyPayMode { current, arrears, advance }

class FamilyDetailScreen extends ConsumerStatefulWidget {
  const FamilyDetailScreen({super.key, required this.familyKey});
  final String familyKey;

  @override
  ConsumerState<FamilyDetailScreen> createState() => _FamilyDetailScreenState();
}

class _FamilyDetailScreenState extends ConsumerState<FamilyDetailScreen> {
  final Map<String, TextEditingController> _amounts = {};
  final Set<String> _included = {};
  _FamilyPayMode _mode = _FamilyPayMode.current;
  List<String> _advanceMonths = [];
  int _advancePreset = 1; // 1, 2, 3, 6 or 0 (custom)
  FamilyMonthPreview? _advancePreview;
  bool _loadingAdvancePreview = false;
  bool _processing = false;
  bool _seeded = false;

  List<String> get _upcomingMonthOptions {
    final now = DateTime.now();
    return List.generate(12, (i) => DateFormat('MMMM yyyy').format(DateTime(now.year, now.month + i + 1, 1)));
  }

  @override
  void initState() {
    super.initState();
    _advanceMonths = [_upcomingMonthOptions.first];
  }

  @override
  void dispose() {
    for (final c in _amounts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAdvancePreview() async {
    if (_advanceMonths.isEmpty) {
      if (mounted) {
        setState(() {
          _advancePreview = null;
          _loadingAdvancePreview = false;
        });
      }
      return;
    }
    setState(() => _loadingAdvancePreview = true);
    try {
      final p = await ref.read(accountRepositoryProvider).previewFamilyMonths(
            key: widget.familyKey,
            monthLabels: _advanceMonths,
          );
      if (!mounted) return;
      setState(() {
        _advancePreview = p;
        _loadingAdvancePreview = false;
        if (_mode == _FamilyPayMode.advance) {
          for (final ch in p.children) {
            _amounts.putIfAbsent(ch.studentId, () => TextEditingController());
            _amounts[ch.studentId]!.text = ch.balance > 0 ? ch.balance.toStringAsFixed(0) : '0';
            if (ch.balance > 0) {
              _included.add(ch.studentId);
            } else {
              _included.remove(ch.studentId);
            }
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingAdvancePreview = false);
    }
  }

  void _applyAdvanceCount(int count) {
    final opts = _upcomingMonthOptions;
    setState(() {
      _advancePreset = count;
      _advanceMonths = opts.take(count).toList();
    });
    _loadAdvancePreview();
  }

  void _toggleAdvanceMonth(String monthLabel) {
    final next = List<String>.from(_advanceMonths);
    if (next.contains(monthLabel)) {
      if (next.length > 1) next.remove(monthLabel);
    } else {
      next.add(monthLabel);
    }
    next.sort((a, b) => DateFormat('MMMM yyyy').parse(a).compareTo(DateFormat('MMMM yyyy').parse(b)));
    setState(() {
      _advancePreset = 0;
      _advanceMonths = next;
    });
    _loadAdvancePreview();
  }

  double _previewBalanceFor(String studentId) {
    if (_advancePreview == null) return 0;
    for (final c in _advancePreview!.children) {
      if (c.studentId == studentId) return c.balance;
    }
    return 0;
  }

  // Pre-fill each child's amount + include-set when detail loads or mode changes.
  void _seed(FamilyDetail detail) {
    for (final c in detail.children) {
      _amounts.putIfAbsent(c.studentId, () => TextEditingController());
      final double target;
      switch (_mode) {
        case _FamilyPayMode.current:
          target = c.currentBalance;
        case _FamilyPayMode.arrears:
          target = c.totalOutstanding;
        case _FamilyPayMode.advance:
          target = _previewBalanceFor(c.studentId);
      }
      _amounts[c.studentId]!.text = target > 0 ? target.toStringAsFixed(0) : '0';
      if (target > 0) {
        _included.add(c.studentId);
      } else {
        _included.remove(c.studentId);
      }
    }
  }

  double _grandTotal(FamilyDetail detail) {
    double sum = 0;
    for (final c in detail.children) {
      if (!_included.contains(c.studentId)) continue;
      sum += double.tryParse(_amounts[c.studentId]?.text.trim() ?? '') ?? 0;
    }
    return sum;
  }

  Future<void> _collect(FamilyDetail detail) async {
    final allocations = <Map<String, dynamic>>[];
    for (final c in detail.children) {
      if (!_included.contains(c.studentId)) continue;
      final amt = double.tryParse(_amounts[c.studentId]?.text.trim() ?? '') ?? 0;
      if (amt > 0) allocations.add({'studentId': c.studentId, 'amount': amt});
    }
    if (allocations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an amount for at least one child.')),
      );
      return;
    }

    setState(() => _processing = true);
    try {
      final receipt = await ref.read(accountRepositoryProvider).payFamily(
            allocations: allocations,
            allocate: _mode == _FamilyPayMode.arrears
                ? 'oldest'
                : (_mode == _FamilyPayMode.advance && _advanceMonths.isEmpty ? 'advance' : null),
            monthLabels: _mode == _FamilyPayMode.advance && _advanceMonths.isNotEmpty
                ? _advanceMonths
                : null,
          );
      // Refresh caches so balances update everywhere.
      ref.invalidate(familyDetailProvider(widget.familyKey));
      ref.invalidate(familiesProvider);
      ref.invalidate(accountsDirectoryProvider);
      for (final c in detail.children) {
        ref.invalidate(studentAccountDetailsProvider(c.studentId));
        ref.invalidate(feeLedgerProvider(c.studentId));
      }
      if (!mounted) return;
      _seeded = false; // re-seed from fresh balances after the dialog closes
      if (_mode == _FamilyPayMode.advance) {
        unawaited(_loadAdvancePreview());
      }
      await showDialog(
        context: context,
        builder: (_) => _FamilyInvoiceDialog(receipt: receipt),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(familyDetailProvider(widget.familyKey));

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: _centerWide(
          context,
          detailAsync.when(
            loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
            error: (e, _) => AbmError(
              message: friendlyErrorMessage(e),
              onRetry: () => ref.invalidate(familyDetailProvider(widget.familyKey)),
            ),
            data: (detail) {
              if (!_seeded) {
                _seed(detail);
                _seeded = true;
              }
              return _buildContent(context, detail);
            },
          ),
        ),
      ),
    );
  }

  void _toggleAll(FamilyDetail detail, bool select) {
    setState(() {
      for (final c in detail.children) {
        if (select) {
          _included.add(c.studentId);
        } else {
          _included.remove(c.studentId);
        }
      }
    });
  }

  Future<void> _manageParentLogin(FamilyDetail detail) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ParentLoginDialog(
        familyKey: widget.familyKey,
        guardianName: detail.guardianName,
        defaultUsername: detail.parentContact.trim(),
      ),
    );
  }

  Future<void> _openChildCharge(FamilyChildDetail c) async {
    final now = DateTime.now();
    final labels = <String>{};
    for (int i = -3; i <= 11; i++) {
      labels.add(DateFormat('MMMM yyyy').format(DateTime(now.year, now.month + i, 1)));
    }
    final monthOptions = labels.toList()
      ..sort((a, b) => DateFormat('MMMM yyyy').parse(a).compareTo(DateFormat('MMMM yyyy').parse(b)));
    final current = DateFormat('MMMM yyyy').format(DateTime(now.year, now.month, 1));

    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AddChargeDialog(
        studentId: c.studentId,
        monthOptions: monthOptions,
        initialMonths: [current],
      ),
    );
    if (res != null && mounted) {
      ref.invalidate(familyDetailProvider(widget.familyKey));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${res['title']} added to ${c.fullName}')),
      );
    }
  }

  Widget _buildContent(BuildContext context, FamilyDetail detail) {
    final grand = _grandTotal(detail);
    final selectedCount = detail.children.where((c) => _included.contains(c.studentId)).length;
    final allSelected = selectedCount == detail.children.length;

    return Column(
      children: [
        AbmTopBar(
          title: detail.guardianName,
          subtitle: 'Family fees · ${detail.childCount} children'
              '${detail.parentContact.isNotEmpty ? ' • ${detail.parentContact}' : ''}',
          showBack: true,
          onBack: () => Navigator.of(context).maybePop(),
          actions: [
            AbmIconButton(
              icon: LucideIcons.keyRound,
              tooltip: 'Parent login',
              onTap: () => _manageParentLogin(detail),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s16),
            children: [
              _familyTotals(context, detail),
              if (detail.siblingDiscount.enabled && detail.siblingDiscount.amount > 0) ...[
                const SizedBox(height: AbmTokens.s12),
                _discountBanner(context, detail.siblingDiscount),
              ],
              const SizedBox(height: AbmTokens.s12),
              _howToBanner(context),
              const SizedBox(height: AbmTokens.s12),
              _arrearsToggle(context),
              const SizedBox(height: AbmTokens.s16),
              // Children section header + select all / none.
              Row(
                children: [
                  const Icon(LucideIcons.users, size: 18, color: AbmTokens.brand),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    child: Text('Children  ($selectedCount of ${detail.children.length} selected)',
                        style: AbmType.name),
                  ),
                  TextButton.icon(
                    onPressed: () => _toggleAll(detail, !allSelected),
                    icon: Icon(allSelected ? LucideIcons.square : LucideIcons.checkSquare, size: 16),
                    label: Text(allSelected ? 'Clear all' : 'Select all'),
                    style: TextButton.styleFrom(foregroundColor: AbmTokens.brand),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s8),
              ...detail.children.map((c) => Padding(
                    padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                    child: _childCard(context, c),
                  )),
            ],
          ),
        ),
        _collectBar(context, detail, grand, selectedCount),
      ],
    );
  }

  // Plain-language guide so office staff know exactly what this screen does.
  Widget _howToBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: const BoxDecoration(
        color: AbmTokens.brandSoft,
        borderRadius: AbmTokens.br12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.info, size: 18, color: AbmTokens.brand),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Text(
              'Tick the children you\'re collecting for and set each amount (tap "Full" to charge the full balance). '
              'Tap Collect once — a single receipt covers the whole family.',
              style: AbmType.secondary.copyWith(color: AbmTokens.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _familyTotals(BuildContext context, FamilyDetail detail) {
    final cleared = detail.totalOutstanding <= 0;
    final stats = <AbmStat>[
      AbmStat(
        value: sar(detail.totalOutstanding),
        label: 'Total due',
        color: detail.totalOutstanding > 0 ? AbmTokens.danger : AbmTokens.success,
      ),
      AbmStat(value: sar(detail.totalCurrentDue), label: 'This month'),
      AbmStat(
        value: sar(detail.totalArrears),
        label: 'Arrears',
        color: detail.totalArrears > 0 ? AbmTokens.warning : null,
      ),
      if (detail.totalAdvance > 0)
        AbmStat(value: sar(detail.totalAdvance), label: 'Advance', color: AbmTokens.success),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.wallet, size: 16, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s8),
              Text('Family balance', style: AbmType.secondary),
              const Spacer(),
              if (cleared)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.checkCircle2, size: 14, color: AbmTokens.success),
                  const SizedBox(width: AbmTokens.s4),
                  Text('All cleared', style: AbmType.secondary.copyWith(color: AbmTokens.success)),
                ]),
            ],
          ),
          const SizedBox(height: AbmTokens.s12),
          AbmStatRow(stats: stats),
        ],
      ),
    );
  }

  Widget _discountBanner(BuildContext context, SiblingDiscountInfo sd) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: const BoxDecoration(
        color: AbmTokens.successSoft,
        borderRadius: AbmTokens.br12,
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.badgePercent, size: 18, color: AbmTokens.success),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Text(
              'Sibling discount active — ${sar(sd.amount)} off tuition from child #${sd.fromChild}. '
              'It is already applied to each child\'s monthly bill.',
              style: AbmType.secondary.copyWith(color: AbmTokens.success),
            ),
          ),
        ],
      ),
    );
  }

  Widget _arrearsToggle(BuildContext context) {
    final upcoming = _upcomingMonthOptions;
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.layers, size: 16, color: AbmTokens.brand),
              const SizedBox(width: AbmTokens.s8),
              Text('Collection mode', style: AbmType.name),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            children: [
              AbmChip(
                label: 'This Month',
                selected: _mode == _FamilyPayMode.current,
                onTap: () {
                  setState(() {
                    _mode = _FamilyPayMode.current;
                    _seeded = false;
                  });
                },
              ),
              AbmChip(
                label: 'Clear Arrears (Oldest First)',
                selected: _mode == _FamilyPayMode.arrears,
                onTap: () {
                  setState(() {
                    _mode = _FamilyPayMode.arrears;
                    _seeded = false;
                  });
                },
              ),
              AbmChip(
                label: 'Advance / Future Months',
                selected: _mode == _FamilyPayMode.advance,
                onTap: () {
                  setState(() {
                    _mode = _FamilyPayMode.advance;
                    _seeded = false;
                  });
                  _loadAdvancePreview();
                },
              ),
            ],
          ),
          const SizedBox(height: AbmTokens.s8),
          Text(
            _mode == _FamilyPayMode.arrears
                ? 'Each child\'s payment clears their oldest dues first; surplus becomes advance credit.'
                : _mode == _FamilyPayMode.advance
                    ? 'Collect future months ahead of time (respecting sibling discounts) and reflect as cleared / advance.'
                    : 'Collect this month\'s fee for each selected child.',
            style: AbmType.secondary,
          ),
          if (_mode == _FamilyPayMode.advance) ...[
            const SizedBox(height: AbmTokens.s12),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s8),
            Row(
              children: [
                Text('Future months to cover:', style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, color: AbmTokens.ink)),
                const Spacer(),
                if (_loadingAdvancePreview)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
            const SizedBox(height: AbmTokens.s8),
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              children: [
                for (final count in [1, 2, 3, 6])
                  AbmChip(
                    label: '$count ${count == 1 ? 'Month' : 'Months'}',
                    selected: _advancePreset == count,
                    onTap: () => _applyAdvanceCount(count),
                  ),
              ],
            ),
            const SizedBox(height: AbmTokens.s8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: upcoming.map((m) {
                  final sel = _advanceMonths.contains(m);
                  return Padding(
                    padding: const EdgeInsets.only(right: AbmTokens.s8),
                    child: FilterChip(
                      label: Text(m, style: AbmType.tiny.copyWith(color: sel ? AbmTokens.onBrand : AbmTokens.ink)),
                      selected: sel,
                      selectedColor: AbmTokens.brand,
                      checkmarkColor: AbmTokens.onBrand,
                      backgroundColor: AbmTokens.fill,
                      side: AbmTokens.hairSide,
                      onSelected: (_) => _toggleAdvanceMonth(m),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _childCard(BuildContext context, FamilyChildDetail c) {
    final included = _included.contains(c.studentId);
    final controller = _amounts[c.studentId]!;
    final advBal = _previewBalanceFor(c.studentId);
    final fullValue = _mode == _FamilyPayMode.arrears
        ? c.totalOutstanding
        : (_mode == _FamilyPayMode.advance ? advBal : c.currentBalance);

    void setInclude(bool v) => setState(() {
          if (v) {
            _included.add(c.studentId);
          } else {
            _included.remove(c.studentId);
          }
        });

    return AnimatedContainer(
      duration: AbmTokens.fast,
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: included ? AbmTokens.canvas : AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: Border.all(
          color: included ? AbmTokens.brand.withValues(alpha: 0.45) : AbmTokens.hairline,
          width: included ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name row with a tappable check to include/exclude the child.
          InkWell(
            onTap: () => setInclude(!included),
            borderRadius: AbmTokens.br8,
            child: Row(
              children: [
                Checkbox(
                  value: included,
                  activeColor: AbmTokens.brand,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => setInclude(v == true),
                ),
                const SizedBox(width: AbmTokens.s4),
                AbmAvatar(name: c.fullName, radius: 18),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.fullName,
                          style: AbmType.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('${c.admissionNumber} • ${c.classroom}', style: AbmType.secondary),
                    ],
                  ),
                ),
                AbmStatusPill.status(c.status),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s12),
          // Balance breakdown as clear pills.
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            children: [
              _breakdownPill(context, 'This month', c.currentBalance,
                  c.currentBalance > 0 ? AbmTokens.danger : AbmTokens.success),
              if (c.arrears > 0)
                _breakdownPill(context, 'Arrears', c.arrears, AbmTokens.warning),
              if (c.advanceBalance > 0)
                _breakdownPill(context, 'Advance credit', c.advanceBalance, AbmTokens.success),
              if (_mode == _FamilyPayMode.advance)
                _breakdownPill(
                  context,
                  'Advance (${_advanceMonths.length} mo)',
                  advBal,
                  advBal > 0 ? AbmTokens.brand : AbmTokens.success,
                ),
              if (c.effectiveDiscount > 0)
                _breakdownPill(context, 'Sibling/Fee discount', c.effectiveDiscount, AbmTokens.brand),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _openChildCharge(c),
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('Add books / charge'),
              style: TextButton.styleFrom(
                foregroundColor: AbmTokens.brand,
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: 2),
                minimumSize: const Size(0, 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
          const SizedBox(height: AbmTokens.s8),
          // Amount to collect — clearly labelled, with a one-tap "Full" fill.
          Row(
            children: [
              Text('Collect now', style: AbmType.secondary),
              const Spacer(),
              if (fullValue > 0)
                _fillButton(context, 'Full', () {
                  controller.text = fullValue.toStringAsFixed(0);
                  setInclude(true);
                }),
              const SizedBox(width: AbmTokens.s8),
              SizedBox(
                width: 128,
                child: TextField(
                  controller: controller,
                  enabled: included,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  textAlign: TextAlign.right,
                  style: AbmType.name.copyWith(color: AbmTokens.brand),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: 'SAR ',
                    prefixStyle: AbmType.secondary,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
                    filled: true,
                    fillColor: included ? AbmTokens.brandSoft : AbmTokens.fill,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AbmTokens.br12,
                      borderSide: BorderSide(color: AbmTokens.brand.withValues(alpha: 0.3)),
                    ),
                    border: const OutlineInputBorder(
                      borderRadius: AbmTokens.br12,
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _breakdownPill(BuildContext context, String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AbmTokens.brFull,
      ),
      child: Text('$label · ${sar(value)}',
          style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }

  Widget _fillButton(BuildContext context, String label, VoidCallback onTap) {
    return AbmPressable(
      onTap: onTap,
      borderRadius: AbmTokens.brFull,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
        decoration: const BoxDecoration(
          color: AbmTokens.brandSoft,
          borderRadius: AbmTokens.brFull,
        ),
        child: Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _collectBar(BuildContext context, FamilyDetail detail, double grand, int selectedCount) {
    return Container(
      decoration: const BoxDecoration(color: AbmTokens.canvas, border: AbmTokens.hairTop),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s12),
          child: Row(
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$selectedCount ${selectedCount == 1 ? 'child' : 'children'}', style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(sar(grand), style: AbmType.title.copyWith(color: AbmTokens.brand)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                flex: 2,
                child: AbmButton(
                  label: _processing ? 'Processing…' : 'Collect Combined Payment',
                  onPressed: (_processing || grand <= 0) ? null : () => _collect(detail),
                  icon: LucideIcons.creditCard,
                  expand: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Combined family invoice ─────────────────────────────────────────────────

class _FamilyInvoiceDialog extends StatelessWidget {
  const _FamilyInvoiceDialog({required this.receipt});
  final FamilyReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return SelectionArea(
      child: Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s24, vertical: AbmTokens.s24),
      child: Container(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: screenHeight * 0.88),
        decoration: BoxDecoration(color: AbmTokens.canvas, borderRadius: BorderRadius.circular(AbmTokens.r20)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AbmTokens.s24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(AbmTokens.s12),
                        decoration: const BoxDecoration(
                          color: AbmTokens.successSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(LucideIcons.checkCircle2, color: AbmTokens.success, size: 32),
                      ),
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    Center(child: Text('Payment Recorded', style: AbmType.title)),
                    const SizedBox(height: AbmTokens.s4),
                    Center(
                      child: Text('Receipt #${receipt.receiptNumber}',
                          style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontFamily: 'monospace')),
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    _kv(context, 'Guardian', receipt.guardianName),
                    if (receipt.parentContact.isNotEmpty) _kv(context, 'Contact', receipt.parentContact),
                    _kv(context, 'Date', DateFormat('dd MMM yyyy').format(receipt.paidOn)),
                    const SizedBox(height: AbmTokens.s12),
                    const AbmHairline(),
                    const SizedBox(height: AbmTokens.s8),
                    Text('Children', style: AbmType.name),
                    const SizedBox(height: AbmTokens.s8),
                    ...receipt.children.map((c) => Padding(
                          padding: const EdgeInsets.only(bottom: AbmTokens.s8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.fullName, style: AbmType.body),
                                    Text('${c.classroom} • ${c.monthLabel}', style: AbmType.secondary),
                                  ],
                                ),
                              ),
                              Text(sar(c.amountPaid), style: AbmType.name),
                            ],
                          ),
                        )),
                    const SizedBox(height: AbmTokens.s4),
                    const AbmHairline(),
                    const SizedBox(height: AbmTokens.s8),
                    Row(
                      children: [
                        Expanded(child: Text('Total Collected', style: AbmType.name)),
                        Text(sar(receipt.totalCollected),
                            style: AbmType.title.copyWith(color: AbmTokens.success)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s12, AbmTokens.s24, AbmTokens.s24),
              decoration: const BoxDecoration(border: AbmTokens.hairTop),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 380) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AbmButton(
                          label: 'WhatsApp',
                          onPressed: () => _sendWhatsApp(context),
                          icon: LucideIcons.messageCircle,
                          expand: true,
                          fill: const Color(0xFF25D366),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Row(
                          children: [
                            Expanded(
                              child: AbmButton(
                                label: 'Close',
                                onPressed: () => Navigator.pop(context),
                                kind: AbmButtonKind.secondary,
                                icon: LucideIcons.x,
                                expand: true,
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(
                              child: AbmButton(
                                label: 'Print',
                                onPressed: () => _printInvoice(),
                                kind: AbmButtonKind.secondary,
                                icon: LucideIcons.printer,
                                expand: true,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(
                        child: AbmButton(
                          label: 'Close',
                          onPressed: () => Navigator.pop(context),
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.x,
                          expand: true,
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: AbmButton(
                          label: 'Print',
                          onPressed: () => _printInvoice(),
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.printer,
                          expand: true,
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        flex: 2,
                        child: AbmButton(
                          label: 'WhatsApp',
                          onPressed: () => _sendWhatsApp(context),
                          icon: LucideIcons.messageCircle,
                          expand: true,
                          fill: const Color(0xFF25D366),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AbmTokens.s4),
      child: Row(
        children: [
          SizedBox(width: 100, child: Text(k, style: AbmType.secondary)),
          Expanded(child: Text(v, style: AbmType.body)),
        ],
      ),
    );
  }

  Future<void> _printInvoice() async {
    await Printing.layoutPdf(onLayout: (_) => _buildPdf().save());
  }

  String _whatsAppMessage() {
    final b = StringBuffer()
      ..writeln('*Fee Receipt — Anas Bin Malik Madrasa*')
      ..writeln('Receipt: #${receipt.receiptNumber}')
      ..writeln('Guardian: ${receipt.guardianName}')
      ..writeln('Date: ${DateFormat('dd MMM yyyy').format(receipt.paidOn)}')
      ..writeln('');
    for (final c in receipt.children) {
      final tag = [c.classroom, c.monthLabel].where((s) => s.isNotEmpty).join(' • ');
      b.writeln('• ${c.fullName}${tag.isNotEmpty ? ' ($tag)' : ''}: ${sar(c.amountPaid)}');
    }
    b
      ..writeln('')
      ..writeln('Total Paid: ${sar(receipt.totalCollected)}')
      ..writeln('')
      ..writeln('Thank you! May Allah bless you.');
    return b.toString();
  }

  Future<void> _sendWhatsApp(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    // Capture the share-sheet anchor (iPad) synchronously, before any await.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);
    final message = _whatsAppMessage();
    final bytes = await _buildPdf().save();
    final fname = 'receipt-${receipt.receiptNumber}.pdf';

    if (!kIsWeb) {
      // Mobile: one share-sheet action carrying BOTH the PDF (attached) and the
      // receipt text (as caption). Staff pick the guardian's WhatsApp chat → the
      // PDF and message go together. wa.me links can't attach files.
      try {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$fname');
        await file.writeAsBytes(bytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'application/pdf', name: fname)],
            text: message,
            sharePositionOrigin: origin,
          ),
        );
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
      return;
    }

    // Web: download the PDF (staff attach it) then open the guardian's chat.
    try {
      await Printing.sharePdf(bytes: bytes, filename: fname);
    } catch (_) {}
    final ok = await WhatsAppService.send(receipt.parentContact, message);
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(receipt.parentContact.trim().isEmpty
            ? 'No guardian number on file for this family.'
            : 'Could not open WhatsApp for ${receipt.parentContact}.'),
      ));
    }
  }

  pw.Document _buildPdf() {
    final pdf = pw.Document();
    final green = PdfColor.fromInt(0xFF1B3D2F);
    final gold = PdfColor.fromInt(0xFFB8860B);
    final softBg = PdfColor.fromInt(0xFFF4F6F3);
    final dateStr = DateFormat('dd MMM yyyy').format(receipt.paidOn);

    pw.Widget cell(String label, String value, {bool right = false}) => pw.Column(
          crossAxisAlignment: right ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label.toUpperCase(),
                style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600, letterSpacing: 0.5)),
            pw.SizedBox(height: 2),
            pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          ],
        );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: pw.EdgeInsets.zero,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              color: green,
              padding: const pw.EdgeInsets.fromLTRB(28, 24, 28, 20),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('ANAS BIN MALIK MADRASA',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 16, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 3),
                      pw.Text('FAMILY FEE RECEIPT', style: pw.TextStyle(color: gold, fontSize: 9, letterSpacing: 1.5)),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF2E7D32), borderRadius: pw.BorderRadius.circular(4)),
                    child: pw.Text('PAID',
                        style: pw.TextStyle(color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 1.5)),
                  ),
                ],
              ),
            ),
            pw.Container(height: 3, color: gold),
            pw.Padding(
              padding: const pw.EdgeInsets.all(28),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    cell('Receipt No.', receipt.receiptNumber),
                    cell('Date', dateStr, right: true),
                  ]),
                  pw.SizedBox(height: 18),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(14),
                    decoration: pw.BoxDecoration(color: softBg, borderRadius: pw.BorderRadius.circular(8)),
                    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Text('BILLED TO',
                          style: pw.TextStyle(fontSize: 7, color: green, letterSpacing: 0.8, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text(receipt.guardianName, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: green)),
                      pw.SizedBox(height: 10),
                      pw.Row(children: [
                        pw.Expanded(
                            child: receipt.parentContact.isNotEmpty
                                ? cell('Contact', receipt.parentContact)
                                : cell('Family', 'Sibling group')),
                        pw.Expanded(child: cell('Children', '${receipt.children.length}', right: true)),
                      ]),
                    ]),
                  ),
                  pw.SizedBox(height: 18),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(4)),
                    child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                      pw.Text('CHILD',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                      pw.Text('AMOUNT',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                    ]),
                  ),
                  ...receipt.children.asMap().entries.map((e) => pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        color: e.key.isEven ? PdfColors.white : softBg,
                        child: pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Expanded(
                              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                                pw.Text(e.value.fullName, style: const pw.TextStyle(fontSize: 10)),
                                pw.Text(
                                    [e.value.classroom, e.value.monthLabel].where((s) => s.isNotEmpty).join('  •  '),
                                    style: pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600)),
                              ]),
                            ),
                            pw.Text('SAR ${e.value.amountPaid.toStringAsFixed(0)}', style: const pw.TextStyle(fontSize: 10)),
                          ],
                        ),
                      )),
                  pw.SizedBox(height: 14),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(8)),
                    child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                      pw.Text('TOTAL PAID',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                      pw.Text('SAR ${receipt.totalCollected.toStringAsFixed(0)}',
                          style: pw.TextStyle(color: PdfColors.white, fontSize: 17, fontWeight: pw.FontWeight.bold)),
                    ]),
                  ),
                  pw.SizedBox(height: 28),
                  pw.Center(
                    child: pw.Text('Thank you! May Allah bless you.',
                        style: pw.TextStyle(fontStyle: pw.FontStyle.italic, color: green, fontSize: 10)),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Center(
                    child: pw.Text('This is a computer-generated receipt and needs no signature.',
                        style: pw.TextStyle(color: PdfColors.grey500, fontSize: 7)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return pdf;
  }
}

// ─── Parent login management (office) ────────────────────────────────────────
class _ParentLoginDialog extends ConsumerStatefulWidget {
  const _ParentLoginDialog({
    required this.familyKey,
    required this.guardianName,
    required this.defaultUsername,
  });
  final String familyKey;
  final String guardianName;
  final String defaultUsername;

  @override
  ConsumerState<_ParentLoginDialog> createState() => _ParentLoginDialogState();
}

class _ParentLoginDialogState extends ConsumerState<_ParentLoginDialog> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = true, _saving = false, _obscure = true;
  bool _phoneLogin = true; // passwordless (mobile-number) sign-in
  FamilyLoginStatus? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await ref.read(accountRepositoryProvider).getFamilyLogin(widget.familyKey);
      if (!mounted) return;
      setState(() {
        _status = s;
        _userCtrl.text = s.username ?? widget.defaultUsername;
        _phoneLogin = s.hasLogin ? s.phoneLoginEnabled : true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _userCtrl.text = widget.defaultUsername;
          _loading = false;
        });
      }
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save({required bool enabled}) async {
    final hasLogin = _status?.hasLogin == true;
    if (_userCtrl.text.trim().isEmpty) return _snack('Enter a username');
    if (!hasLogin && !_phoneLogin && _passCtrl.text.trim().isEmpty) {
      return _snack('Set a password, or turn on phone sign-in');
    }
    setState(() => _saving = true);
    try {
      final s = await ref.read(accountRepositoryProvider).setFamilyLogin(
            widget.familyKey,
            username: _userCtrl.text.trim(),
            password: _passCtrl.text.trim(),
            enabled: enabled,
            phoneLogin: _phoneLogin,
          );
      if (!mounted) return;
      setState(() {
        _status = s;
        _saving = false;
      });
      _snack(enabled ? 'Parent login saved' : 'Parent login disabled');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(friendlyErrorMessage(e));
      }
    }
  }

  Future<void> _remove() async {
    setState(() => _saving = true);
    try {
      await ref.read(accountRepositoryProvider).deleteFamilyLogin(widget.familyKey);
      if (!mounted) return;
      setState(() {
        _status = const FamilyLoginStatus(hasLogin: false, username: null, enabled: false);
        _passCtrl.clear();
        _saving = false;
      });
      _snack('Parent login removed');
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _snack(friendlyErrorMessage(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasLogin = _status?.hasLogin == true;
    final enabled = _status?.enabled == true;

    return AlertDialog(
      title: const Row(
        children: [Icon(LucideIcons.keyRound, size: 18), Gap(8), Text('Parent Login')],
      ),
      content: SizedBox(
        width: 400,
        child: _loading
            ? const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator(color: AbmTokens.brand)))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'One login for ${widget.guardianName}\'s family — the parent sees all their children, attendance and fees, and gets absence & fee alerts.',
                      style: AbmType.secondary,
                    ),
                    const Gap(10),
                    Container(
                      decoration: const BoxDecoration(
                        color: AbmTokens.brandSoft,
                        borderRadius: AbmTokens.br12,
                      ),
                      child: SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                        dense: true,
                        activeThumbColor: AbmTokens.brand,
                        value: _phoneLogin,
                        onChanged: _saving ? null : (v) => setState(() => _phoneLogin = v),
                        title: Text('Sign in with phone number', style: AbmType.name),
                        subtitle: Text('Parent logs in with just their mobile — no password needed',
                            style: AbmType.secondary),
                      ),
                    ),
                    const Gap(12),
                    if (hasLogin)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: (enabled ? AbmTokens.success : AbmTokens.warning).withValues(alpha: 0.12),
                          borderRadius: AbmTokens.br8,
                        ),
                        child: Row(
                          children: [
                            Icon(enabled ? LucideIcons.checkCircle2 : LucideIcons.pauseCircle,
                                size: 16, color: enabled ? AbmTokens.success : AbmTokens.warning),
                            const Gap(8),
                            Text(enabled ? 'Login active' : 'Login disabled', style: AbmType.name),
                          ],
                        ),
                      ),
                    TextField(
                      controller: _userCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Username (usually the phone)',
                        border: OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: Icon(LucideIcons.userCog, size: 18),
                      ),
                    ),
                    const Gap(12),
                    TextField(
                      controller: _passCtrl,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _phoneLogin
                            ? 'Password (optional)'
                            : (hasLogin ? 'New password (blank = keep current)' : 'Password'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        prefixIcon: const Icon(LucideIcons.lock, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    if (_phoneLogin)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.info, size: 14, color: AbmTokens.muted),
                            const Gap(6),
                            Expanded(
                              child: Text(
                                'Parent signs in with just their mobile number — nothing to share.',
                                style: AbmType.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_passCtrl.text.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Share with parent — ${_userCtrl.text.trim()} / ${_passCtrl.text.trim()}',
                                style: AbmType.secondary,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.copy, size: 16),
                              tooltip: 'Copy',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(
                                    text: 'Username: ${_userCtrl.text.trim()}\nPassword: ${_passCtrl.text.trim()}'));
                                _snack('Credentials copied');
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        if (hasLogin)
          TextButton(
            onPressed: _saving ? null : _remove,
            child: const Text('Remove', style: TextStyle(color: AbmTokens.danger)),
          ),
        if (hasLogin)
          TextButton(
            onPressed: _saving ? null : () => _save(enabled: !enabled),
            child: Text(enabled ? 'Disable' : 'Enable'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _save(enabled: true),
          child: _saving
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(hasLogin ? 'Update' : 'Create login'),
        ),
      ],
    );
  }
}
