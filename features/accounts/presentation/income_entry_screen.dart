
import 'package:abm_madrasa/core/auth/role_permissions.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/settings/presentation/permission_controller.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';


// ─── Model ─────────────────────────────────────────────────────────────────────

class _IncomeEntry {
  final String id;
  final String category;
  final double amount;
  final String description;
  final DateTime date;
  final String accountSegment;

  const _IncomeEntry({
    required this.id,
    required this.category,
    required this.amount,
    required this.description,
    required this.date,
    required this.accountSegment,
  });

  factory _IncomeEntry.fromJson(Map<String, dynamic> j) => _IncomeEntry(
        id: (j['_id'] as String?) ?? '',
        category: j['category'] as String? ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        description: j['description'] as String? ?? '',
        date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
        accountSegment: j['accountSegment'] as String? ?? 'Madrasa',
      );
}

// ─── Provider ──────────────────────────────────────────────────────────────────

class _IncomeFilter {
  final String month;
  final String instituteId;
  final String segment;
  const _IncomeFilter(this.month, this.instituteId, this.segment);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _IncomeFilter &&
          runtimeType == other.runtimeType &&
          month == other.month &&
          instituteId == other.instituteId &&
          segment == other.segment;

  @override
  int get hashCode => Object.hash(month, instituteId, segment);
}

final _incomeEntriesProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, _IncomeFilter>(
    (ref, filter) async {
  final dio = ref.read(dioProvider);
  final response = await dio.get('/accounts/daily-income', queryParameters: {
    'month': filter.month,
    if (filter.instituteId.isNotEmpty) 'instituteId': filter.instituteId,
    if (filter.segment != 'All') 'accountSegment': filter.segment,
  });
  return response.data as Map<String, dynamic>;
});

// ─── Screen ────────────────────────────────────────────────────────────────────

class IncomeEntryScreen extends ConsumerStatefulWidget {
  const IncomeEntryScreen({super.key});

  @override
  ConsumerState<IncomeEntryScreen> createState() => _IncomeEntryScreenState();
}

class _IncomeEntryScreenState extends ConsumerState<IncomeEntryScreen> {
  DateTime _selectedMonth = DateTime.now();
  String _selectedSegment = 'All';
  final _segments = ['All', 'Organization', 'Madrasa', 'CRE'];

  Future<void> _exportIncomePdf(double total, List<_IncomeEntry> entries) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Daily Income Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Month: ${DateFormat('MMMM yyyy').format(_selectedMonth)}'),
          pw.SizedBox(height: 8),
          pw.Text('Segment. ${friendlyErrorMessage(_selectedSegment)}'),
          pw.SizedBox(height: 8),
          pw.Text('Total Income: SAR ${total.toStringAsFixed(2)}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['Date', 'Category', 'Description', 'Segment', 'Amount'],
            data: entries.map((e) => [
              DateFormat('dd MMM yyyy').format(e.date),
              e.category,
              e.description,
              e.accountSegment,
              'SAR ${e.amount.toStringAsFixed(2)}',
            ]).toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (_) => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    final institute = ref.watch(selectedInstituteProvider);
    final user = ref.watch(authControllerProvider).asData?.value;
    final allowedModules = user != null ? ref.read(permissionControllerProvider.notifier).getPermissionsForRole(user.role) : <String>{};
    final canEdit = user?.role.canEditFinance(allowedModules) ?? false;
    final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
    final filter = _IncomeFilter(monthStr, institute.id, _selectedSegment);
    final asyncData = ref.watch(_incomeEntriesProvider(filter));

    final body = Padding(
      padding: const EdgeInsets.all(AbmTokens.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Segment tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final seg in _segments)
                  Padding(
                    padding: const EdgeInsets.only(right: AbmTokens.s8),
                    child: AbmChip(
                      label: seg,
                      selected: _selectedSegment == seg,
                      onTap: () => setState(() => _selectedSegment = seg),
                    ),
                  ),
              ],
            ),
          ),
          const Gap(AbmTokens.s24),

          // Month summary — flat brand surface (no gradient/shadow)
          asyncData.when(
            loading: () => const SizedBox.shrink(),
            error: (e, _) => const SizedBox.shrink(),
            data: (data) {
              final total = (data['total'] as num?)?.toDouble() ?? 0;
              final entries = (data['entries'] as List?) ?? [];
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AbmTokens.s24),
                decoration: const BoxDecoration(
                  color: AbmTokens.brand,
                  borderRadius: AbmTokens.br12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Total Income',
                              style: AbmType.secondary.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.7))),
                          const Gap(AbmTokens.s4),
                          Text(sar(total), style: AbmType.stat.copyWith(color: AbmTokens.onBrand)),
                          Text(DateFormat('MMMM yyyy').format(_selectedMonth),
                              style: AbmType.tiny.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.7))),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${entries.length}', style: AbmType.stat.copyWith(color: AbmTokens.onBrand)),
                        Text('Entries',
                            style: AbmType.tiny.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.7))),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const Gap(AbmTokens.s24),

          Text('${DateFormat('MMMM yyyy').format(_selectedMonth)} Income Entries', style: AbmType.section),
          const Gap(AbmTokens.s12),

          // Entries list
          Expanded(
            child: asyncData.when(
              loading: () => const AbmListSkeleton(),
              error: (e, _) => AbmError(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(_incomeEntriesProvider),
              ),
              data: (data) {
                final rawEntries = (data['entries'] as List?) ?? [];
                final entries = rawEntries.map((e) => _IncomeEntry.fromJson(e as Map<String, dynamic>)).toList();
                if (entries.isEmpty) {
                  return AbmEmpty(
                    icon: LucideIcons.trendingUp,
                    title: 'No income entries for this period',
                    actionLabel: canEdit ? 'Add First Entry' : null,
                    onAction: canEdit ? () => _showAddDialog(context) : null,
                  );
                }
                return ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _IncomeCard(entry: entries[index]),
                );
              },
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: AbmTopBar(
              title: 'Daily Income Entry',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.calendar,
                  tooltip: 'Select Month',
                  onTap: _pickMonth,
                ),
                asyncData.whenData((data) {
                  final total = (data['total'] as num?)?.toDouble() ?? 0;
                  final rawEntries = (data['entries'] as List?) ?? [];
                  final entries = rawEntries.map((e) => _IncomeEntry.fromJson(e as Map<String, dynamic>)).toList();
                  return AbmIconButton(
                    icon: LucideIcons.download,
                    tooltip: 'Export PDF',
                    onTap: () => _exportIncomePdf(total, entries),
                  );
                }).value ?? const SizedBox.shrink(),
                if (canEdit)
                  AbmIconButton(
                    icon: LucideIcons.plus,
                    tooltip: 'Add Income',
                    onTap: () => _showAddDialog(context),
                  ),
              ],
            ),
          ),
          Expanded(
            child: context.isDesktop
                ? Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
                      child: body,
                    ),
                  )
                : body,
          ),
        ],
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
    if (picked != null) setState(() => _selectedMonth = picked);
  }

  void _showAddDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => _AddIncomeDialog(
        onSuccess: () => ref.invalidate(_incomeEntriesProvider),
      ),
    );
  }
}

