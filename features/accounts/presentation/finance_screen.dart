import 'dart:async';
import 'dart:io';

import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/whatsapp/whatsapp_service.dart';
import 'package:abm_madrasa/features/accounts/data/finance_repository.dart';
import 'package:abm_madrasa/features/accounts/presentation/family_fees_screen.dart';
import 'package:abm_madrasa/features/accounts/presentation/widgets/charge_dialogs.dart';
import 'package:abm_madrasa/features/accounts/domain/account_models.dart';
import 'package:abm_madrasa/features/accounts/presentation/finance_controller.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

// ─── Helpers ───────────────────────────────────────────────────────────────────

String _sar(double v) => sar(v);

// Full month-by-month ledger (arrears + current) lives in finance_controller.dart.

// ─── Main Screen ───────────────────────────────────────────────────────────────

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key, this.initialStudentId});

  final String? initialStudentId;

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String? _selectedStudentId;
  String _classroomFilter = 'All';
  String _statusFilter = 'all'; // 'all' | 'pending' | 'paid'
  bool _processingPayment = false;
  List<AccountSummary> _pageItems = const [];

  @override
  void initState() {
    super.initState();
    if (widget.initialStudentId != null && widget.initialStudentId!.isNotEmpty) {
      _selectedStudentId = widget.initialStudentId;
    }
  }

  @override
  void didUpdateWidget(covariant AccountsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialStudentId != oldWidget.initialStudentId &&
        widget.initialStudentId != null &&
        widget.initialStudentId!.isNotEmpty) {
      setState(() => _selectedStudentId = widget.initialStudentId);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // Debounced instant search (~350ms) preserving pagination & status filters.
  void _onQueryChanged(String v) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final trimmed = v.trim();
      if (trimmed != _query) {
        setState(() => _query = trimmed);
      }
    });
  }

  void _onQuerySubmitted(String v) {
    _searchDebounce?.cancel();
    setState(() => _query = v.trim());
  }

  void _onClearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_query.isNotEmpty) {
      setState(() => _query = '');
    } else {
      setState(() {});
    }
  }

  void _onClassroomChanged(String c) => setState(() => _classroomFilter = c);
  void _onStatusChanged(String s) => setState(() => _statusFilter = s);

  List<String> get _chargeMonthOptions {
    final now = DateTime.now();
    final labels = <String>{};
    for (int i = -3; i <= 11; i++) {
      labels.add(DateFormat('MMMM yyyy').format(DateTime(now.year, now.month + i, 1)));
    }
    return labels.toList()
      ..sort((a, b) => DateFormat('MMMM yyyy').parse(a).compareTo(DateFormat('MMMM yyyy').parse(b)));
  }

  Future<void> _openClassCharge(List<String> classOptions) async {
    final grades = classOptions.where((c) => c != 'All').toList();
    if (grades.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No classes available')));
      return;
    }
    final now = DateTime.now();
    final currentMonth = DateFormat('MMMM yyyy').format(DateTime(now.year, now.month, 1));
    final res = await showDialog<ClassChargeResult>(
      context: context,
      builder: (_) => ClassChargeDialog(
        classOptions: grades,
        monthOptions: _chargeMonthOptions,
        initialMonths: [currentMonth],
      ),
    );
    if (res != null && mounted) {
      ref.invalidate(accountsDirectoryProvider);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Class charged'),
          content: Text(
            '${res.title} (SAR ${res.amount.toStringAsFixed(0)}) added to '
            '${res.charged} of ${res.studentsInClass} students in ${res.grade}'
            '${res.monthsCount > 1 ? ' for ${res.monthsCount} months' : ''}.',
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Done'))],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dirAsync = ref.watch(accountsDirectoryProvider(_query, _classroomFilter, _statusFilter));
    final classOptions = ref.watch(classroomControllerProvider).maybeWhen(
          data: (classes) => ['All', ...classes.map((c) => c.name)],
          orElse: () => <String>['All'],
        );
    void goToPage(int p) =>
        ref.read(accountsDirectoryProvider(_query, _classroomFilter, _statusFilter).notifier).goToPage(p);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      floatingActionButton: (context.isMobile && _selectedStudentId != null)
          ? null
          : FloatingActionButton.extended(
              heroTag: 'chargeClass',
              backgroundColor: AbmTokens.brand,
              foregroundColor: AbmTokens.onBrand,
              onPressed: () => _openClassCharge(classOptions),
              icon: const Icon(LucideIcons.layers, size: 18),
              label: Text('Charge Class', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
            ),
      body: dirAsync.when(
        data: (dir) {
          _pageItems = dir.items;
          final items = dir.items;
          // Default the selection once on desktop/tablet; on mobile keep null so user sees the directory list.
          if (!context.isMobile) {
            _selectedStudentId ??= items.isNotEmpty ? items.first.studentId : null;
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 760) {
                return _MobileLayout(
                  summaries: items,
                  total: dir.total,
                  page: dir.page,
                  totalPages: dir.totalPages,
                  pageLoading: dir.pageLoading,
                  onPage: goToPage,
                  selectedStudentId: _selectedStudentId,
                  processingPayment: _processingPayment,
                  onSelectStudent: (id) => setState(() => _selectedStudentId = id.isEmpty ? null : id),
                  onProcessPayment: _handlePayment,
                  searchController: _searchController,
                  query: _query,
                  onQueryChanged: _onQueryChanged,
                  onQuerySubmitted: _onQuerySubmitted,
                  onClearSearch: _onClearSearch,
                  classrooms: classOptions,
                  classroomFilter: _classroomFilter,
                  onClassroomChanged: _onClassroomChanged,
                  statusFilter: _statusFilter,
                  onStatusChanged: _onStatusChanged,
                );
              }
              final sidebarWidth = constraints.maxWidth < 1000 ? 310.0 : (AbmTokens.sidebar + 140);
              return Row(
                children: [
                  SizedBox(
                    width: sidebarWidth,
                    child: _Sidebar(
                      summaries: items,
                      total: dir.total,
                      page: dir.page,
                      totalPages: dir.totalPages,
                      pageLoading: dir.pageLoading,
                      onPage: goToPage,
                      selectedStudentId: _selectedStudentId,
                      classrooms: classOptions,
                      classroomFilter: _classroomFilter,
                      onClassroomChanged: _onClassroomChanged,
                      statusFilter: _statusFilter,
                      onStatusChanged: _onStatusChanged,
                      searchController: _searchController,
                      onQueryChanged: _onQueryChanged,
                      onQuerySubmitted: _onQuerySubmitted,
                      onClearSearch: _onClearSearch,
                      onSelectStudent: (id) => setState(() => _selectedStudentId = id),
                    ),
                  ),
                  Expanded(
                    child: _selectedStudentId == null
                        ? _EmptyState()
                        : _AccountDetailsPanel(
                            studentId: _selectedStudentId!,
                            processingPayment: _processingPayment,
                            onProcessPayment: _handlePayment,
                            onSelectStudent: (id) => setState(() => _selectedStudentId = id),
                            onBack: () => setState(() => _selectedStudentId = null),
                          ),
                  ),
                ],
              );
            },
          );
        },
        loading: () => const Padding(
          padding: EdgeInsets.only(top: AbmTokens.s16),
          child: AbmListSkeleton(rows: 8),
        ),
        error: (err, _) => AbmError(
          message: friendlyErrorMessage(err),
          onRetry: () =>
              ref.invalidate(accountsDirectoryProvider(_query, _classroomFilter, _statusFilter)),
        ),
      ),
    );
  }

  Future<void> _handlePayment(
    String studentId,
    double amount,
    List<String> items, {
    String? monthLabel,
    List<String>? monthLabels,
  }) async {
    setState(() => _processingPayment = true);
    try {
      final receipt = await ref.read(accountRepositoryProvider).processPayment(
            studentId: studentId,
            amount: amount,
            items: items,
            monthLabel: monthLabel,
            monthLabels: monthLabels,
          );
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(studentId));
      ref.invalidate(feeLedgerProvider(studentId));

      if (mounted) {
        if (receipt.carriedForward.isNotEmpty) {
          final cfNames = receipt.carriedForward.map((c) => c.title).join(', ');
          final targetM = receipt.carriedForward.first.toMonth;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Carried forward $cfNames to $targetM.'),
              backgroundColor: AbmTokens.brand,
            ),
          );
        }
        // Auto-show invoice dialog immediately after payment
        _showInvoiceDialog(
          context: context,
          studentId: studentId,
          receipt: receipt,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _processingPayment = false);
    }
  }

  void _showInvoiceDialog({
    required BuildContext context,
    required String studentId,
    required ReceiptHistoryItem receipt,
  }) {
    final student = _pageItems.where((s) => s.studentId == studentId);
    if (student.isEmpty) return;

    final s = student.first;
    final details = StudentAccountDetails(
      summary: s,
      monthLabel: receipt.monthLabel,
      lineItems: receipt.lineItems,
      totalDue: receipt.totalDue,
      totalPaid: receipt.totalPaid,
      balance: 0,
      status: receipt.status,
      receiptNumber: receipt.receiptNumber,
      history: [receipt],
    );
    showDialog(
      context: context,
      builder: (ctx) => _InvoiceDialog(details: details, receipt: receipt),
    );
  }
}

// ─── Mobile Layout ─────────────────────────────────────────────────────────────

class _MobileLayout extends StatelessWidget {
  const _MobileLayout({
    required this.summaries,
    required this.total,
    required this.page,
    required this.totalPages,
    required this.pageLoading,
    required this.onPage,
    required this.selectedStudentId,
    required this.processingPayment,
    required this.onSelectStudent,
    required this.onProcessPayment,
    required this.searchController,
    required this.query,
    required this.onQueryChanged,
    required this.onQuerySubmitted,
    required this.onClearSearch,
    required this.classrooms,
    required this.classroomFilter,
    required this.onClassroomChanged,
    required this.statusFilter,
    required this.onStatusChanged,
  });

  final List<AccountSummary> summaries;
  final int total;
  final int page;
  final int totalPages;
  final bool pageLoading;
  final ValueChanged<int> onPage;
  final String? selectedStudentId;
  final bool processingPayment;
  final void Function(String id) onSelectStudent;
  final Future<void> Function(String studentId, double amount, List<String> items, {String? monthLabel, List<String>? monthLabels}) onProcessPayment;
  final TextEditingController searchController;
  final String query;
  final void Function(String) onQueryChanged;
  final void Function(String) onQuerySubmitted;
  final VoidCallback onClearSearch;
  final List<String> classrooms;
  final String classroomFilter;
  final void Function(String) onClassroomChanged;
  final String statusFilter;
  final void Function(String) onStatusChanged;

  @override
  Widget build(BuildContext context) {
    if (selectedStudentId != null && selectedStudentId!.isNotEmpty) {
      return _AccountDetailsPanel(
        studentId: selectedStudentId!,
        processingPayment: processingPayment,
        onProcessPayment: onProcessPayment,
        onSelectStudent: onSelectStudent,
        onBack: () => onSelectStudent(''),
      );
    }

    return _Sidebar(
      summaries: summaries,
      total: total,
      page: page,
      totalPages: totalPages,
      pageLoading: pageLoading,
      onPage: onPage,
      selectedStudentId: selectedStudentId,
      classrooms: classrooms,
      classroomFilter: classroomFilter,
      onClassroomChanged: onClassroomChanged,
      statusFilter: statusFilter,
      onStatusChanged: onStatusChanged,
      searchController: searchController,
      onQueryChanged: onQueryChanged,
      onQuerySubmitted: onQuerySubmitted,
      onClearSearch: onClearSearch,
      onSelectStudent: onSelectStudent,
      isMobileFullPage: true,
    );
  }
}

