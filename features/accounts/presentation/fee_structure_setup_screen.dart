import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/accounts/data/finance_repository.dart';
import 'package:abm_madrasa/features/accounts/domain/account_models.dart';
import 'package:abm_madrasa/features/accounts/presentation/fee_structure_controller.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/institute_banner_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Token-styled input decoration for the fee-structure forms.
InputDecoration _abmFieldDecoration({
  String? label,
  String? hint,
  String? helperText,
  String? prefixText,
  IconData? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    helperText: helperText,
    prefixText: prefixText,
    prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 16, color: AbmTokens.muted) : null,
    suffixIcon: suffixIcon,
    isDense: true,
    filled: true,
    fillColor: AbmTokens.fill,
    labelStyle: AbmType.secondary,
    floatingLabelStyle: AbmType.secondary.copyWith(color: AbmTokens.brand),
    hintStyle: AbmType.secondary,
    helperStyle: AbmType.tiny,
    prefixStyle: AbmType.body,
    border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide.none),
    enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: AbmTokens.hairSide),
    focusedBorder:
        const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 2)),
  );
}

class FeeStructureSetupScreen extends ConsumerStatefulWidget {
  const FeeStructureSetupScreen({super.key});

  @override
  ConsumerState<FeeStructureSetupScreen> createState() => _FeeStructureSetupScreenState();
}

