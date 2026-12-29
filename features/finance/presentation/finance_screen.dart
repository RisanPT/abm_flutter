import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/network/paged_result.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/features/finance/data/finance_repository.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:go_router/go_router.dart';
import 'package:abm_madrasa/shared/widgets/abm_ui.dart' show AbmPaginationBar;
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// ─── Helpers ──────────────────────────────────────────────────────────────────

IconData _getCategoryIcon(String category) {
  final lower = category.toLowerCase();
  if (lower.contains('salary') || lower.contains('payroll')) {
    return LucideIcons.userCheck;
  }
  if (lower.contains('utilit') || lower.contains('electric') || lower.contains('water') || lower.contains('power')) {
    return LucideIcons.zap;
  }
  if (lower.contains('rent') || lower.contains('building') || lower.contains('property')) {
    return LucideIcons.home;
  }
  if (lower.contains('office') || lower.contains('paper') || lower.contains('suppl') || lower.contains('stationery')) {
    return LucideIcons.fileText;
  }
  if (lower.contains('maint') || lower.contains('repair')) {
    return LucideIcons.wrench;
  }
  if (lower.contains('book') || lower.contains('material')) {
    return LucideIcons.bookOpen;
  }
  if (lower.contains('transport') || lower.contains('bus') || lower.contains('fuel')) {
    return LucideIcons.bus;
  }
  return LucideIcons.receipt;
}

Color _getCategoryColor(String category) {
  final lower = category.toLowerCase();
  if (lower.contains('salary') || lower.contains('payroll')) {
    return AbmTokens.brand;
  }
  if (lower.contains('utilit') || lower.contains('electric') || lower.contains('power')) {
    return AbmTokens.warning;
  }
  if (lower.contains('rent')) {
    return AbmTokens.brand;
  }
  if (lower.contains('office') || lower.contains('paper')) {
    return AbmTokens.muted;
  }
  if (lower.contains('maint')) {
    return AbmTokens.success;
  }
  return AbmTokens.muted;
}

// Token-styled InputDecoration for the dialog's non-ABMTextField inputs
// (dropdowns, date picker) — flat fill, hairline-free, br8.
InputDecoration _formFieldDecoration(String label, {IconData? icon}) {
  return InputDecoration(
    labelText: label,
    labelStyle: AbmType.secondary,
    filled: true,
    fillColor: AbmTokens.fill,
    isDense: true,
    prefixIcon: icon != null ? Icon(icon, size: 18, color: AbmTokens.muted) : null,
    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    focusedBorder: const OutlineInputBorder(
      borderRadius: AbmTokens.br8,
      borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
    ),
  );
}

// ─── Providers ────────────────────────────────────────────────────────────────

final _categoriesProvider = FutureProvider<List<FinanceCategory>>((ref) async {
  return ref.watch(madrassaFinanceRepositoryProvider).getCategories();
});

// P&L report keyed by month ('yyyy-MM'), scoped to the selected institute.
final _pnlProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, month) {
  final instituteId = ref.watch(selectedInstituteProvider).id;
  return ref.watch(madrassaFinanceRepositoryProvider).getPnlReport(month: month, instituteId: instituteId);
});

class _ExpensesQuery {
  const _ExpensesQuery(this.month, this.category, this.page);
  final String month;
  final String? category;
  final int page;
  @override
  bool operator ==(Object other) =>
      other is _ExpensesQuery &&
      month == other.month &&
      category == other.category &&
      page == other.page;
  @override
  int get hashCode => Object.hash(month, category, page);
}

final _expensesProvider =
    FutureProvider.autoDispose.family<PagedResult<MadrassaExpense>, _ExpensesQuery>((ref, q) {
  final instituteId = ref.watch(selectedInstituteProvider).id;
  return ref.watch(madrassaFinanceRepositoryProvider).getExpensesPage(
        category: q.category,
        month: q.month,
        instituteId: instituteId,
        page: q.page,
        limit: 25,
      );
});