// ─── Income Card ───────────────────────────────────────────────────────────────

class _IncomeCard extends StatelessWidget {
  const _IncomeCard({required this.entry});
  final _IncomeEntry entry;

  Color get _segmentColor {
    switch (entry.accountSegment) {
      case 'Organization': return AbmTokens.brand;
      case 'CRE': return AbmTokens.gold;
      default: return AbmTokens.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: AbmTokens.hairAll,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: BoxDecoration(
              color: _segmentColor.withValues(alpha: 0.1),
              borderRadius: AbmTokens.br8,
            ),
            child: Icon(LucideIcons.trendingUp, color: _segmentColor, size: 20),
          ),
          const Gap(AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.category, style: AbmType.name),
                if (entry.description.isNotEmpty)
                  Text(entry.description, style: AbmType.secondary),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(DateFormat('dd MMM yyyy').format(entry.date), style: AbmType.tiny),
                    const Gap(AbmTokens.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: BoxDecoration(
                        color: _segmentColor.withValues(alpha: 0.1),
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(entry.accountSegment,
                          style: AbmType.tiny.copyWith(color: _segmentColor, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text('+${sar(entry.amount)}', style: AbmType.name.copyWith(color: AbmTokens.success)),
        ],
      ),
    );
  }
}

// ─── Add Income Dialog ──────────────────────────────────────────────────────────

class _AddIncomeDialog extends ConsumerStatefulWidget {
  const _AddIncomeDialog({required this.onSuccess});
  final VoidCallback onSuccess;

  @override
  ConsumerState<_AddIncomeDialog> createState() => _AddIncomeDialogState();
}

class _AddIncomeDialogState extends ConsumerState<_AddIncomeDialog> {
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final _categoryController = TextEditingController();
  String _segment = 'Madrasa';
  DateTime _date = DateTime.now();
  bool _isSaving = false;

  final _incomeCategories = ['Donation', 'Grant', 'Zakat', 'Charity', 'Government Aid', 'Other Income'];

  @override
  void initState() {
    super.initState();
    _categoryController.text = _incomeCategories.first;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Enter a valid amount greater than 0.')));
      return;
    }
    final category = _categoryController.text.trim();
    if (category.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Please choose a category.')));
      return;
    }

    final institute = ref.read(selectedInstituteProvider);
    setState(() => _isSaving = true);
    try {
      final dio = ref.read(dioProvider);
      await dio.post('/accounts/daily-income', data: {
        'category': category,
        'amount': amount,
        'description': _descController.text.trim(),
        'date': _date.toIso8601String(),
        'accountSegment': _segment,
        'instituteId': institute.id,
      });
      widget.onSuccess();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Text('Add Income Entry', style: AbmType.section),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _categoryController.text.isNotEmpty && _incomeCategories.contains(_categoryController.text)
                      ? _categoryController.text
                      : _incomeCategories.first,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
                  items: _incomeCategories.map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (v) => setState(() => _categoryController.text = v ?? _incomeCategories.first),
                ),
                const Gap(AbmTokens.s16),
                ABMTextField(
                  label: 'Amount (SAR)',
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  hint: 'Enter amount',
                ),
                const Gap(AbmTokens.s16),
                ABMTextField(
                  label: 'Description (optional)',
                  controller: _descController,
                  hint: 'Source or notes',
                ),
                const Gap(AbmTokens.s16),
                DropdownButtonFormField<String>(
                  initialValue: _segment,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Account Segment', border: OutlineInputBorder()),
                  items: ['Organization', 'Madrasa', 'CRE']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) => setState(() => _segment = v!),
                ),
            const Gap(AbmTokens.s16),
            AbmButton(
              label: 'Date: ${DateFormat('dd MMM yyyy').format(_date)}',
              onPressed: _pickDate,
              kind: AbmButtonKind.secondary,
              icon: LucideIcons.calendar,
              expand: true,
            ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        AbmButton(label: 'Cancel', onPressed: () => Navigator.pop(context), kind: AbmButtonKind.text),
        AbmButton(label: _isSaving ? 'Saving…' : 'Save', onPressed: _isSaving ? null : _submit),
      ],
    );
  }
}