class _FeeStructureSetupScreenState extends ConsumerState<FeeStructureSetupScreen> {
  @override
  Widget build(BuildContext context) {
    final asyncStructures = ref.watch(feeStructureControllerProvider);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Fee Structure Setup',
        subtitle: 'Define default fee templates per grade/classroom',
        actions: [
          AbmIconButton(
            icon: LucideIcons.slidersHorizontal,
            tooltip: 'Fee Rules & Discounts',
            onTap: () => showDialog(
              context: context,
              builder: (_) => _FeeTrackingDialog(instituteId: ref.read(selectedInstituteProvider).id),
            ),
          ),
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh',
            onTap: () => ref.read(feeStructureControllerProvider.notifier).refresh(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s16, 0),
                child: Align(alignment: Alignment.centerLeft, child: InstituteBannerChip()),
              ),
              Expanded(
                child: asyncStructures.when(
                  data: (structures) {
                    if (structures.isEmpty) {
                      return const AbmEmpty(
                        icon: LucideIcons.fileQuestion,
                        title: 'No fee structures set up yet',
                        message: 'Create a template for each grade to auto-assign fees to students.',
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(AbmTokens.s16),
                      itemCount: structures.length,
                      itemBuilder: (context, index) {
                        final structure = structures[index];
                        return _FeeStructureCard(
                          structure: structure,
                          onDelete: () => _deleteStructure(structure),
                          onEdit: () => _showEditStructureDialog(context, structure),
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
                  error: (err, stack) => AbmError(
                    message: friendlyErrorMessage(err),
                    onRetry: () => ref.read(feeStructureControllerProvider.notifier).refresh(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddStructureDialog(context),
        backgroundColor: AbmTokens.brand,
        foregroundColor: AbmTokens.onBrand,
        elevation: 0,
        highlightElevation: 0,
        icon: const Icon(LucideIcons.plus),
        label: Text('Add Template', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
      ),
    );
  }

  Future<void> _deleteStructure(FeeStructureModel structure) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AbmTokens.canvas,
        shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
        title: Text('Confirm Delete', style: AbmType.title),
        content: Text(
          'Delete the fee template for "${structure.grade}"? This won\'t affect existing student fee records.',
          style: AbmType.body,
        ),
        actions: [
          AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx, false)),
          AbmButton(label: 'Delete', kind: AbmButtonKind.text, danger: true, onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ref.read(feeStructureControllerProvider.notifier).deleteStructure(structure.id);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  void _showAddStructureDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => const _AddStructureDialog(),
    );
  }

  void _showEditStructureDialog(BuildContext context, FeeStructureModel structure) {
    showDialog(
      context: context,
      builder: (ctx) => _AddStructureDialog(existing: structure),
    );
  }
}

// ─── Fee Structure Card ────────────────────────────────────────────────────────

const _kMonthAbbr = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// Empty months → recurring ('Every month'); otherwise the list, e.g. 'Apr, Oct'.
String _monthsLabelFor(List<int> months) {
  if (months.isEmpty) return 'Every month';
  final sorted = [...months]..sort();
  return sorted.map((m) => _kMonthAbbr[m - 1]).join(', ');
}

class _FeeStructureCard extends StatelessWidget {
  const _FeeStructureCard({
    required this.structure,
    required this.onDelete,
    required this.onEdit,
  });
  final FeeStructureModel structure;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s4),
          childrenPadding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s16),
          leading: Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
            child: const Icon(LucideIcons.layoutList, color: AbmTokens.brand, size: 18),
          ),
          title: Text(structure.grade, style: AbmType.section),
          subtitle: Text(
            'SAR ${structure.totalAmount.toStringAsFixed(0)} total • ${structure.lineItems.length} fee types${structure.hasTransport ? " • Includes transport" : ""}',
            style: AbmType.secondary,
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
              child: Column(
                children: [
                  ...structure.lineItems.asMap().entries.map((entry) {
                    final item = entry.value;
                    final isLast = entry.key == structure.lineItems.length - 1;
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
                          child: Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: AbmTokens.brand.withValues(alpha: 0.5),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const Gap(AbmTokens.s8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.title, style: AbmType.body),
                                    if (!item.title.toLowerCase().contains('admission'))
                                      Text(
                                        _monthsLabelFor(item.months),
                                        style: AbmType.secondary.copyWith(
                                          color: item.isRecurring ? AbmTokens.muted : AbmTokens.brand,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                'SAR ${item.amount.toStringAsFixed(0)}',
                                style: AbmType.name.copyWith(color: AbmTokens.brand),
                              ),
                            ],
                          ),
                        ),
                        if (!isLast) const AbmHairline(indent: 32),
                      ],
                    );
                  }),
                ],
              ),
            ),
            const Gap(AbmTokens.s12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AbmButton(
                  label: 'Edit',
                  kind: AbmButtonKind.secondary,
                  icon: LucideIcons.pencil,
                  onPressed: onEdit,
                ),
                const Gap(AbmTokens.s8),
                AbmButton(
                  label: 'Delete',
                  kind: AbmButtonKind.text,
                  danger: true,
                  icon: LucideIcons.trash2,
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class _AddStructureDialog extends ConsumerStatefulWidget {
  const _AddStructureDialog({this.existing});
  final FeeStructureModel? existing;

  @override
  ConsumerState<_AddStructureDialog> createState() => _AddStructureDialogState();
}

class _AddStructureDialogState extends ConsumerState<_AddStructureDialog> {
  // Grade selection: null = not chosen yet, '_custom_' = user typed custom
  static const _customKey = '_custom_';
  String? _selectedGrade;
  late final TextEditingController _customGradeCtrl;

  late final TextEditingController _admissionFeeCtrl;
  late final TextEditingController _monthlyFeeCtrl;
  late final TextEditingController _sportsFeeCtrl;
  late final TextEditingController _artsFeeCtrl;
  late final TextEditingController _exam1FeeCtrl;
  late final TextEditingController _exam2FeeCtrl;
  late final TextEditingController _tourFeeCtrl;
  bool _isSubmitting = false;

  // Month-based billing per fee (1 = Jan … 12 = Dec). Empty = recurring/every
  // month (and waived in vacation months). Admission is one-time, so it has no
  // month picker. Keyed by a stable slug matching each fee field below.
  final Map<String, List<int>> _months = {
    'monthly': [],
    'sports': [],
    'arts': [],
    'exam1': [],
    'exam2': [],
    'tour': [],
  };

  static const List<String> _monthAbbr = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  bool get _isEdit => widget.existing != null;

  /// The resolved grade string to save
  String get _effectiveGrade {
    if (_selectedGrade == _customKey) return _customGradeCtrl.text.trim();
    return _selectedGrade ?? '';
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    // On edit, pre-select the existing grade
    _selectedGrade = e?.grade;
    _customGradeCtrl = TextEditingController(text: e?.grade ?? '');

    // Pre-fill from existing line items
    double admission = 0, monthly = 0, sports = 0, arts = 0, exam1 = 0, exam2 = 0, tour = 0;
    if (e != null) {
      for (final item in e.lineItems) {
        final name = item.title.toLowerCase();
        if (name.contains('admission')) {
          admission = item.amount;
        } else if (name.contains('monthly') || name.contains('tuition')) {
          monthly = item.amount;
          _months['monthly'] = List.of(item.months);
        } else if (name.contains('sports')) {
          sports = item.amount;
          _months['sports'] = List.of(item.months);
        } else if (name.contains('arts')) {
          arts = item.amount;
          _months['arts'] = List.of(item.months);
        } else if (name.contains('exam-1') || name == 'exam-1 fee' || name == 'exam 1 fee') {
          exam1 = item.amount;
          _months['exam1'] = List.of(item.months);
        } else if (name.contains('exam-2') || name == 'exam-2 fee' || name == 'exam 2 fee') {
          exam2 = item.amount;
          _months['exam2'] = List.of(item.months);
        } else if (name.contains('tour')) {
          tour = item.amount;
          _months['tour'] = List.of(item.months);
        }
      }
    }

    _admissionFeeCtrl = TextEditingController(text: admission > 0 ? admission.toStringAsFixed(0) : '');
    _monthlyFeeCtrl = TextEditingController(text: monthly > 0 ? monthly.toStringAsFixed(0) : '');
    _sportsFeeCtrl = TextEditingController(text: sports > 0 ? sports.toStringAsFixed(0) : '');
    _artsFeeCtrl = TextEditingController(text: arts > 0 ? arts.toStringAsFixed(0) : '');
    _exam1FeeCtrl = TextEditingController(text: exam1 > 0 ? exam1.toStringAsFixed(0) : '');
    _exam2FeeCtrl = TextEditingController(text: exam2 > 0 ? exam2.toStringAsFixed(0) : '');
    _tourFeeCtrl = TextEditingController(text: tour > 0 ? tour.toStringAsFixed(0) : '');
  }

  @override
  void dispose() {
    _customGradeCtrl.dispose();
    _admissionFeeCtrl.dispose();
    _monthlyFeeCtrl.dispose();
    _sportsFeeCtrl.dispose();
    _artsFeeCtrl.dispose();
    _exam1FeeCtrl.dispose();
    _exam2FeeCtrl.dispose();
    _tourFeeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
      title: Text(_isEdit ? 'Edit Fee Structure' : 'Add Fee Structure', style: AbmType.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Grade selector ──────────────────────────────────────
              if (_isEdit)
                // On edit, grade is locked — just show it as a read-only field
                TextField(
                  controller: TextEditingController(text: widget.existing!.grade),
                  readOnly: true,
                  style: AbmType.body,
                  decoration: _abmFieldDecoration(
                    label: 'Grade / Classroom',
                    suffixIcon: const Icon(Icons.lock_outline, size: 16, color: AbmTokens.muted),
                  ),
                )
              else
                // On add, load all classrooms and show as a dropdown
                Consumer(
                  builder: (context, ref, _) {
                    final classroomsAsync = ref.watch(classroomControllerProvider);
                    final classroomNames = classroomsAsync.asData?.value
                            .map((c) => c.name)
                            .toList() ??
                        [];

                    // Build dropdown items: all classrooms + custom option
                    final items = <DropdownMenuItem<String>>[
                      ...classroomNames.map(
                        (name) => DropdownMenuItem(
                          value: name,
                          child: Text(name, style: AbmType.body),
                        ),
                      ),
                      DropdownMenuItem(
                        value: _customKey,
                        child: Row(
                          children: [
                            const Icon(LucideIcons.edit, size: 14, color: AbmTokens.muted),
                            const Gap(AbmTokens.s8),
                            Text('Custom grade...', style: AbmType.body),
                          ],
                        ),
                      ),
                    ];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: (_selectedGrade != null &&
                                  (_selectedGrade == _customKey ||
                                      classroomNames.contains(_selectedGrade)))
                              ? _selectedGrade
                              : null,
                          isExpanded: true,
                          style: AbmType.body,
                          decoration: _abmFieldDecoration(
                            label: 'Grade / Classroom',
                            hint: classroomsAsync.isLoading
                                ? 'Loading classrooms...'
                                : 'Select a classroom',
                          ),
                          items: items,
                          onChanged: (val) => setState(() => _selectedGrade = val),
                        ),
                        // Show custom text field when user picks "Custom grade..."
                        if (_selectedGrade == _customKey) ...[
                          const Gap(AbmTokens.s12),
                          TextField(
                            controller: _customGradeCtrl,
                            autofocus: true,
                            style: AbmType.body,
                            decoration: _abmFieldDecoration(
                              label: 'Enter grade name',
                              hint: 'e.g., Grade 2A, Hifz 1',
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              const Gap(AbmTokens.s16),
              Text('Fee Breakdown (SAR)', style: AbmType.section),
              const Gap(AbmTokens.s4),
              Text(
                'Set “Billed in” months for term/one-off fees. Leave it on Every month for recurring fees — those are automatically skipped during vacation months.',
                style: AbmType.secondary,
              ),
              const Gap(AbmTokens.s12),
              // Admission is one-time (charged once per student, ever) — no month picker.
              _feeField(controller: _admissionFeeCtrl, label: 'Admission Fee (SAR)'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _monthlyFeeCtrl, label: 'Monthly Tuition Fee (SAR)', monthKey: 'monthly'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _sportsFeeCtrl, label: 'Sports Fee (SAR)', monthKey: 'sports'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _artsFeeCtrl, label: 'Arts Fee (SAR)', monthKey: 'arts'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _exam1FeeCtrl, label: 'Exam-1 Fee (SAR)', monthKey: 'exam1'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _exam2FeeCtrl, label: 'Exam-2 Fee (SAR)', monthKey: 'exam2'),
              const Gap(AbmTokens.s12),
              _feeField(controller: _tourFeeCtrl, label: 'Tour Fee (SAR)', monthKey: 'tour'),
            ],
          ),
        ),
      ),
      actions: [
        AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(context)),
        AbmButton(
          label: _isSubmitting ? 'Saving…' : (_isEdit ? 'Update' : 'Save'),
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
    );
  }

  // A fee amount field with an optional "Billed in <months>" selector beneath it.
  Widget _feeField({
    required TextEditingController controller,
    required String label,
    String? monthKey,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          style: AbmType.body,
          decoration: _abmFieldDecoration(label: label, hint: '0'),
          keyboardType: TextInputType.number,
        ),
        if (monthKey != null)
          AbmPressable(
            onTap: () => _openMonthPicker(monthKey, label),
            borderRadius: AbmTokens.br8,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4, horizontal: 2),
              child: Row(
                children: [
                  const Icon(LucideIcons.calendarDays, size: 14, color: AbmTokens.muted),
                  const Gap(AbmTokens.s4),
                  Text('Billed in: ', style: AbmType.secondary),
                  Expanded(
                    child: Text(
                      _monthsSummary(_months[monthKey]!),
                      style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 14, color: AbmTokens.muted),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _monthsSummary(List<int> months) {
    if (months.isEmpty) return 'Every month';
    final sorted = [...months]..sort();
    return sorted.map((m) => _monthAbbr[m - 1]).join(', ');
  }

  Future<void> _openMonthPicker(String key, String label) async {
    final temp = List<int>.of(_months[key]!);
    final result = await showDialog<List<int>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: AbmTokens.canvas,
          shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
          title: Text('Billed months — $label', style: AbmType.section),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  temp.isEmpty
                      ? 'Currently billed every month (skipped during vacation).'
                      : 'Billed only in the selected months.',
                  style: AbmType.secondary,
                ),
                const Gap(AbmTokens.s12),
                Wrap(
                  spacing: AbmTokens.s8,
                  runSpacing: AbmTokens.s8,
                  children: List.generate(12, (i) {
                    final m = i + 1;
                    return AbmChip(
                      label: _monthAbbr[i],
                      selected: temp.contains(m),
                      onTap: () => setLocal(() {
                        if (temp.contains(m)) {
                          temp.remove(m);
                        } else {
                          temp.add(m);
                        }
                      }),
                    );
                  }),
                ),
              ],
            ),
          ),
          actions: [
            AbmButton(label: 'Every month', kind: AbmButtonKind.text, onPressed: () => setLocal(temp.clear)),
            AbmButton(label: 'Cancel', kind: AbmButtonKind.text, onPressed: () => Navigator.pop(ctx)),
            AbmButton(label: 'Done', onPressed: () => Navigator.pop(ctx, temp)),
          ],
        ),
      ),
    );
    if (result != null) {
      setState(() => _months[key] = result..sort());
    }
  }

  Future<void> _submit() async {
    final grade = _effectiveGrade;

    final admissionFee = double.tryParse(_admissionFeeCtrl.text.trim()) ?? 0;
    final monthlyFee = double.tryParse(_monthlyFeeCtrl.text.trim()) ?? 0;
    final sportsFee = double.tryParse(_sportsFeeCtrl.text.trim()) ?? 0;
    final artsFee = double.tryParse(_artsFeeCtrl.text.trim()) ?? 0;
    final exam1Fee = double.tryParse(_exam1FeeCtrl.text.trim()) ?? 0;
    final exam2Fee = double.tryParse(_exam2FeeCtrl.text.trim()) ?? 0;
    final tourFee = double.tryParse(_tourFeeCtrl.text.trim()) ?? 0;

    final hasAnyFee = admissionFee > 0 || monthlyFee > 0 || sportsFee > 0 || artsFee > 0 || exam1Fee > 0 || exam2Fee > 0 || tourFee > 0;

    if (grade.isEmpty || !hasAnyFee) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid grade and at least one fee amount')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final lineItems = <AccountLineItem>[];
    // Admission is one-time (charged once per student, ever) — no month billing.
    // Only Monthly Tuition auto-bills. Admission / exam / arts / sports / tour are
    // OPTIONAL — kept here for their amount, but added per student at collection
    // time (tap-to-add), never forced onto the monthly bill.
    if (admissionFee > 0) lineItems.add(AccountLineItem(title: 'Admission Fee', amount: admissionFee, optional: true));
    if (monthlyFee > 0) lineItems.add(AccountLineItem(title: 'Monthly Tuition Fee', amount: monthlyFee, months: _months['monthly']!));
    if (sportsFee > 0) lineItems.add(AccountLineItem(title: 'Sports Fee', amount: sportsFee, months: _months['sports']!, optional: true));
    if (artsFee > 0) lineItems.add(AccountLineItem(title: 'Arts Fee', amount: artsFee, months: _months['arts']!, optional: true));
    if (exam1Fee > 0) lineItems.add(AccountLineItem(title: 'Exam-1 Fee', amount: exam1Fee, months: _months['exam1']!, optional: true));
    if (exam2Fee > 0) lineItems.add(AccountLineItem(title: 'Exam-2 Fee', amount: exam2Fee, months: _months['exam2']!, optional: true));
    if (tourFee > 0) lineItems.add(AccountLineItem(title: 'Tour Fee', amount: tourFee, months: _months['tour']!, optional: true));

    final totalAmount = lineItems.fold(0.0, (sum, item) => sum + item.amount);

    try {
      final model = FeeStructureModel(
        id: widget.existing?.id ?? '',
        instituteId: widget.existing?.instituteId ?? ref.read(selectedInstituteProvider).id,
        grade: grade,
        totalAmount: totalAmount,
        lineItems: lineItems,
      );

      if (_isEdit) {
        await ref.read(feeStructureControllerProvider.notifier).updateStructure(model);
      } else {
        await ref.read(feeStructureControllerProvider.notifier).create(model);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}

// ─── Fee Tracking + Holiday Months dialog (institute-wide) ───────────────────

class _FeeTrackingDialog extends ConsumerStatefulWidget {
  const _FeeTrackingDialog({required this.instituteId});
  final String instituteId;
  @override
  ConsumerState<_FeeTrackingDialog> createState() => _FeeTrackingDialogState();
}

class _FeeTrackingDialogState extends ConsumerState<_FeeTrackingDialog> {
  DateTime? _startMonth;
  final List<VacationPeriod> _vacationPeriods = [];
  bool _loading = true, _saving = false;
  String? _error;

  // Automatic sibling / multi-child discount config.
  bool _siblingEnabled = false;
  final _siblingFromChildCtrl = TextEditingController(text: '3');
  final _siblingAmountCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _siblingFromChildCtrl.dispose();
    _siblingAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final cfg = await ref.read(accountRepositoryProvider).getInstituteFeeConfig(widget.instituteId);
      if (mounted) {
        setState(() {
          _startMonth = cfg.feesStartMonth;
          _vacationPeriods
            ..clear()
            ..addAll(cfg.vacationPeriods);
          _siblingEnabled = cfg.siblingDiscountEnabled;
          _siblingFromChildCtrl.text = cfg.siblingDiscountFromChild.toString();
          _siblingAmountCtrl.text = cfg.siblingDiscountAmount == 0 ? '' : cfg.siblingDiscountAmount.toStringAsFixed(0);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<DateTime?> _pickMonth(DateTime initial) => showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
        helpText: 'Pick any day in the month',
      );

  Future<DateTimeRange?> _pickDateRange() => showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
        helpText: 'Select holiday period',
      );

  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    try {
      await ref.read(accountRepositoryProvider).setInstituteFeeConfig(
            widget.instituteId,
            feesStartMonth: _startMonth,
            waivedMonths: [], // Kept empty as we moved to vacationPeriods
            vacationPeriods: _vacationPeriods,
            siblingDiscountEnabled: _siblingEnabled,
            siblingDiscountFromChild: int.tryParse(_siblingFromChildCtrl.text.trim()) ?? 3,
            siblingDiscountAmount: double.tryParse(_siblingAmountCtrl.text.trim()) ?? 0,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() { _saving = false; _error = friendlyErrorMessage(e); });
    }
  }

  // Grey grouped-panel surface; brand-tinted when [highlight].
  BoxDecoration _sectionBox({bool highlight = false}) => BoxDecoration(
        color: highlight ? AbmTokens.brandSoft : AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: highlight ? AbmTokens.brand.withValues(alpha: 0.35) : AbmTokens.hairline),
      );

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobile;
    final dialogWidth = isMobile ? MediaQuery.sizeOf(context).width * 0.95 : 540.0;
    final maxDialogHeight = MediaQuery.sizeOf(context).height * 0.85;

    return Dialog(
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      clipBehavior: Clip.antiAlias,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? AbmTokens.s12 : AbmTokens.s24,
        vertical: AbmTokens.s24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: maxDialogHeight,
        ),
        child: _loading
            ? const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator(color: AbmTokens.brand)),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Dialog Header ──────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s16, AbmTokens.s12, AbmTokens.s16),
                    decoration: const BoxDecoration(
                      color: AbmTokens.fill,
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
                          child: const Icon(LucideIcons.slidersHorizontal, color: AbmTokens.brand, size: 20),
                        ),
                        const Gap(AbmTokens.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Fee Rules & Sibling Discount', style: AbmType.section),
                              const Gap(2),
                              Text('Tracking timeline, holidays & multi-child discounts', style: AbmType.secondary),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.x, size: 20, color: AbmTokens.muted),
                          onPressed: () => Navigator.pop(context),
                          tooltip: 'Close',
                        ),
                      ],
                    ),
                  ),

                  // ── Scrollable Body ─────────────────────────────────────────
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(AbmTokens.s16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _startMonthSection(),
                          const Gap(AbmTokens.s16),
                          _holidaySection(),
                          const Gap(AbmTokens.s16),
                          _siblingSection(),
                          if (_error != null) ...[
                            const Gap(AbmTokens.s12),
                            _errorBox(_error!),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // ── Dialog Footer Actions ──────────────────────────────────
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
                    decoration: const BoxDecoration(
                      color: AbmTokens.canvas,
                      border: AbmTokens.hairTop,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AbmButton(
                          label: 'Cancel',
                          kind: AbmButtonKind.text,
                          onPressed: _saving ? null : () => Navigator.pop(context),
                        ),
                        const Gap(AbmTokens.s8),
                        AbmButton(
                          label: _saving ? 'Saving…' : 'Save Settings',
                          icon: _saving ? null : LucideIcons.check,
                          onPressed: _saving ? null : _save,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // 1. Fee Dues Start Month
  Widget _startMonthSection() {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: _sectionBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.calendarCheck, size: 18, color: AbmTokens.brand),
              const Gap(AbmTokens.s8),
              Text('Track Fee Dues From', style: AbmType.name),
            ],
          ),
          const Gap(AbmTokens.s4),
          Text(
            'Dues and arrears are only calculated from this month onward.',
            style: AbmType.secondary,
          ),
          const Gap(AbmTokens.s12),
          AbmPressable(
            onTap: () async {
              final d = await _pickMonth(_startMonth ?? DateTime.now());
              if (d != null) setState(() => _startMonth = DateTime(d.year, d.month, 1));
            },
            borderRadius: AbmTokens.br8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s4),
                    decoration: const BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: AbmTokens.br8,
                    ),
                    child: const Icon(LucideIcons.calendar, size: 16, color: AbmTokens.brand),
                  ),
                  const Gap(AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _startMonth != null
                              ? DateFormat('MMMM yyyy').format(_startMonth!)
                              : 'Current Month (Default)',
                          style: AbmType.name,
                        ),
                        Text(
                          _startMonth != null ? 'Custom start period' : 'Auto tracking from current month',
                          style: AbmType.tiny,
                        ),
                      ],
                    ),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 16, color: AbmTokens.muted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Madrasa Holiday Periods (Fee Waiver)
  Widget _holidaySection() {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: _sectionBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.calendarOff, size: 18, color: AbmTokens.brand),
              const Gap(AbmTokens.s8),
              Expanded(
                child: Text(
                  'Madrasa Holiday Periods',
                  style: AbmType.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_vacationPeriods.isNotEmpty) ...[
                const Gap(AbmTokens.s8),
                AbmStatusPill(
                  label: '${_vacationPeriods.length} ${_vacationPeriods.length == 1 ? 'period' : 'periods'}',
                  color: AbmTokens.brand,
                ),
              ],
            ],
          ),
          const Gap(AbmTokens.s4),
          Text(
            'Madrasa closure periods where recurring monthly tuition fees are automatically waived.',
            style: AbmType.secondary,
          ),
          const Gap(AbmTokens.s12),
          if (_vacationPeriods.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: AbmTokens.s16, horizontal: AbmTokens.s12),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Center(
                child: Text(
                  'No holiday periods set. Regular fees apply every month.',
                  style: AbmType.secondary,
                ),
              ),
            )
          else
            Column(
              children: _vacationPeriods.map((vp) {
                final days = vp.to.difference(vp.from).inDays + 1;
                return Container(
                  margin: const EdgeInsets.only(bottom: AbmTokens.s8),
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                  decoration: BoxDecoration(
                    color: AbmTokens.canvas,
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: AbmTokens.hairline),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.calendarDays, size: 16, color: AbmTokens.brand),
                      const Gap(AbmTokens.s8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${DateFormat('MMM d, yyyy').format(vp.from)}  –  ${DateFormat('MMM d, yyyy').format(vp.to)}',
                              style: AbmType.name,
                            ),
                            Text('$days days fee waived', style: AbmType.tiny),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 16, color: AbmTokens.danger),
                        onPressed: () => setState(() => _vacationPeriods.remove(vp)),
                        tooltip: 'Delete holiday period',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          const Gap(AbmTokens.s8),
          AbmButton(
            label: 'Add Holiday Period',
            kind: AbmButtonKind.secondary,
            icon: LucideIcons.plus,
            onPressed: () async {
              final range = await _pickDateRange();
              if (range != null) {
                setState(() => _vacationPeriods.add(VacationPeriod(
                      name: 'Vacation',
                      from: range.start,
                      to: range.end,
                    )));
              }
            },
          ),
        ],
      ),
    );
  }

  // 3. Automatic Sibling Discount
  Widget _siblingSection() {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: _sectionBox(highlight: _siblingEnabled),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.users,
                size: 18,
                color: _siblingEnabled ? AbmTokens.brand : AbmTokens.muted,
              ),
              const Gap(AbmTokens.s8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Automatic Sibling Discount', style: AbmType.name),
                    const Gap(2),
                    Text(
                      'Auto-reduce tuition for a family\'s Nth child onward. (A student\'s manual discount always overrides this).',
                      style: AbmType.secondary,
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: _siblingEnabled,
                activeThumbColor: AbmTokens.brand,
                activeTrackColor: AbmTokens.brand.withValues(alpha: 0.35),
                onChanged: (v) => setState(() => _siblingEnabled = v),
              ),
            ],
          ),
          if (_siblingEnabled) ...[
            const Gap(AbmTokens.s12),
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: AbmTokens.canvas,
                borderRadius: AbmTokens.br8,
                border: Border.all(color: AbmTokens.hairline),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.info, size: 14, color: AbmTokens.brand),
                  const Gap(AbmTokens.s8),
                  Expanded(
                    child: Text(
                      'Students sharing the same Parent Iqama are ordered by age. Tuition will be reduced by this amount for the designated child and all younger siblings.',
                      style: AbmType.tiny,
                    ),
                  ),
                ],
              ),
            ),
            const Gap(AbmTokens.s12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('From Child #', style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                      const Gap(AbmTokens.s4),
                      TextField(
                        controller: _siblingFromChildCtrl,
                        keyboardType: TextInputType.number,
                        style: AbmType.body,
                        decoration: _abmFieldDecoration(
                          prefixIcon: LucideIcons.hash,
                          hint: '3',
                          helperText: 'e.g. 3 (3rd child onwards)',
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Discount Amount (SAR)', style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
                      const Gap(AbmTokens.s4),
                      TextField(
                        controller: _siblingAmountCtrl,
                        keyboardType: TextInputType.number,
                        style: AbmType.body,
                        decoration: _abmFieldDecoration(
                          prefixIcon: LucideIcons.banknote,
                          hint: 'e.g. 35',
                          helperText: 'SAR off tuition monthly',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _errorBox(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      decoration: BoxDecoration(
        color: AbmTokens.dangerSoft,
        borderRadius: AbmTokens.br8,
        border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.alertCircle, size: 16, color: AbmTokens.danger),
          const Gap(AbmTokens.s8),
          Expanded(
            child: Text(message, style: AbmType.secondary.copyWith(color: AbmTokens.danger)),
          ),
        ],
      ),
    );
  }
}