// ─── Finance Screen ────────────────────────────────────────────────────────────

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  DateTime _selectedMonth = DateTime.now();
  String? _selectedCategory;
  int _tab = 0; // 0 = Expenditure, 1 = Income
  int _page = 1;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      final text = _searchCtrl.text.trim();
      if (text != _searchQuery) {
        setState(() => _searchQuery = text);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return _selectedMonth.year == now.year && _selectedMonth.month == now.month;
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta, 1);
      _page = 1;
    });
  }

  void _goToCurrentMonth() {
    setState(() {
      _selectedMonth = DateTime.now();
      _page = 1;
    });
  }

  Future<void> _exportFinanceReportPdf() async {
    try {
      final repository = ref.read(madrassaFinanceRepositoryProvider);
      final expenses = await repository.getExpenses(
        category: _selectedCategory,
        month: DateFormat('yyyy-MM').format(_selectedMonth),
        instituteId: ref.read(selectedInstituteProvider).id,
      );
      
      final total = expenses.fold<double>(0, (sum, e) => sum + e.amount);
      
      final pdf = pw.Document();
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (context) => [
            pw.Text('Madrassa Expenditure Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Text('Month: ${DateFormat('MMMM yyyy').format(_selectedMonth)}'),
            pw.SizedBox(height: 8),
            pw.Text('Total Expenditure: SAR ${total.toStringAsFixed(2)}'),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Category', 'Description', 'Amount'],
              data: expenses.map((e) => [
                DateFormat('dd MMM yyyy').format(e.date),
                e.category,
                e.description.isEmpty ? 'Madrassa expense entry' : e.description,
                'SAR ${e.amount.toStringAsFixed(2)}',
              ]).toList(),
            ),
          ],
        ),
      );
      await Printing.layoutPdf(onLayout: (_) => pdf.save());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate PDF. ${friendlyErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _confirmDeleteExpense(MadrassaExpense expense) async {
    final isSalary = expense.category == 'Monthly Salary' || expense.category == 'Salary';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        title: Row(
          children: [
            const Icon(LucideIcons.alertTriangle, color: AbmTokens.danger, size: 22),
            const Gap(AbmTokens.s8),
            Text(isSalary ? 'Delete Salary Entry' : 'Delete Expense', style: AbmType.section),
          ],
        ),
        content: Text(
          isSalary
              ? 'Delete the salary disbursement of ${sar(expense.amount)} for ${expense.teacherName ?? 'this teacher'}?\n\nThis will remove the transaction from accounts and reopen the teacher in Payroll to allow re-processing.'
              : 'Delete this expense record of ${sar(expense.amount)} (${expense.category})?\n\nThis action cannot be undone.',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          AbmButton(label: 'Delete', danger: true, icon: LucideIcons.trash2, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(madrassaFinanceRepositoryProvider).deleteExpense(expense.id);
      ref.invalidate(_expensesProvider);
      ref.invalidate(_pnlProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Expense entry deleted successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete expense: ${friendlyErrorMessage(e)}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).asData?.value;
    final allowedModules = user != null ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role) : <String>{};
    final canEdit = user?.role.canEditFinance(allowedModules) ?? false;
    final hPad = context.isMobile ? AbmTokens.s16 : AbmTokens.s24;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: 'Madrassa Finance',
              subtitle: 'Expenditure, income and payroll for the selected month.',
              actions: [
                AbmIconButton(icon: LucideIcons.wallet, tooltip: 'Payroll', onTap: () => context.go(RouteNames.payroll)),
                if (canEdit)
                  AbmIconButton(icon: LucideIcons.tag, tooltip: 'Manage Categories', onTap: _showCategoryManager),
                AbmIconButton(icon: LucideIcons.calendar, tooltip: 'Select Month', onTap: _pickMonth),
                AbmIconButton(icon: LucideIcons.download, tooltip: 'Export PDF', onTap: _exportFinanceReportPdf),
              ],
            ),
          ),
          const AbmHairline(),
          // Interactive Month & Tab Bar
          Padding(
            padding: EdgeInsets.fromLTRB(hPad, AbmTokens.s12, hPad, 0),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final monthSwitcher = Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4, vertical: AbmTokens.s4),
                  decoration: BoxDecoration(
                    color: AbmTokens.canvas,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(LucideIcons.chevronLeft, size: 18, color: AbmTokens.ink),
                        onPressed: () => _changeMonth(-1),
                        tooltip: 'Previous Month',
                        visualDensity: VisualDensity.compact,
                      ),
                      Flexible(
                        child: InkWell(
                          onTap: _pickMonth,
                          borderRadius: AbmTokens.br8,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.calendar, size: 16, color: AbmTokens.brand),
                                const Gap(AbmTokens.s8),
                                Flexible(
                                  child: Text(
                                    DateFormat('MMMM yyyy').format(_selectedMonth),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AbmType.name.copyWith(color: AbmTokens.brand),
                                  ),
                                ),
                                const Gap(AbmTokens.s4),
                                const Icon(LucideIcons.chevronDown, size: 14, color: AbmTokens.muted),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(LucideIcons.chevronRight, size: 18, color: _isCurrentMonth ? AbmTokens.muted : AbmTokens.ink),
                        onPressed: _isCurrentMonth ? null : () => _changeMonth(1),
                        tooltip: 'Next Month',
                        visualDensity: VisualDensity.compact,
                      ),
                      if (!_isCurrentMonth) ...[
                        const Gap(AbmTokens.s4),
                        TextButton.icon(
                          onPressed: _goToCurrentMonth,
                          icon: const Icon(LucideIcons.rotateCcw, size: 12, color: AbmTokens.brand),
                          label: Text('Current', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
                final tabs = _FinanceTabs(
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                );
                if (constraints.maxWidth < 600) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      monthSwitcher,
                      const Gap(AbmTokens.s12),
                      tabs,
                    ],
                  );
                }
                return Row(
                  children: [
                    monthSwitcher,
                    const Gap(AbmTokens.s16),
                    Expanded(child: tabs),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: _tab == 0 ? _buildExpensesBody(context) : _buildIncomeBody(context),
          ),
        ],
      ),
    );
  }

  Widget _buildIncomeBody(BuildContext context) {
    final hPad = context.isMobile ? AbmTokens.s16 : AbmTokens.s24;
    final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final async = ref.watch(_pnlProvider(monthStr));
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AbmTokens.s16),
        child: AbmListSkeleton(),
      ),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(_pnlProvider(monthStr)),
      ),
      data: (data) {
        final totalIncome = (data['totalIncomes'] as num?)?.toDouble() ?? 0;
        final totalExpense = (data['totalExpenses'] as num?)?.toDouble() ?? 0;
        final net = (data['netBalance'] as num?)?.toDouble() ?? (totalIncome - totalExpense);
        final incomes = (data['incomes'] as List?) ?? [];
        final collected = incomes.where((e) => ((e['amount'] as num?) ?? 0) > 0).toList();

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _IncomeStatCard(
                    label: 'Total Fee Income',
                    value: totalIncome,
                    tint: AbmTokens.brand,
                    icon: LucideIcons.trendingUp,
                    subtitle: DateFormat('MMMM yyyy').format(_selectedMonth),
                  ),
                ),
                const Gap(AbmTokens.s16),
                Expanded(
                  child: _IncomeStatCard(
                    label: 'Net Balance',
                    value: net,
                    tint: net >= 0 ? AbmTokens.success : AbmTokens.danger,
                    icon: LucideIcons.scale,
                    subtitle: 'Fee Income − Total Expenditure',
                  ),
                ),
              ],
            ),
            const Gap(AbmTokens.s24),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Fee Collections', style: AbmType.section),
                Text('${collected.length} collections recorded this month', style: AbmType.secondary),
              ],
            ),
            const Gap(AbmTokens.s16),
            Expanded(
              child: collected.isEmpty
                  ? _buildEmptyState(context, 'No fee collections recorded for this month')
                  : ListView.separated(
                      itemCount: collected.length,
                      separatorBuilder: (_, _) => const Gap(AbmTokens.s8),
                      itemBuilder: (context, index) => _IncomeCard(row: Map<String, dynamic>.from(collected[index])),
                    ),
            ),
          ],
        );

        return Padding(
          padding: EdgeInsets.fromLTRB(hPad, AbmTokens.s16, hPad, AbmTokens.s16),
          child: content,
        );
      },
    );
  }

  Widget _buildExpensesBody(BuildContext context) {
    final hPad = context.isMobile ? AbmTokens.s16 : AbmTokens.s24;
    final user = ref.watch(authControllerProvider).asData?.value;
    final allowedModules = user != null ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role) : <String>{};
    final canEdit = user?.role.canEditFinance(allowedModules) ?? false;
    final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);

    final async = ref.watch(_expensesProvider(_ExpensesQuery(monthStr, _selectedCategory, _page)));
    final pnlAsync = ref.watch(_pnlProvider(monthStr));
    final categoriesAsync = ref.watch(_categoriesProvider);

    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AbmTokens.s16),
        child: AbmListSkeleton(),
      ),
      error: (e, _) => AbmError(
        message: friendlyErrorMessage(e),
        onRetry: () => ref.invalidate(_expensesProvider(_ExpensesQuery(monthStr, _selectedCategory, _page))),
      ),
      data: (pagedResult) {
        // Financial metrics from P&L report
        final pnlData = pnlAsync.asData?.value ?? {};
        final totalExpense = (pnlData['totalExpenses'] as num?)?.toDouble() ??
            pagedResult.items.fold<double>(0, (sum, e) => sum + e.amount);
        final totalIncome = (pnlData['totalIncomes'] as num?)?.toDouble() ?? 0;
        final netBalance = (pnlData['netBalance'] as num?)?.toDouble() ?? (totalIncome - totalExpense);
        
        final expenseSummary = (pnlData['expenseSummary'] as Map<String, dynamic>?) ?? {};
        final salaryTotal = (expenseSummary['Monthly Salary'] as num?)?.toDouble() ?? 0;
        final operationalTotal = (totalExpense - salaryTotal).clamp(0.0, double.infinity);
        
        final allExpensesList = (pnlData['expenses'] as List?) ?? [];
        final salaryDisbursementsCount = allExpensesList
            .where((e) => e['category'] == 'Monthly Salary' || e['category'] == 'Salary')
            .length;

        // Apply client-side search filter
        final displayItems = pagedResult.items.where((e) {
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          final teacher = (e.teacherName ?? '').toLowerCase();
          final desc = e.description.toLowerCase();
          final cat = e.category.toLowerCase();
          final emp = (e.employeeId ?? '').toLowerCase();
          return teacher.contains(q) || desc.contains(q) || cat.contains(q) || emp.contains(q);
        }).toList();

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 3-Stat Executive Dashboard Overview
            _buildExecutiveMetrics(
              context: context,
              totalExpense: totalExpense,
              salaryExpense: salaryTotal,
              operationalExpense: operationalTotal,
              salaryCount: salaryDisbursementsCount,
              totalIncome: totalIncome,
              netBalance: netBalance,
            ),
            const Gap(AbmTokens.s16),

            // Staff Salary & Payroll Integration Banner
            _buildPayrollLinkBanner(context, salaryDisbursementsCount, salaryTotal),
            const Gap(AbmTokens.s16),

            // Category Pills & Search Bar Row (responsive)
            LayoutBuilder(
              builder: (context, constraints) {
                final searchField = TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search expenses, teachers...',
                    hintStyle: AbmType.secondary,
                    prefixIcon: const Icon(LucideIcons.search, size: 16, color: AbmTokens.muted),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                    border: const OutlineInputBorder(
                      borderRadius: AbmTokens.br8,
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: AbmTokens.br8,
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: const OutlineInputBorder(
                      borderRadius: AbmTokens.br8,
                      borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
                    ),
                    filled: true,
                    fillColor: AbmTokens.fill,
                  ),
                  style: AbmType.body,
                );
                final chips = categoriesAsync.maybeWhen(
                  data: (categories) => _buildCategoryFilterChips(
                    context,
                    categories.where((c) => c.type == 'Expense').toList(),
                    salaryDisbursementsCount,
                  ),
                  orElse: () => const SizedBox.shrink(),
                );
                if (constraints.maxWidth < 680) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: SizedBox(height: 40, child: searchField)),
                          if (canEdit) ...[
                            const Gap(AbmTokens.s8),
                            AbmButton(
                              label: 'Add Expense',
                              icon: LucideIcons.plus,
                              onPressed: _showAddExpenseDialog,
                            ),
                          ],
                        ],
                      ),
                      const Gap(AbmTokens.s12),
                      chips,
                    ],
                  );
                }
                return Row(
                  children: [
                    SizedBox(width: 240, height: 40, child: searchField),
                    const Gap(AbmTokens.s12),
                    Expanded(child: chips),
                    if (canEdit) ...[
                      const Gap(AbmTokens.s12),
                      AbmButton(
                        label: 'Add Expense',
                        icon: LucideIcons.plus,
                        onPressed: _showAddExpenseDialog,
                      ),
                    ],
                  ],
                );
              },
            ),
            const Gap(AbmTokens.s16),

            // List of Expenses
            Expanded(
              child: displayItems.isEmpty
                  ? _buildEmptyState(
                      context,
                      _selectedCategory == 'Monthly Salary'
                          ? 'No teacher salaries recorded for this month yet.\nClick "Manage Payroll" to process monthly teacher salaries.'
                          : 'No expenses matching the criteria for this month.',
                      actionButton: _selectedCategory == 'Monthly Salary'
                          ? AbmButton(
                              label: 'Go to Payroll',
                              icon: LucideIcons.wallet,
                              onPressed: () => context.go(RouteNames.payroll),
                            )
                          : null,
                    )
                  : ListView.builder(
                      itemCount: displayItems.length,
                      itemBuilder: (context, index) {
                        final expense = displayItems[index];
                        final isSalary = expense.category == 'Monthly Salary' || expense.category == 'Salary';
                        return _ExpenseCard(
                          expense: expense,
                          canDelete: canEdit,
                          onDelete: () => _confirmDeleteExpense(expense),
                          onEdit: (canEdit && !isSalary) ? () => _showEditExpenseDialog(expense) : null,
                          onOpenPayroll: () => context.go(RouteNames.payroll),
                        );
                      },
                    ),
            ),
            if (pagedResult.totalPages > 1) ...[
              const Gap(AbmTokens.s12),
              AbmPaginationBar(
                page: pagedResult.page,
                totalPages: pagedResult.totalPages,
                total: pagedResult.total,
                onPage: (p) => setState(() => _page = p),
              ),
            ],
          ],
        );

        return Padding(
          padding: EdgeInsets.fromLTRB(hPad, AbmTokens.s16, hPad, AbmTokens.s16),
          child: content,
        );
      },
    );
  }

  Widget _buildExecutiveMetrics({
    required BuildContext context,
    required double totalExpense,
    required double salaryExpense,
    required double operationalExpense,
    required int salaryCount,
    required double totalIncome,
    required double netBalance,
  }) {
    final netColor = netBalance >= 0 ? AbmTokens.success : AbmTokens.danger;

    // Card 1: Total Expenditure — flat brand surface.
    final expenditureCard = Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.brand,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: BoxDecoration(
                  color: AbmTokens.onBrand.withValues(alpha: 0.12),
                  borderRadius: AbmTokens.br8,
                ),
                child: const Icon(LucideIcons.trendingDown, color: AbmTokens.onBrand, size: 16),
              ),
              const Gap(AbmTokens.s8),
              Expanded(
                child: Text(
                  'TOTAL EXPENDITURE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AbmType.tiny.copyWith(
                    color: AbmTokens.onBrand.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Gap(AbmTokens.s8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                decoration: BoxDecoration(
                  color: AbmTokens.gold.withValues(alpha: 0.25),
                  borderRadius: AbmTokens.br8,
                ),
                child: Text(
                  DateFormat('MMM yyyy').format(_selectedMonth),
                  style: AbmType.badge.copyWith(color: AbmTokens.gold),
                ),
              ),
            ],
          ),
          const Gap(AbmTokens.s12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(sar(totalExpense), style: AbmType.stat.copyWith(color: AbmTokens.onBrand)),
          ),
          const Gap(AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: 2,
            children: [
              Text(
                'Operational: ${sar(operationalExpense)}',
                style: AbmType.secondary.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.75)),
              ),
              Text(
                'Salaries: ${sar(salaryExpense)}',
                style: AbmType.secondary.copyWith(color: AbmTokens.gold, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );

    // Card 2: Staff Salaries & Payroll (Clickable link to Payroll) — flat card.
    final payrollCard = AbmPressable(
      onTap: () => context.go(RouteNames.payroll),
      semanticLabel: 'Staff payroll',
      child: Container(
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
                    color: AbmTokens.goldSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: const Icon(LucideIcons.userCheck, color: AbmTokens.gold, size: 16),
                ),
                const Gap(AbmTokens.s8),
                Text('STAFF PAYROLL',
                    style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                const Spacer(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Payroll', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                    const Gap(2),
                    const Icon(LucideIcons.arrowUpRight, size: 14, color: AbmTokens.brand),
                  ],
                ),
              ],
            ),
            const Gap(AbmTokens.s12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(sar(salaryExpense), style: AbmType.stat.copyWith(color: AbmTokens.brand)),
            ),
            const Gap(AbmTokens.s8),
            Text(
              salaryCount > 0
                  ? '$salaryCount Staff Disbursements Recorded'
                  : 'No salary entries recorded yet',
              style: AbmType.secondary.copyWith(
                color: salaryCount > 0 ? AbmTokens.success : AbmTokens.muted,
                fontWeight: salaryCount > 0 ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );

    // Card 3: Net Cash Position — flat card.
    final netCard = Container(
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
                  color: netColor.withValues(alpha: 0.1),
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(LucideIcons.scale, color: netColor, size: 16),
              ),
              const Gap(AbmTokens.s8),
              Text('NET BALANCE',
                  style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                decoration: BoxDecoration(
                  color: netColor.withValues(alpha: 0.1),
                  borderRadius: AbmTokens.br8,
                ),
                child: Text(
                  netBalance >= 0 ? 'Surplus' : 'Deficit',
                  style: AbmType.badge.copyWith(color: netColor),
                ),
              ),
            ],
          ),
          const Gap(AbmTokens.s12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${netBalance >= 0 ? '+' : ''}${sar(netBalance)}',
              style: AbmType.stat.copyWith(color: netColor),
            ),
          ),
          const Gap(AbmTokens.s8),
          Text(
            'Inflow: ${sar(totalIncome)}  •  Outflow: ${sar(totalExpense)}',
            style: AbmType.secondary,
          ),
        ],
      ),
    );

    if (context.isMobile) {
      return Column(
        children: [
          expenditureCard,
          const Gap(AbmTokens.s12),
          payrollCard,
          const Gap(AbmTokens.s12),
          netCard,
        ],
      );
    }

    // IntrinsicHeight gives the Row a bounded height so CrossAxisAlignment.stretch
    // can make the three cards equal height; without it the Row inherits the
    // Column's unbounded main-axis height and the stretched cards collapse.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: expenditureCard),
          const Gap(AbmTokens.s16),
          Expanded(child: payrollCard),
          const Gap(AbmTokens.s16),
          Expanded(child: netCard),
        ],
      ),
    );
  }

  Widget _buildPayrollLinkBanner(BuildContext context, int salaryCount, double salaryTotal) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 560;
        final textBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: AbmTokens.s8,
              runSpacing: AbmTokens.s4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Teacher & Staff Payroll System',
                  style: AbmType.name,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Text(
                    'Integrated with Finance',
                    style: AbmType.badge.copyWith(color: AbmTokens.brand),
                  ),
                ),
              ],
            ),
            const Gap(2),
            Text(
              salaryCount > 0
                  ? '$salaryCount teacher salaries (${sar(salaryTotal)}) processed from timetable attendance for ${DateFormat('MMMM yyyy').format(_selectedMonth)}.'
                  : 'Calculate attendance-adjusted monthly teacher compensation and automatically book disbursements into Finance.',
              style: AbmType.secondary,
            ),
          ],
        );
        final btn = AbmButton(
          label: 'Manage Payroll',
          icon: LucideIcons.arrowUpRight,
          onPressed: () => context.go(RouteNames.payroll),
          expand: compact,
        );
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
          decoration: BoxDecoration(
            color: AbmTokens.canvas,
            borderRadius: AbmTokens.br12,
            border: Border.all(color: AbmTokens.hairline),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AbmTokens.s8),
                          decoration: const BoxDecoration(
                            color: AbmTokens.brand,
                            borderRadius: AbmTokens.br12,
                          ),
                          child: const Icon(LucideIcons.users, color: AbmTokens.gold, size: 20),
                        ),
                        const Gap(AbmTokens.s12),
                        Expanded(child: textBlock),
                      ],
                    ),
                    const Gap(AbmTokens.s12),
                    btn,
                  ],
                )
              : Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AbmTokens.s8),
                      decoration: const BoxDecoration(
                        color: AbmTokens.brand,
                        borderRadius: AbmTokens.br12,
                      ),
                      child: const Icon(LucideIcons.users, color: AbmTokens.gold, size: 20),
                    ),
                    const Gap(AbmTokens.s16),
                    Expanded(child: textBlock),
                    const Gap(AbmTokens.s16),
                    btn,
                  ],
                ),
        );
      },
    );
  }

  Widget _buildCategoryFilterChips(
    BuildContext context,
    List<FinanceCategory> categories,
    int salaryCount,
  ) {
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
      Color? iconColor,
      int? count,
    }) {
      return AbmPressable(
        onTap: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: AbmTokens.fast,
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
          decoration: BoxDecoration(
            color: selected ? AbmTokens.brand : AbmTokens.fill,
            borderRadius: AbmTokens.br8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? AbmTokens.onBrand : (iconColor ?? AbmTokens.muted),
                ),
                const Gap(AbmTokens.s4),
              ],
              Text(
                label,
                style: AbmType.tiny.copyWith(
                  color: selected ? AbmTokens.onBrand : AbmTokens.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (count != null && count > 0) ...[
                const Gap(AbmTokens.s4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? AbmTokens.onBrand.withValues(alpha: 0.25) : AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Text(
                    '$count',
                    style: AbmType.badge.copyWith(color: selected ? AbmTokens.onBrand : AbmTokens.brand),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(
            label: 'All Expenses',
            selected: _selectedCategory == null,
            icon: LucideIcons.layers,
            onTap: () => setState(() {
              _selectedCategory = null;
              _page = 1;
            }),
          ),
          const Gap(8),
          chip(
            label: 'Staff Salaries',
            selected: _selectedCategory == 'Monthly Salary',
            icon: LucideIcons.userCheck,
            iconColor: AbmTokens.gold,
            count: salaryCount > 0 ? salaryCount : null,
            onTap: () => setState(() {
              _selectedCategory = _selectedCategory == 'Monthly Salary' ? null : 'Monthly Salary';
              _page = 1;
            }),
          ),
          for (final cat in categories) ...[
            if (cat.name != 'Monthly Salary') ...[
              const Gap(8),
              chip(
                label: cat.name,
                selected: _selectedCategory == cat.name,
                icon: _getCategoryIcon(cat.name),
                iconColor: _getCategoryColor(cat.name),
                onTap: () => setState(() {
                  _selectedCategory = _selectedCategory == cat.name ? null : cat.name;
                  _page = 1;
                }),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, String message, {Widget? actionButton}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AbmTokens.s32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.inbox, size: 44, color: AbmTokens.muted.withValues(alpha: 0.5)),
            const Gap(AbmTokens.s16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AbmType.secondary,
            ),
            if (actionButton != null) ...[
              const Gap(AbmTokens.s24),
              actionButton,
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickMonth() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) {
      setState(() {
        _selectedMonth = picked;
        _page = 1;
      });
    }
  }

  void _showAddExpenseDialog() {
    showDialog(
      context: context,
      builder: (context) => _AddExpenseDialog(
        currentMonth: _selectedMonth,
        onSuccess: () {
          ref.invalidate(_expensesProvider);
          ref.invalidate(_pnlProvider);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  void _showEditExpenseDialog(MadrassaExpense expense) {
    showDialog(
      context: context,
      builder: (context) => _AddExpenseDialog(
        currentMonth: _selectedMonth,
        expense: expense,
        onSuccess: () {
          ref.invalidate(_expensesProvider);
          ref.invalidate(_pnlProvider);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  void _showCategoryManager() {
    showDialog(
      context: context,
      builder: (context) => _CategoryManagerDialog(
        onChanged: () => ref.invalidate(_categoriesProvider),
      ),
    );
  }
}

// ─── Expense Card ─────────────────────────────────────────────────────────────

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({
    required this.expense,
    required this.canDelete,
    required this.onDelete,
    required this.onOpenPayroll,
    this.onEdit,
  });

  final MadrassaExpense expense;
  final bool canDelete;
  final VoidCallback onDelete;
  final VoidCallback onOpenPayroll;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final isSalary = expense.category == 'Monthly Salary' || expense.category == 'Salary';

    if (isSalary) {
      // Staff Salary Disbursement Card — faint gold-tinted surface, flat.
      return Container(
        margin: const EdgeInsets.only(bottom: AbmTokens.s12),
        padding: const EdgeInsets.all(AbmTokens.s16),
        decoration: BoxDecoration(
          color: AbmTokens.goldSoft,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          // Tighten: cluster the row content so the amount/actions don't strand
          // far from the description on wide monitors.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
            child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Teacher / Salary Avatar
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: AbmTokens.brand,
                shape: BoxShape.circle,
              ),
              child: const Icon(LucideIcons.userCheck, color: AbmTokens.gold, size: 20),
            ),
            const Gap(AbmTokens.s16),
            // Teacher Details & Attendance Note
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AbmTokens.brandSoft,
                          borderRadius: AbmTokens.br8,
                          border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          'TEACHER SALARY',
                          style: AbmType.badge.copyWith(color: AbmTokens.brand, letterSpacing: 0.5),
                        ),
                      ),
                      if (expense.employeeId != null && expense.employeeId!.isNotEmpty) ...[
                        const Gap(AbmTokens.s4),
                        Text(
                          '#${expense.employeeId}',
                          style: AbmType.secondary.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                      const Gap(AbmTokens.s8),
                      Flexible(
                        child: Text(
                          expense.teacherName ?? 'Teacher',
                          style: AbmType.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const Gap(AbmTokens.s4),
                  Text(
                    expense.description.isNotEmpty ? expense.description : 'Monthly attendance salary disbursement',
                    style: AbmType.secondary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Gap(AbmTokens.s4),
                  Row(
                    children: [
                      const Icon(LucideIcons.calendar, size: 12, color: AbmTokens.muted),
                      const Gap(AbmTokens.s4),
                      Text(
                        DateFormat('dd MMM yyyy').format(expense.date),
                        style: AbmType.tiny,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Gap(AbmTokens.s16),
            // Amount & Actions
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  sar(expense.amount),
                  style: AbmType.section.copyWith(color: AbmTokens.danger),
                ),
                const Gap(AbmTokens.s4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AbmPressable(
                      onTap: onOpenPayroll,
                      semanticLabel: 'Open payroll',
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                        decoration: const BoxDecoration(
                          color: AbmTokens.brandSoft,
                          borderRadius: AbmTokens.br8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Payroll',
                              style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                            ),
                            const Gap(2),
                            const Icon(LucideIcons.arrowUpRight, size: 12, color: AbmTokens.brand),
                          ],
                        ),
                      ),
                    ),
                    if (canDelete) ...[
                      const Gap(AbmTokens.s4),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 15, color: AbmTokens.danger),
                        onPressed: onDelete,
                        tooltip: 'Delete salary disbursement',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
          ),
        ),
      );
    }

    // Standard Operational Expense Card
    final catColor = _getCategoryColor(expense.category);
    final catIcon = _getCategoryIcon(expense.category);

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
          child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.1),
              borderRadius: AbmTokens.br12,
            ),
            child: Icon(catIcon, color: catColor, size: 20),
          ),
          const Gap(AbmTokens.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: catColor.withValues(alpha: 0.1),
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(
                        expense.category.toUpperCase(),
                        style: AbmType.badge.copyWith(color: catColor, letterSpacing: 0.5),
                      ),
                    ),
                    if (expense.accountSegment != null && expense.accountSegment!.isNotEmpty) ...[
                      const Gap(AbmTokens.s4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AbmTokens.brandSoft,
                          borderRadius: AbmTokens.br8,
                          border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                        ),
                        child: Text(
                          expense.accountSegment!,
                          style: AbmType.badge.copyWith(color: AbmTokens.brand),
                        ),
                      ),
                    ],
                  ],
                ),
                const Gap(AbmTokens.s4),
                Text(
                  expense.description.isEmpty ? 'Madrassa expense entry' : expense.description,
                  style: AbmType.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const Gap(AbmTokens.s4),
                Text(
                  DateFormat('dd MMM yyyy').format(expense.date),
                  style: AbmType.tiny,
                ),
              ],
            ),
          ),
          const Gap(AbmTokens.s16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                sar(expense.amount),
                style: AbmType.section.copyWith(color: AbmTokens.danger),
              ),
              if (canDelete) ...[
                const Gap(AbmTokens.s4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onEdit != null)
                      IconButton(
                        icon: const Icon(LucideIcons.pencil, size: 15, color: AbmTokens.brand),
                        onPressed: onEdit,
                        tooltip: 'Edit expense',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      ),
                    const Gap(AbmTokens.s4),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2, size: 15, color: AbmTokens.danger),
                      onPressed: onDelete,
                      tooltip: 'Delete expense',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
          ),
        ),
    );
  }
}

// ─── Add Expense Dialog ────────────────────────────────────────────────────────

class _AddExpenseDialog extends ConsumerStatefulWidget {
  const _AddExpenseDialog({required this.currentMonth, required this.onSuccess, this.expense});
  final DateTime currentMonth;
  final VoidCallback onSuccess;
  final MadrassaExpense? expense;

  @override
  ConsumerState<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends ConsumerState<_AddExpenseDialog> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  String? _selectedCategory;
  String? _accountSegment;
  late DateTime _selectedDate;
  bool _isSaving = false;

  bool get _isEdit => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _selectedDate = e?.date ?? widget.currentMonth;
    if (e != null) {
      _amountController.text = e.amount % 1 == 0 ? e.amount.toStringAsFixed(0) : e.amount.toString();
      _descriptionController.text = e.description;
      _selectedCategory = e.category;
      _accountSegment = e.accountSegment;
    } else {
      final currentInst = ref.read(selectedInstituteProvider);
      if (currentInst.name.toUpperCase().contains('CRE') || currentInst.id == '6a37837e5ac32f68075f0108') {
        _accountSegment = 'CRE';
      } else {
        _accountSegment = 'Madrasa';
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) setState(() => _selectedDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(_categoriesProvider);

    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Text(_isEdit ? 'Edit Expense' : 'Add Madrassa Expense', style: AbmType.section),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _accountSegment ?? 'Madrasa',
              decoration: _formFieldDecoration('Account Segment / Institute'),
              style: AbmType.body,
              items: const [
                DropdownMenuItem(value: 'Madrasa', child: Text('Madrasa')),
                DropdownMenuItem(value: 'CRE', child: Text('CRE (Center for Religious Education)')),
                DropdownMenuItem(value: 'Organization', child: Text('Organization')),
              ],
              onChanged: (v) => setState(() => _accountSegment = v),
            ),
            const Gap(AbmTokens.s16),
            categoriesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              error: (e, _) => Text('Error loading categories. ${friendlyErrorMessage(e)}', style: AbmType.secondary),
              data: (categories) {
                final names = categories.where((c) => c.type == 'Expense').map((c) => c.name).toList();
                // Keep the edited expense's category selectable even if it's no longer a listed category.
                if (_selectedCategory != null && !names.contains(_selectedCategory)) names.insert(0, _selectedCategory!);
                _selectedCategory ??= names.isNotEmpty ? names.first : null;
                return DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: _formFieldDecoration('Category'),
                  style: AbmType.body,
                  items: names.map((n) => DropdownMenuItem(value: n, child: Text(n))).toList(),
                  onChanged: (v) => setState(() => _selectedCategory = v),
                );
              },
            ),
            if (_selectedCategory == 'Monthly Salary') ...[
              const Gap(AbmTokens.s12),
              Container(
                padding: const EdgeInsets.all(AbmTokens.s12),
                decoration: BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.hairline),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.lightbulb, size: 18, color: AbmTokens.gold),
                    const Gap(AbmTokens.s8),
                    Expanded(
                      child: Text(
                        'Teacher salaries can be calculated and recorded automatically in the Payroll module.',
                        style: AbmType.tiny,
                      ),
                    ),
                    const Gap(AbmTokens.s8),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        context.go(RouteNames.payroll);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
                        visualDensity: VisualDensity.compact,
                      ),
                      child: Text('Go to Payroll', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ],
            const Gap(AbmTokens.s16),
            ABMTextField(
              label: 'Amount (SAR)',
              controller: _amountController,
              keyboardType: TextInputType.number,
              hint: 'Enter amount',
            ),
            const Gap(AbmTokens.s16),
            ABMTextField(
              label: 'Description',
              controller: _descriptionController,
              hint: 'E.g. Monthly rent, Utility bills...',
            ),
            const Gap(AbmTokens.s16),
            InkWell(
              onTap: _pickDate,
              borderRadius: AbmTokens.br8,
              child: InputDecorator(
                decoration: _formFieldDecoration('Date', icon: LucideIcons.calendar),
                child: Text(DateFormat('dd MMM yyyy').format(_selectedDate), style: AbmType.body),
              ),
            ),
          ],
        ),
      ),
      actions: [
        AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: _isSaving ? null : () => Navigator.pop(context)),
        AbmButton(
          label: _isSaving
              ? (_isEdit ? 'Updating…' : 'Saving…')
              : (_isEdit ? 'Update Expense' : 'Save Expense'),
          onPressed: _isSaving ? null : _submit,
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) return;
    if (_selectedCategory == null) return;

    final user = ref.read(authControllerProvider).asData?.value;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error: User not authenticated')),
      );
      return;
    }

    final activeInstitute = ref.read(selectedInstituteProvider);

    setState(() => _isSaving = true);
    try {
      if (_isEdit) {
        await ref.read(madrassaFinanceRepositoryProvider).updateExpense(
              id: widget.expense!.id,
              category: _selectedCategory!,
              amount: amount,
              description: _descriptionController.text,
              date: _selectedDate,
              instituteId: widget.expense!.instituteId ?? activeInstitute.id,
              accountSegment: _accountSegment,
            );
      } else {
        await ref.read(madrassaFinanceRepositoryProvider).addExpense(
              category: _selectedCategory!,
              amount: amount,
              description: _descriptionController.text,
              processedBy: user.id,
              date: _selectedDate,
              instituteId: activeInstitute.id,
              accountSegment: _accountSegment,
            );
      }
      widget.onSuccess();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

// ─── Category Manager Dialog ───────────────────────────────────────────────────

class _CategoryManagerDialog extends ConsumerStatefulWidget {
  const _CategoryManagerDialog({required this.onChanged});
  final VoidCallback onChanged;

  @override
  ConsumerState<_CategoryManagerDialog> createState() => _CategoryManagerDialogState();
}

class _CategoryManagerDialogState extends ConsumerState<_CategoryManagerDialog> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(_categoriesProvider);

    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Row(
        children: [
          const Icon(LucideIcons.tag, size: 20, color: AbmTokens.brand),
          const Gap(AbmTokens.s8),
          Text('Manage Categories', style: AbmType.section),
          const Spacer(),
          IconButton(
            onPressed: _showAddCategoryDialog,
            icon: const Icon(LucideIcons.plus, color: AbmTokens.brand),
            tooltip: 'Add Category',
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width * 0.9 < 400 ? MediaQuery.sizeOf(context).width * 0.9 : 400,
        height: 420,
        child: categoriesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
          error: (e, _) => AbmError(message: friendlyErrorMessage(e)),
          data: (categories) {
            if (categories.isEmpty) {
              return const AbmEmpty(icon: LucideIcons.tag, title: 'No categories yet');
            }
            return ListView.separated(
              itemCount: categories.length,
              separatorBuilder: (_, _) => const AbmHairline(),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final typeColor = cat.type == 'Income' ? AbmTokens.success : AbmTokens.warning;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4),
                  leading: Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(
                      color: AbmTokens.brandSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      cat.isSystem ? LucideIcons.lock : LucideIcons.tag,
                      size: 16,
                      color: AbmTokens.brand,
                    ),
                  ),
                   title: Row(
                    children: [
                      Flexible(child: Text(cat.name, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const Gap(AbmTokens.s8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.1),
                          borderRadius: AbmTokens.br8,
                        ),
                        child: Text(cat.type, style: AbmType.badge.copyWith(color: typeColor)),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cat.description.isNotEmpty)
                        Text(cat.description, style: AbmType.secondary),
                      if (cat.type == 'Income')
                        Text('Default Amount: SAR ${cat.amount.toStringAsFixed(0)}',
                             style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  trailing: cat.isSystem
                      ? const Tooltip(
                          message: 'System category',
                          child: Icon(LucideIcons.shieldCheck, size: 16, color: AbmTokens.muted),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(LucideIcons.pencil, size: 16, color: AbmTokens.brand),
                              onPressed: () => _showEditCategoryDialog(cat),
                              tooltip: 'Edit',
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.trash2, size: 16, color: AbmTokens.danger),
                              onPressed: _loading ? null : () => _deleteCategory(cat),
                              tooltip: 'Delete',
                            ),
                          ],
                        ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        AbmButton(label: 'Close', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(context)),
      ],
    );
  }

  void _showAddCategoryDialog() {
    showDialog(
      context: context,
      builder: (ctx) => _CategoryFormDialog(
        title: 'Add Category',
        onSave: (name, description, type, amount) async {
          await ref.read(madrassaFinanceRepositoryProvider).createCategory(
                name: name,
                description: description,
                type: type,
                amount: amount,
              );
          ref.invalidate(_categoriesProvider);
          widget.onChanged();
        },
      ),
    );
  }

  void _showEditCategoryDialog(FinanceCategory category) {
    showDialog(
      context: context,
      builder: (ctx) => _CategoryFormDialog(
        title: 'Edit Category',
        initialName: category.name,
        initialDescription: category.description,
        initialType: category.type,
        initialAmount: category.amount,
        onSave: (name, description, type, amount) async {
          await ref.read(madrassaFinanceRepositoryProvider).updateCategory(
                id: category.id,
                name: name,
                description: description,
                type: type,
                amount: amount,
              );
          ref.invalidate(_categoriesProvider);
          widget.onChanged();
        },
      ),
    );
  }

  Future<void> _deleteCategory(FinanceCategory category) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        title: Text('Delete Category', style: AbmType.section),
        content: Text('Delete "${category.name}"? This cannot be undone.', style: AbmType.body),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          AbmButton(label: 'Delete', danger: true, icon: LucideIcons.trash2, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _loading = true);
    try {
      await ref.read(madrassaFinanceRepositoryProvider).deleteCategory(category.id);
      ref.invalidate(_categoriesProvider);
      widget.onChanged();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ─── Category Form Dialog ──────────────────────────────────────────────────────

class _CategoryFormDialog extends StatefulWidget {
  const _CategoryFormDialog({
    required this.title,
    required this.onSave,
    this.initialName,
    this.initialDescription,
    this.initialType,
    this.initialAmount,
  });
  final String title;
  final String? initialName;
  final String? initialDescription;
  final String? initialType;
  final double? initialAmount;
  final Future<void> Function(String name, String description, String type, double amount) onSave;

  @override
  State<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<_CategoryFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _amountController;
  late String _type;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName ?? '');
    _descController = TextEditingController(text: widget.initialDescription ?? '');
    _amountController = TextEditingController(text: widget.initialAmount?.toStringAsFixed(0) ?? '0');
    _type = widget.initialType ?? 'Expense';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Text(widget.title, style: AbmType.section),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ABMTextField(
              label: 'Category Name',
              controller: _nameController,
              hint: 'e.g. Electricity Bills',
            ),
            const Gap(AbmTokens.s16),
            ABMTextField(
              label: 'Description (optional)',
              controller: _descController,
              hint: 'Brief description',
            ),
            const Gap(AbmTokens.s16),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: _formFieldDecoration('Account Type'),
              style: AbmType.body,
              items: ['Expense', 'Income']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _type = v!),
            ),
            if (_type == 'Income') ...[
              const Gap(AbmTokens.s16),
              ABMTextField(
                label: 'Default Amount (SAR)',
                controller: _amountController,
                keyboardType: TextInputType.number,
                hint: 'e.g. 1000',
              ),
            ],
          ],
        ),
      ),
      actions: [
        AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: _saving ? null : () => Navigator.pop(context)),
        AbmButton(label: _saving ? 'Saving…' : 'Save', onPressed: _saving ? null : _submit),
      ],
    );
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Category name cannot be empty')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final amount = double.tryParse(_amountController.text) ?? 0;
      await widget.onSave(name, _descController.text.trim(), _type, amount);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ─── Income tab widgets ─────────────────────────────────────────────────────