// ─── Sidebar ───────────────────────────────────────────────────────────────────

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.summaries,
    required this.total,
    required this.page,
    required this.totalPages,
    required this.pageLoading,
    required this.onPage,
    required this.selectedStudentId,
    required this.classrooms,
    required this.classroomFilter,
    required this.onClassroomChanged,
    required this.statusFilter,
    required this.onStatusChanged,
    required this.searchController,
    required this.onQueryChanged,
    required this.onQuerySubmitted,
    required this.onClearSearch,
    required this.onSelectStudent,
    this.isMobileFullPage = false,
  });

  final List<AccountSummary> summaries;
  final int total;
  final int page;
  final int totalPages;
  final bool pageLoading;
  final ValueChanged<int> onPage;
  final String? selectedStudentId;
  final List<String> classrooms;
  final String classroomFilter;
  final void Function(String) onClassroomChanged;
  final String statusFilter;
  final void Function(String) onStatusChanged;
  final TextEditingController searchController;
  final void Function(String) onQueryChanged;
  final void Function(String) onQuerySubmitted;
  final VoidCallback onClearSearch;
  final void Function(String id) onSelectStudent;
  final bool isMobileFullPage;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        border: isMobileFullPage ? null : const Border(right: AbmTokens.hairSide),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: EdgeInsets.fromLTRB(
              AbmTokens.s16,
              isMobileFullPage ? MediaQuery.of(context).padding.top + AbmTokens.s12 : AbmTokens.s24,
              AbmTokens.s16,
              AbmTokens.s12,
            ),
            decoration: const BoxDecoration(
              color: AbmTokens.canvas,
              border: AbmTokens.hairBottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Fee Collection', style: AbmType.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: AbmTokens.s8),
                    // Collect for a whole family (siblings) in one receipt.
                    AbmButton(
                      label: 'Families',
                      kind: AbmButtonKind.secondary,
                      icon: LucideIcons.users,
                      onPressed: () => context.push(RouteNames.familyFees),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: AbmTokens.s4),
                  child: Text(
                    '$total students${totalPages > 1 ? ' • page $page of $totalPages' : ''}',
                    style: AbmType.secondary,
                  ),
                ),
                const SizedBox(height: AbmTokens.s12),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: searchController,
                  builder: (context, val, _) => TextField(
                    controller: searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: onQueryChanged,
                    onSubmitted: onQuerySubmitted,
                    style: AbmType.body,
                    decoration: InputDecoration(
                      hintText: 'Search name, ID, parent or phone...',
                      hintStyle: AbmType.secondary,
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                      suffixIcon: val.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                              tooltip: 'Clear search',
                              onPressed: onClearSearch,
                            )
                          : null,
                      filled: true,
                      fillColor: AbmTokens.fill,
                      border: const OutlineInputBorder(
                        borderRadius: AbmTokens.br8,
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: AbmTokens.s12),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Classroom filter chips
          if (classrooms.length > 1) ...[
            const SizedBox(height: AbmTokens.s8),
            AbmFilterChips(
              labels: classrooms,
              selected: classroomFilter,
              onSelected: onClassroomChanged,
            ),
            const SizedBox(height: AbmTokens.s8),
            const AbmHairline(),
          ],

          // Fee-status filter (All / owes money / fully paid)
          Padding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s12),
            child: Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Fees', style: AbmType.tiny),
                ...const [
                  ('All', 'all'),
                  ('Pending', 'pending'),
                  ('Paid', 'paid'),
                ].map((opt) {
                  return AbmChip(
                    label: opt.$1,
                    selected: statusFilter == opt.$2,
                    onTap: () => onStatusChanged(opt.$2),
                  );
                }),
              ],
            ),
          ),
          const AbmHairline(),

          // Student list
          Expanded(
            child: summaries.isEmpty
                ? const AbmEmpty(icon: LucideIcons.searchX, title: 'No students found')
                : ListView.builder(
                    padding: EdgeInsets.fromLTRB(AbmTokens.s12, AbmTokens.s12, AbmTokens.s12,
                        isMobileFullPage && totalPages <= 1 ? AbmTokens.s32 * 3 : AbmTokens.s12),
                    itemCount: summaries.length,
                    itemBuilder: (context, index) {
                      final s = summaries[index];
                      final isSelected = s.studentId == selectedStudentId;
                      return _StudentTile(
                        summary: s,
                        isSelected: isSelected,
                        onTap: () => onSelectStudent(s.studentId),
                      );
                    },
                  ),
          ),
          if (totalPages > 1)
            Padding(
              padding: EdgeInsets.fromLTRB(AbmTokens.s12, 0, AbmTokens.s12,
                  isMobileFullPage ? AbmTokens.s32 * 3 : AbmTokens.s12),
              child: _PaginationBar(
                page: page,
                totalPages: totalPages,
                total: total,
                loading: pageLoading,
                onPage: onPage,
              ),
            ),
        ],
      ),
    );
  }
}