class _FinanceTabs extends StatelessWidget {
  const _FinanceTabs({required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(int i, String label, IconData icon) {
      final active = index == i;
      return Expanded(
        child: AbmPressable(
          onTap: () => onChanged(i),
          semanticLabel: label,
          child: AnimatedContainer(
            duration: AbmTokens.med,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: active ? AbmTokens.brand : Colors.transparent,
              borderRadius: AbmTokens.br8,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: active ? AbmTokens.onBrand : AbmTokens.muted),
                const Gap(AbmTokens.s8),
                Text(label,
                    style: AbmType.name.copyWith(color: active ? AbmTokens.onBrand : AbmTokens.muted)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s4),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(children: [
        tab(0, 'Expenditure', LucideIcons.trendingDown),
        tab(1, 'Income', LucideIcons.trendingUp),
      ]),
    );
  }
}

class _IncomeStatCard extends StatelessWidget {
  const _IncomeStatCard({
    required this.label,
    required this.value,
    required this.tint,
    required this.icon,
    required this.subtitle,
  });
  final String label, subtitle;
  final double value;
  final Color tint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: AbmTokens.onBrand.withValues(alpha: 0.8), size: 18),
            const Gap(AbmTokens.s8),
            Text(label, style: AbmType.secondary.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.75))),
          ]),
          const Gap(AbmTokens.s8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(sar(value), style: AbmType.stat.copyWith(color: AbmTokens.onBrand)),
          ),
          const Gap(AbmTokens.s4),
          Text(subtitle, style: AbmType.tiny.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.7)), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _IncomeCard extends StatelessWidget {
  const _IncomeCard({required this.row});
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final name = (row['studentName'] ?? 'Fee payment').toString();
    final adm = (row['admissionNumber'] ?? '').toString();
    final grade = (row['grade'] ?? '').toString();
    final month = (row['monthLabel'] ?? '').toString();
    final amount = ((row['amount'] as num?) ?? 0).toDouble();
    final receipt = (row['receiptNumber'] ?? '').toString();
    final paidOn = row['paidOn'] != null ? DateTime.tryParse(row['paidOn'].toString()) : null;

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 42, height: 42,
            decoration: const BoxDecoration(
              color: AbmTokens.brandSoft,
              borderRadius: AbmTokens.br12,
            ),
            child: const Icon(LucideIcons.banknote, color: AbmTokens.brand, size: 20),
          ),
          const Gap(AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const Gap(2),
                Text(
                  [
                    if (adm.isNotEmpty) 'ID $adm',
                    if (grade.isNotEmpty) grade,
                    if (month.isNotEmpty) month,
                    if (receipt.isNotEmpty) receipt,
                  ].join('  •  '),
                  style: AbmType.secondary,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const Gap(AbmTokens.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('+ ${sar(amount)}', style: AbmType.name.copyWith(color: AbmTokens.success)),
              if (paidOn != null)
                Text(DateFormat('dd MMM').format(paidOn), style: AbmType.tiny),
            ],
          ),
        ],
      ),
    );
  }
}