/// Token-styled page control: ‹‹ ‹  Page X of Y  › ›› (1-based). Buttons
/// disable at the bounds and while [loading].
class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.page,
    required this.totalPages,
    required this.total,
    required this.onPage,
    this.loading = false,
  });

  final int page;
  final int totalPages;
  final int total;
  final ValueChanged<int> onPage;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final canPrev = page > 1 && !loading;
    final canNext = page < totalPages && !loading;

    Widget btn(IconData icon, bool enabled, int target, String tip) => IconButton(
          icon: Icon(icon, size: 20),
          tooltip: tip,
          color: AbmTokens.brand,
          disabledColor: AbmTokens.muted.withValues(alpha: 0.35),
          onPressed: enabled ? () => onPage(target) : null,
          visualDensity: VisualDensity.compact,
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8),
            child: loading
                ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Page $page of ${totalPages < 1 ? 1 : totalPages}', style: AbmType.name),
          ),
          btn(LucideIcons.chevronRight, canNext, page + 1, 'Next'),
          btn(LucideIcons.chevronsRight, canNext, totalPages, 'Last page'),
        ],
      ),
    );
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({
    required this.summary,
    required this.isSelected,
    required this.onTap,
  });
  final AccountSummary summary;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor = summary.status == 'Paid'
        ? AbmTokens.success
        : summary.status == 'Partially Paid'
            ? AbmTokens.warning
            : AbmTokens.danger;

    return Padding(
      padding: const EdgeInsets.only(bottom: AbmTokens.s8),
      child: AbmPressable(
        onTap: onTap,
        semanticLabel: summary.fullName,
        child: Container(
          padding: const EdgeInsets.all(AbmTokens.s12),
          decoration: BoxDecoration(
            color: isSelected ? AbmTokens.brandSoft : AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: isSelected ? AbmTokens.brand : AbmTokens.hairline),
          ),
          child: Row(
            children: [
              AbmAvatar(
                name: summary.fullName,
                photoUrl: summary.photoUrl,
                radius: 22,
                tint: statusColor,
                ring: summary.status != 'Paid',
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.fullName,
                      style: AbmType.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${summary.classroom} • ${summary.admissionNumber}',
                      style: AbmType.secondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AbmTokens.s8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _sar(summary.balance),
                    style: AbmType.secondary.copyWith(
                      color: summary.status == 'Paid' ? AbmTokens.success : statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s4),
                  _StatusBadge(status: summary.status),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Empty State ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const AbmEmpty(
      icon: LucideIcons.wallet,
      title: 'Select a student',
      message: 'Choose a student from the list to manage their fee collection',
    );
  }
}

// ─── Account Details Panel ─────────────────────────────────────────────────────

class _AccountDetailsPanel extends ConsumerStatefulWidget {
  const _AccountDetailsPanel({
    required this.studentId,
    required this.processingPayment,
    required this.onProcessPayment,
    required this.onBack,
    this.onSelectStudent,
  });

  final String studentId;
  final bool processingPayment;
  final Future<void> Function(String studentId, double amount, List<String> items, {String? monthLabel, List<String>? monthLabels}) onProcessPayment;
  final VoidCallback onBack;
  final void Function(String id)? onSelectStudent;

  @override
  ConsumerState<_AccountDetailsPanel> createState() => _AccountDetailsPanelState();
}

class _AccountDetailsPanelState extends ConsumerState<_AccountDetailsPanel> {
  final TextEditingController _amountController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detailsAsync = ref.watch(studentAccountDetailsProvider(widget.studentId));

    return detailsAsync.when(
      data: (details) {
        if (_amountController.text.isEmpty) {
          _amountController.text = details.balance.toStringAsFixed(0);
        }
        return _buildContent(context, details);
      },
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AbmTokens.s16),
        child: AbmListSkeleton(rows: 6),
      ),
      error: (err, _) => AbmError(message: friendlyErrorMessage(err)),
    );
  }

  Widget _buildContent(BuildContext context, StudentAccountDetails details) {
    final topPadding = context.isMobile
        ? MediaQuery.of(context).padding.top + AbmTokens.s12
        : AbmTokens.s32;
    final bottomPadding = context.isMobile ? AbmTokens.s32 * 3 : AbmTokens.s32;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        context.isMobile ? AbmTokens.s16 : AbmTokens.s32,
        topPadding,
        context.isMobile ? AbmTokens.s16 : AbmTokens.s32,
        bottomPadding,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentWide),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                children: [
                  if (context.isMobile || MediaQuery.sizeOf(context).width < 760) ...[
                    AbmIconButton(
                      icon: LucideIcons.arrowLeft,
                      tooltip: 'Back to student list',
                      onTap: widget.onBack,
                    ),
                    const SizedBox(width: AbmTokens.s4),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Fee Collection', style: AbmType.title),
                        Text('Current month: ${details.monthLabel}', style: AbmType.secondary),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s24),

              // Student header card
              _StudentHeaderCard(details: details),
              if (details.siblings.isNotEmpty) ...[
                const SizedBox(height: AbmTokens.s12),
                _SiblingsContextCard(
                  siblings: details.siblings,
                  familyKey: details.familyKey,
                  onSelectStudent: widget.onSelectStudent,
                ),
              ],
              const SizedBox(height: AbmTokens.s24),

              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 740) {
                    return Column(
                      children: [
                        _FeeBreakdownCard(
                          details: details,
                          amountController: _amountController,
                          processingPayment: widget.processingPayment,
                          onProcessPayment: widget.onProcessPayment,
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        _PaymentHistoryCard(details: details),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 55,
                        child: _FeeBreakdownCard(
                          details: details,
                          amountController: _amountController,
                          processingPayment: widget.processingPayment,
                          onProcessPayment: widget.onProcessPayment,
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s24),
                      Expanded(
                        flex: 45,
                        child: _PaymentHistoryCard(details: details),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AbmTokens.s24),
              _LedgerCard(studentId: widget.studentId),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Student Header Card ───────────────────────────────────────────────────────

class _StudentHeaderCard extends ConsumerWidget {
  const _StudentHeaderCard({required this.details});
  final StudentAccountDetails details;

  Future<void> _openEditDiscountDialog(BuildContext context, WidgetRef ref) async {
    final s = details.summary;
    final ctrl = TextEditingController(
      text: s.feeDiscount > 0 ? s.feeDiscount.toStringAsFixed(0) : '',
    );
    var hasConcession = s.hasConcession;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Row(
            children: [
              Icon(LucideIcons.badgePercent, size: 20),
              SizedBox(width: 8),
              Text('Edit Student Fee / Discount'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${s.fullName} (${s.admissionNumber})',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Monthly Tuition Discount (SAR)',
                  hintText: 'e.g. 35 (0 = use auto sibling rule)',
                  prefixText: 'SAR ',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('50% Tuition Concession'),
                value: hasConcession,
                onChanged: (v) => setDlg(() => hasConcession = v == true),
              ),
              const SizedBox(height: 4),
              Text(
                'Updates this student\'s monthly rate and recalculates untouched Pending bills.',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(color: AbmTokens.muted),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final raw = ctrl.text.trim();
    ctrl.dispose();
    if (confirmed != true) return;
    final parsed = raw.isEmpty ? 0.0 : double.tryParse(raw);
    if (parsed == null || parsed < 0) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid non-negative amount.')),
        );
      }
      return;
    }
    try {
      await ref.read(accountRepositoryProvider).setStudentFeeDiscount(
            s.studentId,
            feeDiscount: parsed,
            hasConcession: hasConcession,
          );
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(s.studentId));
      ref.invalidate(feeLedgerProvider(s.studentId));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Student fee rate & pending bills updated.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = details.summary;
    final isPaid = details.status == 'Paid';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 480;
        final infoBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.fullName, style: AbmType.title),
            const SizedBox(height: 2),
            Text(
              '${s.admissionNumber} • ${s.classroom}${details.shift.isNotEmpty ? ' • ${details.shift}' : ''}',
              style: AbmType.secondary,
            ),
            Text(
              'Guardian: ${s.guardianName}',
              style: AbmType.secondary,
            ),
            if (s.effectiveDiscount > 0 || s.hasConcession || details.advanceBalance > 0) ...[
              const SizedBox(height: AbmTokens.s4),
              Wrap(
                spacing: AbmTokens.s8,
                runSpacing: AbmTokens.s4,
                children: [
                  if (s.effectiveDiscount > 0 || s.hasConcession)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AbmTokens.successSoft,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(
                        s.effectiveDiscount > 0
                            ? 'Discount active: ${_sar(s.effectiveDiscount)}/mo'
                            : '50% Tuition Concession active',
                        style: AbmType.tiny.copyWith(
                          color: AbmTokens.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (details.advanceBalance > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AbmTokens.brandSoft,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(
                        'Advance Credit: ${_sar(details.advanceBalance)}',
                        style: AbmType.tiny.copyWith(
                          color: AbmTokens.brand,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );

        final statusBlock = Column(
          crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            _StatusBadge(status: details.status),
            const SizedBox(height: AbmTokens.s8),
            if (!isPaid)
              Text(
                'Balance: ${_sar(details.balance)}',
                style: AbmType.secondary.copyWith(color: AbmTokens.danger, fontWeight: FontWeight.w600),
              )
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.checkCircle2, size: 14, color: AbmTokens.success),
                  const SizedBox(width: AbmTokens.s4),
                  Text('Cleared', style: AbmType.secondary.copyWith(color: AbmTokens.success)),
                ],
              ),
            const SizedBox(height: AbmTokens.s4),
            AbmButton(
              label: 'Edit Fee / Discount',
              kind: AbmButtonKind.text,
              icon: LucideIcons.pencil,
              onPressed: () => _openEditDiscountDialog(context, ref),
            ),
          ],
        );

        return Container(
          padding: const EdgeInsets.all(AbmTokens.s16),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: AbmTokens.hairAll,
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AbmAvatar(name: s.fullName, photoUrl: s.photoUrl, radius: 28),
                        const SizedBox(width: AbmTokens.s12),
                        Expanded(child: infoBlock),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    const AbmHairline(),
                    const SizedBox(height: AbmTokens.s8),
                    statusBlock,
                  ],
                )
              : Row(
                  children: [
                    AbmAvatar(name: s.fullName, photoUrl: s.photoUrl, radius: 32),
                    const SizedBox(width: AbmTokens.s16),
                    Expanded(child: infoBlock),
                    const SizedBox(width: AbmTokens.s12),
                    statusBlock,
                  ],
                ),
        );
      },
    );
  }
}

// ─── Fee Breakdown Card ────────────────────────────────────────────────────────

class _FeeBreakdownCard extends ConsumerStatefulWidget {
  const _FeeBreakdownCard({
    required this.details,
    required this.amountController,
    required this.processingPayment,
    required this.onProcessPayment,
  });

  final StudentAccountDetails details;
  final TextEditingController amountController;
  final bool processingPayment;
  final Future<void> Function(String studentId, double amount, List<String> items, {String? monthLabel, List<String>? monthLabels}) onProcessPayment;

  @override
  ConsumerState<_FeeBreakdownCard> createState() => _FeeBreakdownCardState();
}

class _FeeBreakdownCardState extends ConsumerState<_FeeBreakdownCard> {
  // Which fee items the office admin is collecting in this payment.
  late final Set<String> _selected = widget.details.lineItems.map((e) => e.title).toSet();

  // Multi-month selection state
  late List<String> _selectedMonths = [widget.details.monthLabel];
  String _preset = '1'; // '1', '2', '3', '6', 'custom'
  MultiMonthPreview? _monthPreview;
  bool _loadingPreview = false;

  // Optional fees configured for this grade (Admission / Exam / Book / Arts /
  // Sports …), offered as one-tap add-ons at collection time. Excludes the
  // recurring monthly tuition and transport, which the bill handles itself.
  List<AccountLineItem> _optionalFees = [];

  // The month row holds arrears (left) + current + upcoming months (right). It
  // starts scrolled to the far left, which clipped the current month's year and
  // hid the upcoming months — so we auto-centre the current month on first load.
  final ScrollController _monthScrollController = ScrollController();
  final GlobalKey _currentMonthKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.amountController.text = _totalCalculatedDue().toStringAsFixed(0);
      }
      _centerCurrentMonth();
    });
    _loadOptionalFees();
  }

  @override
  void didUpdateWidget(covariant _FeeBreakdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.details.summary.studentId != widget.details.summary.studentId) {
      _selectedMonths = [widget.details.monthLabel];
      _preset = '1';
      _monthPreview = null;
      _selected
        ..clear()
        ..addAll(widget.details.lineItems.map((e) => e.title));
      _loadOptionalFees();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.amountController.text = _totalCalculatedDue().toStringAsFixed(0);
          _centerCurrentMonth();
        }
      });
    } else if (oldWidget.details != widget.details) {
      _selected
        ..clear()
        ..addAll(widget.details.lineItems.map((e) => e.title));
      if (_selectedMonths.length > 1 ||
          (_selectedMonths.length == 1 && _selectedMonths.first != widget.details.monthLabel)) {
        _fetchPreview();
      } else {
        _monthPreview = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            widget.amountController.text = _totalCalculatedDue().toStringAsFixed(0);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _monthScrollController.dispose();
    super.dispose();
  }

  // Bring the current month into view (centred) so its full "Month YYYY" label
  // shows and the upcoming months beside it are visible/scrollable.
  void _centerCurrentMonth() {
    final ctx = _currentMonthKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.5,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    // Fallback: the current chip isn't built yet (far right after many arrears
    // months). Estimate its offset so the row still lands near it.
    if (!_monthScrollController.hasClients) return;
    final idx = _monthOptions.indexOf(widget.details.monthLabel);
    if (idx <= 0) return;
    const estChipWidth = 150.0; // chip + separator, approximate
    final target = (idx * estChipWidth - 120)
        .clamp(0.0, _monthScrollController.position.maxScrollExtent);
    _monthScrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  bool _isBaseMonthly(String t) {
    final l = t.toLowerCase();
    return l.contains('tuition') || l.contains('tution') || l.contains('monthly');
  }

  bool _isTransport(String t) {
    final l = t.toLowerCase();
    return l.contains('transport') || l.contains('bus');
  }

  // Pull the student's grade fee template and keep the non-tuition, non-transport
  // items as optional quick-add chips. Convenience only — silently skips if the
  // structure can't be fetched.
  Future<void> _loadOptionalFees() async {
    try {
      final instId = ref.read(selectedInstituteProvider).id;
      final structures =
          await ref.read(accountRepositoryProvider).getFeeStructures(instituteId: instId);
      final grade = widget.details.summary.classroom;
      final match = structures.where((s) => s.grade == grade).toList();
      if (match.isEmpty || !mounted) return;
      final seen = <String>{};
      final opts = <AccountLineItem>[];
      for (final it in match.first.lineItems) {
        if (_isBaseMonthly(it.title) || _isTransport(it.title)) continue;
        if (seen.add(it.title)) opts.add(it);
      }
      setState(() => _optionalFees = opts);
    } catch (_) {/* chips are optional; ignore */}
  }

  Future<void> _quickAddFee(AccountLineItem fee) async {
    if (widget.processingPayment) return;
    double amt = fee.amount;
    if (amt <= 0) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Assign ${fee.title}'),
          content: TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Amount (SAR)',
              hintText: 'e.g. 60',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Assign to month')),
          ],
        ),
      );
      final parsed = double.tryParse(ctrl.text.trim().replaceAll(',', '.'));
      ctrl.dispose();
      if (ok != true || parsed == null || parsed <= 0) return;
      amt = parsed;
    }

    try {
      // Assign optional / one-time fees to the currently selected month.
      final month = _selectedMonths.isNotEmpty ? _selectedMonths.first : widget.details.monthLabel;
      await ref.read(accountRepositoryProvider).addCharge(
            widget.details.summary.studentId,
            title: fee.title,
            amount: amt,
            monthLabels: [month],
          );
      if (!mounted) return;
      _selected.add(fee.title);
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(widget.details.summary.studentId));
      await _fetchPreview();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${fee.title} (${_sar(amt)}) assigned to $month'),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _refreshAfterFeeChange() async {
    ref.invalidate(accountsDirectoryProvider);
    ref.invalidate(studentAccountDetailsProvider(widget.details.summary.studentId));
  }

  // Admin: edit one fee line item's title/amount (recomputes the bill total).
  Future<void> _editLineItem(int index, AccountLineItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final titleCtrl = TextEditingController(text: item.title);
    final amtCtrl = TextEditingController(
        text: item.amount % 1 == 0 ? item.amount.toInt().toString() : item.amount.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit fee item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    final newTitle = titleCtrl.text.trim();
    final newAmount = double.tryParse(amtCtrl.text.trim().replaceAll(',', '.'));
    titleCtrl.dispose();
    amtCtrl.dispose();
    if (ok != true) return;
    if (newTitle.isEmpty || newAmount == null || newAmount < 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Enter a valid title and amount.')));
      return;
    }
    try {
      await ref.read(accountRepositoryProvider).editCharge(
            widget.details.summary.studentId,
            monthLabel: widget.details.monthLabel,
            index: index,
            newTitle: newTitle,
            newAmount: newAmount,
          );
      if (!mounted) return;
      await _refreshAfterFeeChange();
      messenger.showSnackBar(SnackBar(content: Text('${item.title} updated.')));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  // Admin: remove one fee line item from this month's bill.
  Future<void> _removeLineItem(int index, AccountLineItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove fee item'),
        content: Text('Remove "${item.title}" (${_sar(item.amount)}) from ${widget.details.monthLabel}? This reduces the bill total.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: AbmTokens.onBrand),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(accountRepositoryProvider).editCharge(
            widget.details.summary.studentId,
            monthLabel: widget.details.monthLabel,
            index: index,
            remove: true,
          );
      if (!mounted) return;
      await _refreshAfterFeeChange();
      messenger.showSnackBar(SnackBar(content: Text('${item.title} removed.')));
    } catch (e) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Widget _lineItemMenu(int index, AccountLineItem item) => PopupMenuButton<String>(
        icon: const Icon(LucideIcons.moreVertical, size: 16, color: AbmTokens.muted),
        padding: EdgeInsets.zero,
        tooltip: 'Edit fee',
        onSelected: (v) {
          if (v == 'edit') _editLineItem(index, item);
          if (v == 'remove') _removeLineItem(index, item);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'remove', child: Text('Remove')),
        ],
      );

  String _historyLine(FeeHistoryItem h) {
    switch (h.action) {
      case 'add':
        return 'Added ${h.title} (${_sar(h.amount)})';
      case 'remove':
        return 'Removed ${h.title} (${_sar(h.amount)})';
      case 'edit':
        final renamed = (h.oldTitle != null && h.oldTitle != h.title) ? ' · renamed from ${h.oldTitle}' : '';
        return 'Edited ${h.title}: ${_sar(h.oldAmount ?? 0)} → ${_sar(h.amount)}$renamed';
      case 'carry_forward':
        return 'Carry forward: ${h.title} (${_sar(h.amount)})';
      case 'payment_edit':
        return 'Payment edited (#${h.receiptNumber}): ${_sar(h.oldAmount ?? 0)} → ${_sar(h.amount)}';
      case 'payment_void':
        return 'Payment voided (#${h.receiptNumber}): ${_sar(h.oldAmount ?? 0)}';
      default:
        return h.title;
    }
  }

  // #3 — the breakup change & audit log so the admin can cross-verify the total.
  Widget _feeHistorySection(StudentAccountDetails details) {
    Color badge(String a) {
      switch (a) {
        case 'add':
          return AbmTokens.success;
        case 'remove':
        case 'payment_void':
          return AbmTokens.danger;
        case 'carry_forward':
          return AbmTokens.brand;
        default:
          return AbmTokens.warning;
      }
    }
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: AbmTokens.s4),
        leading: const Icon(LucideIcons.history, size: 16, color: AbmTokens.muted),
        title: Text('Fee & audit history (${details.feeHistory.length})',
            style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600)),
        children: [
          for (final h in details.feeHistory.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 5),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: badge(h.action), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: AbmTokens.s8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_historyLine(h), style: AbmType.secondary.copyWith(color: AbmTokens.ink)),
                        if (h.reason.isNotEmpty)
                          Text(h.reason, style: AbmType.tiny.copyWith(color: AbmTokens.muted)),
                        Text(
                          [
                            if (h.by.isNotEmpty) 'by ${h.by}',
                            if (h.at != null) DateFormat('dd MMM yyyy, hh:mm a').format(h.at!.toLocal()),
                          ].join(' · '),
                          style: AbmType.tiny,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<String> get _monthOptions {
    final now = DateTime.now();
    final labels = <String>{};
    // Include past 3 months
    for (int i = -3; i < 0; i++) {
      labels.add(DateFormat('MMMM yyyy').format(DateTime(now.year, now.month + i, 1)));
    }
    // Include current month
    labels.add(widget.details.monthLabel);
    // Include next 11 months (up to 12 months ahead)
    for (int i = 1; i <= 11; i++) {
      labels.add(DateFormat('MMMM yyyy').format(DateTime(now.year, now.month + i, 1)));
    }
    final sorted = labels.toList()
      ..sort((a, b) => DateFormat('MMMM yyyy').parse(a).compareTo(DateFormat('MMMM yyyy').parse(b)));
    return sorted;
  }

  void _applyPreset(int count) {
    try {
      final baseDate = DateFormat('MMMM yyyy').parse(widget.details.monthLabel);
      final months = <String>[];
      for (int i = 0; i < count; i++) {
        months.add(DateFormat('MMMM yyyy').format(DateTime(baseDate.year, baseDate.month + i, 1)));
      }
      setState(() {
        _preset = '$count';
        _selectedMonths = months;
      });
      _updateCalculations();
    } catch (_) {}
  }

  void _toggleMonth(String month) {
    setState(() {
      if (_selectedMonths.contains(month)) {
        if (_selectedMonths.length > 1) {
          _selectedMonths.remove(month);
        }
      } else {
        _selectedMonths.add(month);
      }
      _selectedMonths.sort((a, b) => DateFormat('MMMM yyyy').parse(a).compareTo(DateFormat('MMMM yyyy').parse(b)));
      _preset = 'custom';
    });
    _updateCalculations();
  }

  List<AccountLineItem> get _displayedLineItems {
    if (_selectedMonths.length == 1 &&
        _monthPreview != null &&
        _monthPreview!.months.length == 1 &&
        _monthPreview!.months.first.lineItems.isNotEmpty) {
      return _monthPreview!.months.first.lineItems;
    }
    return widget.details.lineItems;
  }

  double _baseUnitTotal() => _displayedLineItems
      .where((i) => _selected.contains(i.title))
      .fold(0.0, (s, i) => s + i.amount);

  double _totalCalculatedDue() {
    if (_monthPreview != null && _monthPreview!.monthsCount == _selectedMonths.length) {
      final items = _displayedLineItems;
      if (_selected.length < items.length) {
        return _baseUnitTotal() * _selectedMonths.length;
      }
      return _monthPreview!.totalBalance;
    }
    if (_selectedMonths.length == 1 && _selectedMonths.first == widget.details.monthLabel) {
      if (_selected.length < widget.details.lineItems.length) {
        return _baseUnitTotal();
      }
      return widget.details.balance;
    }
    return _baseUnitTotal() * _selectedMonths.length;
  }

  void _updateCalculations() {
    final due = _totalCalculatedDue();
    widget.amountController.text = due.toStringAsFixed(0);
    _fetchPreview();
  }

  Future<void> _fetchPreview() async {
    if (_selectedMonths.isEmpty) return;
    setState(() => _loadingPreview = true);
    try {
      final preview = await ref.read(accountRepositoryProvider).previewMonths(
            studentId: widget.details.summary.studentId,
            monthLabels: _selectedMonths,
          );
      if (mounted) {
        setState(() {
          _monthPreview = preview;
          _loadingPreview = false;
          if (_selectedMonths.length == 1 && preview.months.length == 1 && preview.months.first.lineItems.isNotEmpty) {
            _selected
              ..clear()
              ..addAll(preview.months.first.lineItems.map((e) => e.title));
          }
          if (_selected.length == _displayedLineItems.length) {
            widget.amountController.text = preview.totalBalance.toStringAsFixed(0);
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  void _toggleItem(String title) {
    setState(() {
      if (_selected.contains(title)) {
        _selected.remove(title);
      } else {
        _selected.add(title);
      }
      widget.amountController.text = _totalCalculatedDue().toStringAsFixed(0);
    });
  }

  Future<void> _openAddCharge() async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AddChargeDialog(
        studentId: widget.details.summary.studentId,
        monthOptions: _monthOptions,
        initialMonths: List<String>.from(_selectedMonths),
      ),
    );
    if (res != null && mounted) {
      // Pre-tick the newly-added item and refresh the breakdown so the new
      // line (and balance) show immediately and are included in the collection.
      _selected.add(res['title'] as String);
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(widget.details.summary.studentId));
      final count = res['count'] as int;
      final amt = (res['amount'] as num).toStringAsFixed(0);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${res['title']} (SAR $amt) added to '
            '$count month${count == 1 ? '' : 's'}'),
      ));
    }
  }

  bool get _isFullyPaid {
    if (_selectedMonths.length == 1 && _selectedMonths.first == widget.details.monthLabel) {
      return widget.details.status == 'Paid';
    }
    if (_monthPreview != null && _monthPreview!.monthsCount == _selectedMonths.length) {
      return _monthPreview!.totalBalance <= 0;
    }
    return false;
  }

  Widget _presetChip({required String label, required int count, required bool active}) {
    return AbmChip(
      label: label,
      selected: active,
      onTap: () => _applyPreset(count),
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final amountController = widget.amountController;
    final processingPayment = widget.processingPayment;
    final onProcessPayment = widget.onProcessPayment;
    final isPaid = _isFullyPaid;
    final totalDue = _totalCalculatedDue();

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card header
          Container(
            padding: const EdgeInsets.all(AbmTokens.s16),
            decoration: const BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r12)),
              border: AbmTokens.hairBottom,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s8),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: const Icon(LucideIcons.fileText, color: AbmTokens.brand, size: 20),
                ),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fee Collection', style: AbmType.section),
                      Text(
                        _selectedMonths.length > 1
                            ? '${_selectedMonths.length} Months (${_selectedMonths.first} – ${_selectedMonths.last})'
                            : details.monthLabel,
                        style: AbmType.secondary,
                      ),
                    ],
                  ),
                ),
                if (details.receiptNumber != null && _selectedMonths.length == 1 && details.status == 'Paid')
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                    decoration: BoxDecoration(
                      color: AbmTokens.successSoft,
                      borderRadius: AbmTokens.br8,
                      border: Border.all(color: AbmTokens.success.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '#${details.receiptNumber}',
                      style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),

          // Duration Presets Section
          Padding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.calendarRange, size: 16, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s8),
                    Text(
                      'PAYMENT DURATION',
                      style: AbmType.tiny.copyWith(
                        color: AbmTokens.brand,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const Spacer(),
                    if (_selectedMonths.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                        decoration: const BoxDecoration(
                          color: AbmTokens.brandSoft,
                          borderRadius: AbmTokens.brFull,
                        ),
                        child: Text(
                          '${_selectedMonths.length} Months Selected',
                          style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s8),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s8,
                  children: [
                    _presetChip(label: '1 Month', count: 1, active: _preset == '1'),
                    _presetChip(label: '2 Months', count: 2, active: _preset == '2'),
                    _presetChip(label: '3 Months (Quarter)', count: 3, active: _preset == '3'),
                    _presetChip(label: '6 Months (Half Year)', count: 6, active: _preset == '6'),
                  ],
                ),
              ],
            ),
          ),

          // Month Selection Chips with Left/Right Scroll Controls & Mouse Drag Support
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: AbmTokens.s8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Select / Toggle Months',
                            style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '· arrears ← | → upcoming',
                            style: AbmType.tiny,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    // Quick jump to current month button
                    AbmPressable(
                      onTap: _centerCurrentMonth,
                      semanticLabel: 'Current Month',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.calendar, size: 12, color: AbmTokens.brand),
                            const SizedBox(width: AbmTokens.s4),
                            Text(
                              'Current Month',
                              style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s8),
                Row(
                  children: [
                    // Scroll Left Button (Arrears)
                    _ScrollArrowButton(
                      icon: LucideIcons.chevronLeft,
                      tooltip: 'Scroll to earlier / arrears months',
                      onPressed: () {
                        if (!_monthScrollController.hasClients) return;
                        final target = (_monthScrollController.offset - 220.0)
                            .clamp(0.0, _monthScrollController.position.maxScrollExtent);
                        _monthScrollController.animateTo(
                          target,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                        );
                      },
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    // Horizontal Months List with Mouse Drag & Wheel Support
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: Listener(
                          onPointerSignal: (pointerSignal) {
                            if (pointerSignal is PointerScrollEvent && _monthScrollController.hasClients) {
                              final delta = pointerSignal.scrollDelta.dx != 0
                                  ? pointerSignal.scrollDelta.dx
                                  : pointerSignal.scrollDelta.dy;
                              if (delta != 0) {
                                final target = (_monthScrollController.offset + delta)
                                    .clamp(0.0, _monthScrollController.position.maxScrollExtent);
                                _monthScrollController.jumpTo(target);
                              }
                            }
                          },
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              dragDevices: {
                                PointerDeviceKind.touch,
                                PointerDeviceKind.mouse,
                                PointerDeviceKind.trackpad,
                                PointerDeviceKind.stylus,
                              },
                            ),
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              controller: _monthScrollController,
                              physics: const AlwaysScrollableScrollPhysics(),
                              itemCount: _monthOptions.length,
                              separatorBuilder: (_, index) => const SizedBox(width: AbmTokens.s8),
                              itemBuilder: (ctx, idx) {
                                final m = _monthOptions[idx];
                                final isSelected = _selectedMonths.contains(m);
                                final isCurrent = m == details.monthLabel;
                                final isPast = DateFormat('MMMM yyyy').parse(m).isBefore(
                                      DateFormat('MMMM yyyy').parse(details.monthLabel),
                                    );

                                return ChoiceChip(
                                  key: isCurrent ? _currentMonthKey : null,
                                  selected: isSelected,
                                  onSelected: (_) => _toggleMonth(m),
                                  selectedColor: AbmTokens.brand,
                                  backgroundColor: AbmTokens.fill,
                                  side: BorderSide(
                                    color: isSelected
                                        ? AbmTokens.brand
                                        : (isCurrent ? AbmTokens.brand.withValues(alpha: 0.5) : AbmTokens.hairline),
                                  ),
                                  avatar: isSelected
                                      ? const Icon(LucideIcons.check, size: 14, color: AbmTokens.onBrand)
                                      : null,
                                  label: Text(
                                    m + (isCurrent ? ' (Current)' : (isPast ? ' (Arrears)' : ' (Upcoming)')),
                                    style: AbmType.tiny.copyWith(
                                      color: isSelected ? AbmTokens.onBrand : AbmTokens.ink,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    // Scroll Right Button (Upcoming)
                    _ScrollArrowButton(
                      icon: LucideIcons.chevronRight,
                      tooltip: 'Scroll to upcoming months',
                      onPressed: () {
                        if (!_monthScrollController.hasClients) return;
                        final target = (_monthScrollController.offset + 220.0)
                            .clamp(0.0, _monthScrollController.position.maxScrollExtent);
                        _monthScrollController.animateTo(
                          target,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOutCubic,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Multi-month summary highlight card
          if (_selectedMonths.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s4, AbmTokens.s16, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br12,
                  border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.calendarCheck, size: 18, color: AbmTokens.brand),
                    const SizedBox(width: AbmTokens.s8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Paying for ${_selectedMonths.length} Months Upfront',
                            style: AbmType.name.copyWith(color: AbmTokens.brand),
                          ),
                          Text(
                            _selectedMonths.join(' • '),
                            style: AbmType.tiny,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (_loadingPreview)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
            ),

          // Line items breakdown
          Padding(
            padding: const EdgeInsets.all(AbmTokens.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_displayedLineItems.isEmpty)
                  Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AbmTokens.s16),
                        decoration: BoxDecoration(
                          color: AbmTokens.warningSoft,
                          borderRadius: AbmTokens.br12,
                          border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.alertTriangle, size: 16, color: AbmTokens.warning),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(
                              child: Text(
                                'No fee template found for this grade. Set up a Fee Structure in Fee Setup, then tap Recalculate.',
                                style: AbmType.secondary.copyWith(color: AbmTokens.warning),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AbmTokens.s12),
                      AbmButton(
                        label: 'Recalculate Fees from Fee Structure',
                        kind: AbmButtonKind.secondary,
                        icon: LucideIcons.refreshCw,
                        expand: true,
                        onPressed: processingPayment
                            ? null
                            : () async {
                                try {
                                  await ref.read(accountRepositoryProvider).recalculateFees(details.summary.studentId);
                                  ref.invalidate(accountsDirectoryProvider);
                                  ref.invalidate(studentAccountDetailsProvider(details.summary.studentId));
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(friendlyErrorMessage(e))),
                                    );
                                  }
                                }
                              },
                      ),
                    ],
                  )
                else ...[
                  if (!isPaid)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AbmTokens.s4),
                      child: Text(
                        _selectedMonths.length > 1
                            ? 'Fee breakdown per category (multiplied for ${_selectedMonths.length} months)'
                            : 'Tick the fee items to collect',
                        style: AbmType.secondary,
                      ),
                    ),
                  ..._displayedLineItems.asMap().entries.map((entry) {
                    final item = entry.value;
                    final isLast = entry.key == _displayedLineItems.length - 1;
                    final selected = _selected.contains(item.title);
                    final count = _selectedMonths.length;
                    final multiAmount = item.amount * count;

                    return Column(
                      children: [
                        if (isPaid)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: AbmTokens.s8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        count > 1 ? '${item.title} ($count months)' : item.title,
                                        style: AbmType.body,
                                      ),
                                      const SizedBox(height: 2),
                                      _FeeItemBadges(item: item, isPaid: true),
                                    ],
                                  ),
                                ),
                                Text(
                                  _sar(multiAmount),
                                  style: AbmType.name,
                                ),
                                _lineItemMenu(entry.key, item),
                              ],
                            ),
                          )
                        else
                          InkWell(
                            onTap: () => _toggleItem(item.title),
                            borderRadius: AbmTokens.br8,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 34,
                                    child: Checkbox(
                                      value: selected,
                                      onChanged: (_) => _toggleItem(item.title),
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      activeColor: AbmTokens.brand,
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item.title, style: AbmType.body),
                                        const SizedBox(height: 2),
                                        _FeeItemBadges(item: item, isPaid: false),
                                        if (count > 1)
                                          Text(
                                            '${_sar(item.amount)} × $count months',
                                            style: AbmType.tiny,
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    _sar(multiAmount),
                                    style: AbmType.name.copyWith(
                                      color: selected ? AbmTokens.ink : AbmTokens.muted.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  _lineItemMenu(entry.key, item),
                                ],
                              ),
                            ),
                          ),
                        if (!isLast) const AbmHairline(),
                      ],
                    );
                  }),
                  if (!isPaid && _selectedMonths.length == 1 && _selected.isNotEmpty && _selected.length < _displayedLineItems.length)
                    Container(
                      margin: const EdgeInsets.only(top: AbmTokens.s8),
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                      decoration: BoxDecoration(
                        color: AbmTokens.warningSoft,
                        borderRadius: AbmTokens.br8,
                        border: Border.all(color: AbmTokens.warning.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.forward, size: 15, color: AbmTokens.warning),
                          const SizedBox(width: AbmTokens.s8),
                          Expanded(
                            child: Text(
                              'Unchecked items (${_displayedLineItems.where((i) => !_selected.contains(i.title)).map((i) => i.title).join(', ')}) will automatically carry forward to the next month.',
                              style: AbmType.tiny.copyWith(color: AbmTokens.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (details.feeHistory.isNotEmpty) _feeHistorySection(details),
                ],

                // Quick-add: expose per-month assignment for Admission Fee, Sports Fee,
                // Arts Fee, and Exam Fee alongside grade optional fees.
                Builder(builder: (context) {
                  final onBill = _displayedLineItems.map((e) => e.title.toLowerCase()).toSet();
                  final mergedMap = <String, AccountLineItem>{};
                  for (final f in _optionalFees) {
                    mergedMap[f.title.toLowerCase()] = f;
                  }
                  for (final af in details.assignableFeeTypes) {
                    mergedMap.putIfAbsent(
                      af.title.toLowerCase(),
                      () => AccountLineItem(title: af.title, amount: af.amount, optional: true),
                    );
                  }
                  final avail = mergedMap.values
                      .where((f) => !onBill.contains(f.title.toLowerCase()))
                      .toList();
                  if (avail.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AbmTokens.s8, bottom: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPaid
                              ? 'Assign optional fee to this month (reopens paid bill)'
                              : 'Assign fee to ${_selectedMonths.isNotEmpty ? _selectedMonths.first : details.monthLabel}',
                          style: AbmType.tiny.copyWith(color: isPaid ? AbmTokens.warning : AbmTokens.muted),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Wrap(
                          spacing: AbmTokens.s8,
                          runSpacing: AbmTokens.s8,
                          children: avail
                              .map((f) => ActionChip(
                                    backgroundColor: AbmTokens.fill,
                                    side: AbmTokens.hairSide,
                                    avatar: const Icon(LucideIcons.plus, size: 14, color: AbmTokens.brand),
                                    label: Text(
                                      f.amount > 0 ? '${f.title} · ${_sar(f.amount)}' : '${f.title} · Set SAR',
                                      style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
                                    ),
                                    onPressed: processingPayment ? null : () => _quickAddFee(f),
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                  );
                }),

                // Manual / ad-hoc charge (a custom amount or a fee not in the
                // template) for the selected month(s), added on top of the above.
                Align(
                  alignment: Alignment.centerLeft,
                  child: AbmButton(
                    label: isPaid ? 'Add another charge (reopens bill)' : 'Other / custom charge',
                    kind: AbmButtonKind.text,
                    icon: LucideIcons.plus,
                    onPressed: processingPayment ? null : _openAddCharge,
                  ),
                ),

                const SizedBox(height: AbmTokens.s12),
                // Total Balance row
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectedMonths.length > 1
                              ? 'Total Balance (${_selectedMonths.length} Months)'
                              : 'Balance',
                          style: AbmType.name,
                        ),
                      ),
                      Text(
                        _sar(totalDue),
                        style: AbmType.section.copyWith(
                          color: totalDue > 0 ? AbmTokens.danger : AbmTokens.success,
                        ),
                      ),
                    ],
                  ),
                ),

                if (!isPaid) ...[
                  const SizedBox(height: AbmTokens.s16),
                  // Payment input
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AbmType.body,
                    decoration: InputDecoration(
                      labelText: _selectedMonths.length > 1
                          ? 'Payment Amount for ${_selectedMonths.length} Months (SAR)'
                          : 'Payment Amount (SAR)',
                      labelStyle: AbmType.secondary,
                      prefixIcon: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                        child: Text('SAR', style: TextStyle(fontWeight: FontWeight.w700, color: AbmTokens.brand)),
                      ),
                      prefixIconConstraints: const BoxConstraints(),
                      suffixIcon: TextButton(
                        onPressed: () {
                          amountController.text = totalDue.toStringAsFixed(0);
                        },
                        child: Text('Full', style: AbmType.name.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                      ),
                      filled: true,
                      fillColor: AbmTokens.fill,
                      border: const OutlineInputBorder(
                        borderRadius: AbmTokens.br8,
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s12),
                  // Pay button
                  AbmButton(
                    label: processingPayment
                        ? 'Processing Payment...'
                        : (_selectedMonths.length > 1
                            ? 'Process ${_selectedMonths.length} Months Payment & Generate Invoice'
                            : 'Process Payment & Generate Invoice'),
                    icon: processingPayment ? null : LucideIcons.creditCard,
                    expand: true,
                    onPressed: processingPayment
                        ? null
                        : () async {
                            final amount = double.tryParse(amountController.text.trim());
                            if (amount == null || amount <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Enter a valid amount')),
                              );
                              return;
                            }
                            if (_selected.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Select at least one fee item to collect')),
                              );
                              return;
                            }
                            await onProcessPayment(
                              details.summary.studentId,
                              amount,
                              _selected.toList(),
                              monthLabels: _selectedMonths.length > 1 ? _selectedMonths : null,
                              monthLabel: _selectedMonths.length == 1 ? _selectedMonths.first : null,
                            );
                          },
                  ),
                ] else ...[
                  const SizedBox(height: AbmTokens.s16),
                  // Already paid state
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s16),
                    decoration: BoxDecoration(
                      color: AbmTokens.successSoft,
                      borderRadius: AbmTokens.br12,
                      border: Border.all(color: AbmTokens.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.checkCircle2, color: AbmTokens.success, size: 20),
                        const SizedBox(width: AbmTokens.s8),
                        Expanded(
                          child: Text(
                            _selectedMonths.length > 1
                                ? 'Fees fully paid for all ${_selectedMonths.length} selected months'
                                : 'Fee fully paid for ${_selectedMonths.first}',
                            style: AbmType.body.copyWith(color: AbmTokens.success),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s8),
                  // Even after a month is fully paid, allow adding a late Books /
                  // other charge — it reopens that month owing just the new amount,
                  // collected separately (mirrors the unpaid-state button above).
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AbmButton(
                      label: 'Add Books / Other Charge',
                      kind: AbmButtonKind.text,
                      icon: LucideIcons.plus,
                      onPressed: processingPayment ? null : _openAddCharge,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScrollArrowButton extends StatelessWidget {
  const _ScrollArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: AbmPressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            shape: BoxShape.circle,
            border: AbmTokens.hairAll,
          ),
          child: Icon(icon, size: 16, color: AbmTokens.brand),
        ),
      ),
    );
  }
}

// ─── Payment History Card ──────────────────────────────────────────────────────

class _PaymentHistoryCard extends StatelessWidget {
  const _PaymentHistoryCard({required this.details});
  final StudentAccountDetails details;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s16),
            decoration: const BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r12)),
              border: AbmTokens.hairBottom,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s8),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: const Icon(LucideIcons.history, color: AbmTokens.brand, size: 20),
                ),
                const SizedBox(width: AbmTokens.s12),
                Text('Payment History', style: AbmType.section),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AbmTokens.s16),
            child: details.history.isEmpty
                ? const AbmEmpty(icon: LucideIcons.folderOpen, title: 'No payment history yet')
                : Column(
                    children: details.history.map((item) {
                      return _HistoryRow(item: item, details: details);
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow({required this.item, required this.details});
  final ReceiptHistoryItem item;
  final StudentAccountDetails details;

  Future<void> _openEditPaymentDialog(
    BuildContext context,
    WidgetRef ref,
    PaymentEntry payment,
  ) async {
    final amtCtrl = TextEditingController(
      text: payment.amount % 1 == 0 ? payment.amount.toInt().toString() : payment.amount.toString(),
    );
    final reasonCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Edit Payment #${payment.receiptNumber.isNotEmpty ? payment.receiptNumber : item.monthLabel}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Month: ${item.monthLabel}', style: AbmType.secondary),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Corrected Amount (SAR)'),
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Audit reason (required)',
                hintText: 'e.g. Accidental double-entry / cash correction',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save Edit')),
        ],
      ),
    );
    final newAmt = double.tryParse(amtCtrl.text.trim().replaceAll(',', '.'));
    final reason = reasonCtrl.text.trim();
    amtCtrl.dispose();
    reasonCtrl.dispose();
    if (ok != true) return;
    if (newAmt == null || newAmt <= 0 || reason.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter a valid amount (> 0) and audit reason.')),
      );
      return;
    }
    try {
      await ref.read(accountRepositoryProvider).editPayment(
            details.summary.studentId,
            paymentId: payment.id,
            amount: newAmt,
            reason: reason,
            recordId: item.id,
            monthLabel: item.monthLabel,
          );
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(details.summary.studentId));
      ref.invalidate(feeLedgerProvider(details.summary.studentId));
      messenger.showSnackBar(const SnackBar(content: Text('Payment corrected and audit logged.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _openVoidPaymentDialog(
    BuildContext context,
    WidgetRef ref,
    PaymentEntry payment,
  ) async {
    final reasonCtrl = TextEditingController();
    bool moveToAdvance = false;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => AlertDialog(
          title: Text('Void Payment #${payment.receiptNumber.isNotEmpty ? payment.receiptNumber : item.monthLabel}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Voiding ${_sar(payment.amount)} from ${item.monthLabel} restores the unpaid balance and creates an audit log entry.',
                style: AbmType.secondary,
              ),
              const SizedBox(height: AbmTokens.s12),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Void reason (required)',
                  hintText: 'e.g. Paid wrong month / accidental click',
                ),
              ),
              const SizedBox(height: AbmTokens.s8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: moveToAdvance,
                onChanged: (v) => setSt(() => moveToAdvance = v == true),
                title: const Text('Keep amount as student advance credit'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AbmTokens.danger, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Void Payment'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true) return;
    if (reason.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Void reason is required.')));
      return;
    }
    try {
      await ref.read(accountRepositoryProvider).voidPayment(
            details.summary.studentId,
            paymentId: payment.id,
            reason: reason,
            moveToAdvance: moveToAdvance,
            recordId: item.id,
            monthLabel: item.monthLabel,
          );
      ref.invalidate(accountsDirectoryProvider);
      ref.invalidate(studentAccountDetailsProvider(details.summary.studentId));
      ref.invalidate(feeLedgerProvider(details.summary.studentId));
      messenger.showSnackBar(const SnackBar(content: Text('Payment voided and audit logged.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPaid = item.status == 'Paid';
    final user = ref.watch(authControllerProvider).value;
    final allowedModules = user != null
        ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role)
        : <String>{};
    final canAudit = user != null && user.role.canAuditAccounts(allowedModules);

    final paymentRows = item.payments.isNotEmpty
        ? item.payments
        : (item.totalPaid > 0
            ? [
                PaymentEntry(
                  id: 'legacy',
                  amount: item.totalPaid,
                  items: item.lineItems.map((e) => e.title).toList(),
                  receiptNumber: item.receiptNumber ?? '',
                  paidOn: item.paidOn,
                ),
              ]
            : const <PaymentEntry>[]);

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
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
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: isPaid ? AbmTokens.successSoft : AbmTokens.warningSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(
                  isPaid ? LucideIcons.checkCircle : LucideIcons.clock,
                  color: isPaid ? AbmTokens.success : AbmTokens.warning,
                  size: 16,
                ),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.monthsCount != null && item.monthsCount! > 1
                          ? '${item.monthsCount} Months: ${item.monthLabel}'
                          : item.monthLabel,
                      style: AbmType.name,
                    ),
                    if (item.paidOn != null)
                      Text(
                        DateFormat('dd MMM yyyy').format(item.paidOn!),
                        style: AbmType.secondary,
                      ),
                    if (item.receiptNumber != null && item.receiptNumber!.isNotEmpty)
                      Text(
                        '#${item.receiptNumber}',
                        style: AbmType.secondary.copyWith(
                          color: AbmTokens.brand,
                          fontFamily: 'monospace',
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_sar(item.totalPaid), style: AbmType.name),
                  const SizedBox(height: AbmTokens.s4),
                  _StatusBadge(status: item.status),
                ],
              ),
              if (item.totalPaid > 0) ...[
                const SizedBox(width: AbmTokens.s8),
                AbmIconButton(
                  icon: LucideIcons.receipt,
                  tooltip: 'View Invoice',
                  color: AbmTokens.brand,
                  onTap: () => _showReceiptDialog(context, details, item),
                ),
              ],
            ],
          ),
          if (paymentRows.isNotEmpty) ...[
            const SizedBox(height: AbmTokens.s8),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s8),
            ...paymentRows.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        p.voided ? LucideIcons.xCircle : LucideIcons.receipt,
                        size: 14,
                        color: p.voided ? AbmTokens.danger : AbmTokens.muted,
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  p.receiptNumber.isNotEmpty ? '#${p.receiptNumber}' : 'Recorded payment',
                                  style: AbmType.tiny.copyWith(
                                    fontFamily: 'monospace',
                                    color: p.voided ? AbmTokens.danger : AbmTokens.ink,
                                    decoration: p.voided ? TextDecoration.lineThrough : null,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _sar(p.amount),
                                  style: AbmType.tiny.copyWith(
                                    color: p.voided ? AbmTokens.danger : AbmTokens.success,
                                    decoration: p.voided ? TextDecoration.lineThrough : null,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (p.isEdited && !p.voided)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: AbmTokens.warningSoft, borderRadius: AbmTokens.br8),
                                    child: Text('Edited', style: AbmType.tiny.copyWith(color: AbmTokens.warning)),
                                  ),
                                if (p.voided)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: AbmTokens.dangerSoft, borderRadius: AbmTokens.br8),
                                    child: Text('Voided', style: AbmType.tiny.copyWith(color: AbmTokens.danger)),
                                  ),
                              ],
                            ),
                            if (p.items.isNotEmpty)
                              Text(p.items.join(', '), style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
                            if (p.voided && p.voidReason.isNotEmpty)
                              Text('Reason: ${p.voidReason}', style: AbmType.tiny.copyWith(color: AbmTokens.danger)),
                            if (!p.voided && p.editReason.isNotEmpty)
                              Text('Edited: ${p.editReason}', style: AbmType.tiny.copyWith(color: AbmTokens.warning)),
                          ],
                        ),
                      ),
                      if (canAudit && !p.voided) ...[
                        IconButton(
                          icon: const Icon(LucideIcons.pencil, size: 14, color: AbmTokens.muted),
                          tooltip: 'Edit payment entry',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _openEditPaymentDialog(context, ref, p),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.rotateCcw, size: 14, color: AbmTokens.danger),
                          tooltip: 'Void / reconcile payment',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _openVoidPaymentDialog(context, ref, p),
                        ),
                      ],
                    ],
                  ),
                )),
          ],
          if (item.feeHistory.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(LucideIcons.shieldCheck, size: 14, color: AbmTokens.muted),
                title: Text('Audit log (${item.feeHistory.length})',
                    style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, color: AbmTokens.ink)),
                children: [
                  for (final h in item.feeHistory.reversed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${h.action.toUpperCase()} · ${h.title}${h.reason.isNotEmpty ? ' — ${h.reason}' : ''}'
                              '${h.by.isNotEmpty ? ' (${h.by})' : ''}',
                              style: AbmType.tiny,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showReceiptDialog(BuildContext context, StudentAccountDetails details, ReceiptHistoryItem item) {
    showDialog(
      context: context,
      builder: (ctx) => _InvoiceDialog(details: details, receipt: item),
    );
  }
}

class _FeeItemBadges extends StatelessWidget {
  const _FeeItemBadges({required this.item, required this.isPaid});
  final AccountLineItem item;
  final bool isPaid;

  @override
  Widget build(BuildContext context) {
    final lower = item.title.toLowerCase();
    final badges = <Widget>[];

    Widget pill(String label, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: AbmTokens.br8,
          ),
          child: Text(label, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w700)),
        );

    if (lower.contains('exam') || lower.contains('test')) {
      badges.add(pill('Exam Fee', const Color(0xFF7C3AED)));
    } else if (lower.contains('admission')) {
      badges.add(pill('Admission Fee', const Color(0xFFD97706)));
    } else if (lower.contains('sport')) {
      badges.add(pill('Sports Fee', const Color(0xFF0284C7)));
    } else if (lower.contains('art')) {
      badges.add(pill('Arts Fee', const Color(0xFF0D9488)));
    }

    if (item.carriedFrom != null && item.carriedFrom!.isNotEmpty) {
      badges.add(pill('Carried from ${item.carriedFrom}', AbmTokens.warning));
    }
    if (isPaid) {
      badges.add(pill('Cleared', AbmTokens.success));
    }

    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 4, children: badges);
  }
}

class _SiblingsContextCard extends StatelessWidget {
  const _SiblingsContextCard({
    required this.siblings,
    required this.familyKey,
    this.onSelectStudent,
  });

  final List<SiblingFeeContext> siblings;
  final String familyKey;
  final void Function(String id)? onSelectStudent;

  @override
  Widget build(BuildContext context) {
    return Container(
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
                  'Siblings / Family (${siblings.length})',
                  style: AbmType.name.copyWith(color: AbmTokens.brand),
                ),
              ),
              AbmButton(
                label: 'Open Family Fees',
                kind: AbmButtonKind.text,
                icon: LucideIcons.arrowUpRight,
                onPressed: () {
                  if (familyKey.isNotEmpty) {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => FamilyDetailScreen(familyKey: familyKey)),
                    );
                  } else {
                    context.push(RouteNames.familyFees);
                  }
                },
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
                onTap: onSelectStudent != null ? () => onSelectStudent!(sib.id) : null,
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
                      AbmAvatar(name: sib.fullName, photoUrl: sib.photoUrl, radius: 14),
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
                          cleared ? 'Paid' : 'Due ${_sar(sib.balance)}',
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
    );
  }
}

// ─── Invoice / Receipt Dialog ──────────────────────────────────────────────────

class _InvoiceDialog extends StatelessWidget {
  const _InvoiceDialog({required this.details, required this.receipt});
  final StudentAccountDetails details;
  final ReceiptHistoryItem receipt;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return SelectionArea(
      child: Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: screenHeight * 0.88),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: BorderRadius.circular(AbmTokens.r20),
          border: AbmTokens.hairAll,
          boxShadow: AbmTokens.sheetShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Invoice content — scrollable
            Flexible(
              child: SingleChildScrollView(
                child: _InvoiceContent(details: details, receipt: receipt),
              ),
            ),
            // Actions — always pinned at the bottom
            Container(
              decoration: const BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(AbmTokens.r20)),
                border: AbmTokens.hairTop,
              ),
              padding: const EdgeInsets.fromLTRB(AbmTokens.s24, AbmTokens.s12, AbmTokens.s24, AbmTokens.s24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 380) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AbmButton(
                          label: 'WhatsApp',
                          icon: LucideIcons.messageCircle,
                          expand: true,
                          onPressed: () => _sendWhatsApp(context, details, receipt),
                          fill: const Color(0xFF25D366),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Row(
                          children: [
                            Expanded(
                              child: AbmButton(
                                label: 'Close',
                                kind: AbmButtonKind.secondary,
                                icon: LucideIcons.x,
                                expand: true,
                                onPressed: () => Navigator.pop(context),
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s8),
                            Expanded(
                              child: AbmButton(
                                label: 'Print',
                                kind: AbmButtonKind.secondary,
                                icon: LucideIcons.printer,
                                expand: true,
                                onPressed: () => _printInvoice(details, receipt),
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
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.x,
                          expand: true,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        child: AbmButton(
                          label: 'Print',
                          kind: AbmButtonKind.secondary,
                          icon: LucideIcons.printer,
                          expand: true,
                          onPressed: () => _printInvoice(details, receipt),
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Expanded(
                        flex: 2,
                        child: AbmButton(
                          label: 'WhatsApp',
                          icon: LucideIcons.messageCircle,
                          expand: true,
                          onPressed: () => _sendWhatsApp(context, details, receipt),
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

  Future<void> _printInvoice(StudentAccountDetails details, ReceiptHistoryItem item) async {
    await Printing.layoutPdf(onLayout: (_) => _buildPdf(details, item).save());
  }

  String _whatsAppMessage(StudentAccountDetails details, ReceiptHistoryItem item) {
    final s = details.summary;
    final remaining = (item.totalDue - item.totalPaid);
    final b = StringBuffer()
      ..writeln('*Fee Receipt — Anas Bin Malik Madrasa*')
      ..writeln('Receipt: #${item.receiptNumber ?? '-'}')
      ..writeln('Student: ${s.fullName}${s.classroom.isNotEmpty ? ' (${s.classroom})' : ''}')
      ..writeln('Guardian: ${s.guardianName}')
      ..writeln('Month: ${item.monthLabel}')
      ..writeln('Paid: ${_sar(item.totalPaid)}');
    if (remaining > 0) b.writeln('Balance: ${_sar(remaining)}');
    b
      ..writeln('Date: ${DateFormat('dd MMM yyyy').format(item.paidOn ?? DateTime.now())}')
      ..writeln('')
      ..writeln('Thank you! May Allah bless you.');
    return b.toString();
  }

  Future<void> _sendWhatsApp(BuildContext context, StudentAccountDetails details, ReceiptHistoryItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final phone = details.summary.parentContact;
    // Capture the share-sheet anchor (iPad) synchronously, before any await.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : const Rect.fromLTWH(0, 0, 100, 100);
    final message = _whatsAppMessage(details, item);
    final bytes = await _buildPdf(details, item).save();
    final fname = 'receipt-${item.receiptNumber ?? details.summary.admissionNumber}.pdf';

    if (!kIsWeb) {
      // Mobile: one share-sheet action carrying BOTH the PDF (attached) and the
      // receipt text (as caption). Staff pick the guardian's WhatsApp chat →
      // the PDF and message go together. wa.me links can't attach files, so the
      // share sheet is the only way to send a real attachment without a paid API.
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

    // Web: WhatsApp Web can't be handed a file, so download the PDF (staff
    // attach it) and open the guardian's chat prefilled with the receipt text.
    try {
      await Printing.sharePdf(bytes: bytes, filename: fname);
    } catch (_) {}
    final ok = await WhatsAppService.send(phone, message);
    if (!ok) {
      messenger.showSnackBar(SnackBar(
        content: Text(phone.trim().isEmpty
            ? 'No guardian number on file for this student.'
            : 'Could not open WhatsApp for $phone.'),
      ));
    }
  }

  pw.Document _buildPdf(StudentAccountDetails details, ReceiptHistoryItem item) {
    final pdf = pw.Document();
    final s = details.summary;
    final lineItems = item.lineItems.isNotEmpty ? item.lineItems : details.lineItems;

    final green = PdfColor.fromInt(0xFF1B3D2F);
    final gold = PdfColor.fromInt(0xFFB8860B);
    final softBg = PdfColor.fromInt(0xFFF4F6F3);
    final remaining = item.totalDue - item.totalPaid;
    final monthStr =
        '${item.monthsCount != null && item.monthsCount! > 1 ? "(${item.monthsCount} months) " : ""}${item.monthLabel}';
    final dateStr = DateFormat('dd MMM yyyy').format(item.paidOn ?? DateTime.now());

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
        build: (ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Letterhead band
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
                        pw.Text('FEE PAYMENT RECEIPT',
                            style: pw.TextStyle(color: gold, fontSize: 9, letterSpacing: 1.5)),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromInt(0xFF2E7D32),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Text('PAID',
                          style: pw.TextStyle(
                              color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 1.5)),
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
                    // Receipt meta
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        cell('Receipt No.', item.receiptNumber ?? '-'),
                        cell('Date', dateStr, right: true),
                      ],
                    ),
                    pw.SizedBox(height: 18),

                    // Billed-to card
                    pw.Container(
                      padding: const pw.EdgeInsets.all(14),
                      decoration: pw.BoxDecoration(color: softBg, borderRadius: pw.BorderRadius.circular(8)),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('BILLED TO',
                              style: pw.TextStyle(fontSize: 7, color: green, letterSpacing: 0.8, fontWeight: pw.FontWeight.bold)),
                          pw.SizedBox(height: 4),
                          pw.Text(s.fullName,
                              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: green)),
                          pw.SizedBox(height: 12),
                          pw.Row(children: [
                            pw.Expanded(child: cell('Admission No.', s.admissionNumber)),
                            pw.Expanded(child: cell('Class', s.classroom)),
                          ]),
                          pw.SizedBox(height: 10),
                          pw.Row(children: [
                            pw.Expanded(child: cell('Guardian', s.guardianName)),
                            pw.Expanded(child: cell('Fee Month', monthStr)),
                          ]),
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 18),

                    // Fee table
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(4)),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('DESCRIPTION',
                              style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                          pw.Text('AMOUNT',
                              style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                        ],
                      ),
                    ),
                    ...lineItems.asMap().entries.map((e) => pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          color: e.key.isEven ? PdfColors.white : softBg,
                          child: pw.Row(
                            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Expanded(child: pw.Text(e.value.title, style: const pw.TextStyle(fontSize: 10))),
                              pw.Text('SAR ${e.value.amount.toStringAsFixed(0)}', style: const pw.TextStyle(fontSize: 10)),
                            ],
                          ),
                        )),
                    pw.SizedBox(height: 14),

                    // Total
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: pw.BoxDecoration(color: green, borderRadius: pw.BorderRadius.circular(8)),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Text('TOTAL PAID',
                              style: pw.TextStyle(color: PdfColors.white, fontSize: 11, fontWeight: pw.FontWeight.bold, letterSpacing: 0.5)),
                          pw.Text('SAR ${item.totalPaid.toStringAsFixed(0)}',
                              style: pw.TextStyle(color: PdfColors.white, fontSize: 17, fontWeight: pw.FontWeight.bold)),
                        ],
                      ),
                    ),
                    if (remaining > 0) ...[
                      pw.SizedBox(height: 8),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Balance remaining', style: pw.TextStyle(fontSize: 10, color: PdfColors.red700)),
                          pw.Text('SAR ${remaining.toStringAsFixed(0)}',
                              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.red700)),
                        ],
                      ),
                    ],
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
          );
        },
      ),
    );

    return pdf;
  }

}

// ─── Invoice Content (Flutter UI) ─────────────────────────────────────────────

class _InvoiceContent extends StatelessWidget {
  const _InvoiceContent({required this.details, required this.receipt});
  final StudentAccountDetails details;
  final ReceiptHistoryItem receipt;

  @override
  Widget build(BuildContext context) {
    final s = details.summary;
    final lineItems = receipt.lineItems.isNotEmpty ? receipt.lineItems : details.lineItems;

    return Padding(
      padding: const EdgeInsets.all(AbmTokens.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Success header
          Center(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(LucideIcons.checkCircle2, color: AbmTokens.brand, size: 32),
                ),
                const SizedBox(height: AbmTokens.s12),
                Text(
                  'Invoice Generated',
                  style: AbmType.title.copyWith(color: AbmTokens.brand),
                ),
                const SizedBox(height: AbmTokens.s4),
                Text(
                  'Receipt: #${receipt.receiptNumber ?? "N/A"}',
                  style: AbmType.secondary,
                ),
                if (receipt.paidOn != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    DateFormat('dd MMM yyyy, HH:mm').format(receipt.paidOn!),
                    style: AbmType.secondary,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s24),

          // Madrasa header divider
          Row(
            children: [
              const Expanded(child: AbmHairline()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
                child: Text(
                  'ANAS BIN MALIK MADRASA',
                  style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.5),
                ),
              ),
              const Expanded(child: AbmHairline()),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),

          // Student info
          _InvoiceSection(
            title: 'Student Details',
            icon: LucideIcons.user,
            child: Column(
              children: [
                _InvoiceRow(label: 'Name', value: s.fullName, isBold: true),
                _InvoiceRow(label: 'Admission No.', value: s.admissionNumber),
                _InvoiceRow(label: 'Classroom', value: s.classroom),
                _InvoiceRow(label: 'Guardian', value: s.guardianName),
                _InvoiceRow(label: 'Fee Month(s)', value: receipt.monthLabel),
                if (receipt.monthsCount != null && receipt.monthsCount! > 1)
                  _InvoiceRow(
                    label: 'Payment Duration',
                    value: '${receipt.monthsCount} Months Paid Together',
                    isBold: true,
                    valueColor: AbmTokens.brand,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),

          // Fee breakdown
          _InvoiceSection(
            title: 'Fee Breakdown',
            icon: LucideIcons.listChecks,
            child: Column(
              children: [
                ...lineItems.map((item) => _InvoiceRow(label: item.title, value: _sar(item.amount))),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AbmTokens.s8),
                  child: AbmHairline(),
                ),
                _InvoiceRow(
                  label: 'Amount Paid',
                  value: _sar(receipt.totalPaid),
                  isBold: true,
                  valueColor: AbmTokens.brand,
                ),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),

          // Paid badge
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: AbmTokens.s12),
            decoration: BoxDecoration(
              color: AbmTokens.successSoft,
              borderRadius: AbmTokens.br12,
              border: Border.all(color: AbmTokens.success.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.checkCircle2, color: AbmTokens.success, size: 18),
                const SizedBox(width: AbmTokens.s8),
                Text(
                  'Payment Confirmed',
                  style: AbmType.name.copyWith(color: AbmTokens.success),
                ),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
        ],
      ),
    );
  }
}

class _InvoiceSection extends StatelessWidget {
  const _InvoiceSection({required this.title, required this.icon, required this.child});
  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, AbmTokens.s8),
            child: Row(
              children: [
                Icon(icon, size: 14, color: AbmTokens.muted),
                const SizedBox(width: AbmTokens.s4),
                Text(title,
                    style: AbmType.tiny.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.5)),
              ],
            ),
          ),
          const AbmHairline(),
          Padding(
            padding: const EdgeInsets.all(AbmTokens.s16),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  const _InvoiceRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AbmTokens.s8),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AbmType.secondary),
          ),
          Text(
            value,
            style: isBold
                ? AbmType.name.copyWith(color: valueColor ?? AbmTokens.ink)
                : AbmType.secondary.copyWith(color: valueColor ?? AbmTokens.ink),
          ),
        ],
      ),
    );
  }
}

// ─── Status Badge ──────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final isPaid = status.toLowerCase() == 'paid';
    final isPartial = status.toLowerCase() == 'partially paid';
    final color = isPaid
        ? AbmTokens.success
        : isPartial
            ? AbmTokens.warning
            : AbmTokens.danger;

    return AbmStatusPill(label: status, color: color);
  }
}

// ─── Fee Ledger Card (arrears + month-by-month + waive) ──────────────────────

class _LedgerCard extends ConsumerWidget {
  const _LedgerCard({required this.studentId});
  final String studentId;

  void _refresh(WidgetRef ref) {
    ref.invalidate(feeLedgerProvider(studentId));
    ref.invalidate(accountsDirectoryProvider);
    ref.invalidate(studentAccountDetailsProvider(studentId));
  }

  Future<void> _snack(BuildContext context, String msg, {bool ok = true}) async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: ok ? AbmTokens.success : null),
    );
  }

  Future<void> _payMonth(BuildContext context, WidgetRef ref, LedgerMonth m) async {
    final ctrl = TextEditingController(text: m.balance.toStringAsFixed(0));
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Collect — ${m.monthLabel}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Amount (SAR)', prefixText: 'SAR '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.trim())),
            child: const Text('Collect'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null || amount <= 0) return;
    try {
      await ref.read(accountRepositoryProvider).processPayment(
          studentId: studentId, amount: amount, monthLabel: m.monthLabel);
      _refresh(ref);
      if (context.mounted) _snack(context, 'Collected ${_sar(amount)} for ${m.monthLabel}');
    } catch (e) {
      if (context.mounted) _snack(context, friendlyErrorMessage(e), ok: false);
    }
  }

  Future<void> _settleArrears(BuildContext context, WidgetRef ref, num arrears) async {
    final ctrl = TextEditingController(text: arrears.toStringAsFixed(0));
    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Settle Arrears (oldest first)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Total arrears: ${_sar(arrears.toDouble())}'),
          const SizedBox(height: AbmTokens.s8),
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount to collect (SAR)', prefixText: 'SAR '),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.trim())),
            child: const Text('Collect'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (amount == null || amount <= 0) return;
    try {
      await ref.read(accountRepositoryProvider)
          .processPayment(studentId: studentId, amount: amount, allocate: 'oldest');
      _refresh(ref);
      if (context.mounted) _snack(context, 'Applied ${_sar(amount)} oldest-first');
    } catch (e) {
      if (context.mounted) _snack(context, friendlyErrorMessage(e), ok: false);
    }
  }

  Future<void> _payMultipleMonthsDialog(BuildContext context, WidgetRef ref, FeeLedger ledger) async {
    final unpaidMonths = ledger.months.where((m) => !m.waived && m.balance > 0).toList();
    if (unpaidMonths.isEmpty) {
      _snack(context, 'No unpaid months in ledger', ok: false);
      return;
    }

    final selected = Set<String>.from(unpaidMonths.map((m) => m.monthLabel));
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            final selList = unpaidMonths.where((m) => selected.contains(m.monthLabel)).toList();
            final totalBal = selList.fold(0.0, (s, m) => s + m.balance);
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
              title: const Row(
                children: [
                  Icon(LucideIcons.calendarRange, size: 20),
                  SizedBox(width: AbmTokens.s8),
                  Expanded(child: Text('Collect Multiple Months')),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select which unpaid months to collect:'),
                    const SizedBox(height: AbmTokens.s12),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.4),
                      child: SingleChildScrollView(
                        child: Column(
                          children: unpaidMonths.map((m) {
                            final isChecked = selected.contains(m.monthLabel);
                            return CheckboxListTile(
                              dense: true,
                              value: isChecked,
                              title: Text(m.monthLabel, style: AbmType.name),
                              subtitle: Text('Due: ${_sar(m.balance.toDouble())}', style: AbmType.secondary),
                              onChanged: (val) {
                                setDlgState(() {
                                  if (val == true) {
                                    selected.add(m.monthLabel);
                                  } else {
                                    selected.remove(m.monthLabel);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${selected.length} Months Selected',
                            style: AbmType.name.copyWith(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s8),
                        Text(_sar(totalBal), style: AbmType.section),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                ElevatedButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, {'months': selected.toList(), 'amount': totalBal}),
                  child: Text('Collect ${_sar(totalBal)}'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    final months = (result['months'] as List).cast<String>();
    final amount = (result['amount'] as num).toDouble();
    if (months.isEmpty || amount <= 0) return;

    try {
      await ref.read(accountRepositoryProvider).processPayment(
            studentId: studentId,
            amount: amount,
            monthLabels: months,
          );
      _refresh(ref);
      if (context.mounted) {
        _snack(context, 'Successfully collected ${_sar(amount)} for ${months.length} months');
      }
    } catch (e) {
      if (context.mounted) _snack(context, friendlyErrorMessage(e), ok: false);
    }
  }

  Future<void> _toggleWaive(BuildContext context, WidgetRef ref, LedgerMonth m) async {
    try {
      await ref.read(accountRepositoryProvider).waiveMonth(studentId, m.monthLabel, !m.waived);
      _refresh(ref);
      if (context.mounted) _snack(context, m.waived ? '${m.monthLabel} restored' : '${m.monthLabel} waived');
    } catch (e) {
      if (context.mounted) _snack(context, friendlyErrorMessage(e), ok: false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(feeLedgerProvider(studentId));

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      padding: const EdgeInsets.all(AbmTokens.s16),
      child: async.when(
        loading: () => const Padding(padding: EdgeInsets.all(AbmTokens.s16), child: AbmListSkeleton(rows: 3)),
        error: (e, _) => AbmError(message: friendlyErrorMessage(e)),
        data: (ledger) {
          final unpaidMonthsCount = ledger.months.where((m) => !m.waived && m.balance > 0).length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AbmTokens.s8,
                runSpacing: AbmTokens.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.history, color: AbmTokens.brand, size: 20),
                      const SizedBox(width: AbmTokens.s8),
                      Text('Fee Ledger', style: AbmType.section),
                    ],
                  ),
                  Wrap(
                    spacing: AbmTokens.s8,
                    runSpacing: AbmTokens.s8,
                    children: [
                      if (ledger.arrears > 0)
                        AbmButton(
                          label: 'Settle Arrears',
                          icon: LucideIcons.wallet,
                          danger: true,
                          onPressed: () => _settleArrears(context, ref, ledger.arrears),
                        ),
                      if (unpaidMonthsCount > 1)
                        AbmButton(
                          label: 'Multi-Month',
                          icon: LucideIcons.calendarRange,
                          onPressed: () => _payMultipleMonthsDialog(context, ref, ledger),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              // Arrears vs current summary
              Row(children: [
                _sumTile(context, 'Arrears', ledger.arrears.toDouble(),
                    ledger.arrears > 0 ? AbmTokens.danger : AbmTokens.success),
                const SizedBox(width: AbmTokens.s8),
                _sumTile(context, 'This Month', ledger.currentDue.toDouble(), AbmTokens.brand),
                const SizedBox(width: AbmTokens.s8),
                _sumTile(context, 'Advance', ledger.advanceBalance.toDouble(), AbmTokens.gold),
              ]),
              const SizedBox(height: AbmTokens.s16),
              ...ledger.months.reversed.map((m) => _monthRow(context, ref, m)),
            ],
          );
        },
      ),
    );
  }

  Widget _sumTile(BuildContext context, String label, double value, Color tint) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AbmTokens.s12),
        decoration: BoxDecoration(color: tint.withValues(alpha: 0.08), borderRadius: AbmTokens.br12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_sar(value), style: AbmType.name.copyWith(color: tint)),
          ),
        ]),
      ),
    );
  }

  Widget _monthRow(BuildContext context, WidgetRef ref, LedgerMonth m) {
    final color = m.waived
        ? AbmTokens.muted
        : (m.status == 'Paid'
            ? AbmTokens.success
            : (m.balance > 0 ? AbmTokens.warning : AbmTokens.muted));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
      child: Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(m.monthLabel, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (m.isCurrent) ...[
                  const SizedBox(width: AbmTokens.s4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.brFull),
                    child: Text('Current', style: AbmType.tiny.copyWith(color: AbmTokens.brand)),
                  ),
                ],
              ]),
              Text(m.waived ? 'Waived — no fee due' : 'SAR ${m.totalPaid.toStringAsFixed(0)} / ${m.totalDue.toStringAsFixed(0)}',
                  style: AbmType.secondary),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.brFull),
            child: Text(m.waived ? 'Waived' : m.status,
                style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600)),
          ),
          if (!m.waived && m.balance > 0) ...[
            const SizedBox(width: AbmTokens.s4),
            AbmIconButton(
              tooltip: 'Collect this month',
              color: AbmTokens.brand,
              icon: LucideIcons.creditCard,
              onTap: () => _payMonth(context, ref, m),
            ),
          ],
          if (m.totalPaid == 0)
            AbmIconButton(
              tooltip: m.waived ? 'Restore fee' : 'Waive this month',
              color: AbmTokens.muted,
              icon: m.waived ? LucideIcons.rotateCcw : LucideIcons.ban,
              onTap: () => _toggleWaive(context, ref, m),
            ),
        ],
      ),
    );
  }
}
