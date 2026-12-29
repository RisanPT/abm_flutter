import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

// ─── Available Grades ───────────────────────────────────────────────────────────

const _grades = ['Grade 1', 'Grade 2', 'Grade 3', 'Grade 4', 'Grade 5', 'Grade 6', 'Hifz 1', 'Hifz 2'];

// ─── Screen ─────────────────────────────────────────────────────────────────────

class OnlineAdmissionScreen extends ConsumerStatefulWidget {
  const OnlineAdmissionScreen({super.key});

  @override
  ConsumerState<OnlineAdmissionScreen> createState() => _OnlineAdmissionScreenState();
}

class _OnlineAdmissionScreenState extends ConsumerState<OnlineAdmissionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _guardianController = TextEditingController();
  final _contactController = TextEditingController();
  final _addressController = TextEditingController();
  final _passportController = TextEditingController();
  final _iqamaController = TextEditingController();

  DateTime? _dob;
  String _gender = 'Male';
  String _grade = 'Grade 1';
  bool _needsTransport = false;

  bool _isSubmitting = false;
  String? _submittedStudentId;
  bool _showConcessionHint = false;
  int _siblingCount = 0;

  @override
  void dispose() {
    _nameController.dispose();
    _guardianController.dispose();
    _contactController.dispose();
    _addressController.dispose();
    _passportController.dispose();
    _iqamaController.dispose();
    super.dispose();
  }

  Future<void> _checkSiblings(String familyId) async {
    if (familyId.length < 4) {
      setState(() { _showConcessionHint = false; });
      return;
    }
    try {
      final dio = ref.read(dioProvider);
      final response = await dio.get('/students/siblings-count/$familyId');
      final count = (response.data['count'] as int?) ?? 0;
      if (!mounted) return;
      setState(() {
        _siblingCount = count;
        _showConcessionHint = count >= 2;
      });
    } catch (e) {
      // Best-effort — a failure just means no concession hint. Not user-facing.
      debugPrint('siblings-count lookup failed: $e');
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 8),
      firstDate: DateTime(now.year - 20),
      lastDate: DateTime(now.year - 3),
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_dob == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select Date of Birth')));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final dio = ref.read(dioProvider);
      final response = await dio.post('/students/public-admission', data: {
        'fullName': _nameController.text.trim(),
        'dateOfBirth': _dob!.toIso8601String(),
        'gender': _gender,
        'grade': _grade,
        'guardianName': _guardianController.text.trim(),
        'parentContact': _contactController.text.trim(),
        'address': _addressController.text.trim(),
        'parentPassportId': _passportController.text.trim(),
        'parentIqamaId': _iqamaController.text.trim(),
        'needsTransportation': _needsTransport,
        'isActive': true,
        'evaluationStatus': 'Pending',
      });

      final id = response.data['studentId'] as String? ?? '';
      if (!mounted) return;
      setState(() => _submittedStudentId = id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Submission failed. ${friendlyErrorMessage(e)}'), backgroundColor: AbmTokens.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_submittedStudentId != null) {
      return _SuccessScreen(studentId: _submittedStudentId!);
    }

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(
        title: 'Online Admission',
        subtitle: 'Anas Bin Malik Madrasa • Registration Form',
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              AbmTokens.s16, AbmTokens.s16, AbmTokens.s16, AbmTokens.s32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AbmTokens.contentForm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FormSection(
                      title: 'Student Information',
                      icon: LucideIcons.user,
                      children: [
                        _label('Full Name *'),
                        TextFormField(
                          controller: _nameController,
                          decoration: _dec('Enter student full name'),
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final dobCol = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Date of Birth *'),
                                GestureDetector(
                                  onTap: _pickDob,
                                  child: AbsorbPointer(
                                    child: TextFormField(
                                      decoration: _dec(
                                        'Select date',
                                        suffixIcon: const Icon(LucideIcons.calendar,
                                            size: 18, color: AbmTokens.muted),
                                      ),
                                      controller: TextEditingController(
                                        text: _dob != null ? '${_dob!.day}/${_dob!.month}/${_dob!.year}' : '',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                            final genderCol = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Gender *'),
                                DropdownButtonFormField<String>(
                                  initialValue: _gender,
                                  isExpanded: true,
                                  decoration: _dec('Select'),
                                  items: ['Male', 'Female']
                                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _gender = v!),
                                ),
                              ],
                            );
                            if (constraints.maxWidth < 400) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  dobCol,
                                  const SizedBox(height: AbmTokens.s16),
                                  genderCol,
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: dobCol),
                                const SizedBox(width: AbmTokens.s16),
                                Expanded(child: genderCol),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        _label('Apply for Grade *'),
                        DropdownButtonFormField<String>(
                          initialValue: _grade,
                          isExpanded: true,
                          decoration: _dec('Select grade'),
                          items: _grades.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                          onChanged: (v) => setState(() => _grade = v!),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s24),
                    _FormSection(
                      title: 'Guardian & Contact',
                      icon: LucideIcons.users,
                      children: [
                        _label('Guardian Name *'),
                        TextFormField(
                          controller: _guardianController,
                          decoration: _dec('Father / Mother / Guardian'),
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        _label('Contact Number *'),
                        TextFormField(
                          controller: _contactController,
                          decoration: _dec('+966 5X XXX XXXX'),
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        _label('Residential Address'),
                        TextFormField(
                          controller: _addressController,
                          decoration: _dec('Street, City, Country'),
                          textCapitalization: TextCapitalization.words,
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s24),
                    _FormSection(
                      title: 'Parent Identification',
                      icon: LucideIcons.fileText,
                      children: [
                        _label('Parent Passport ID'),
                        TextFormField(
                          controller: _passportController,
                          decoration: _dec('Used for family concession detection'),
                          onChanged: (v) => _checkSiblings(v),
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Center(child: Text('OR', style: AbmType.secondary)),
                        const SizedBox(height: AbmTokens.s8),
                        _label('Parent Iqama ID'),
                        TextFormField(
                          controller: _iqamaController,
                          decoration: _dec('Saudi Iqama Number'),
                          onChanged: (v) => _checkSiblings(v),
                        ),
                        if (_showConcessionHint) ...[
                          const SizedBox(height: AbmTokens.s12),
                          Container(
                            padding: const EdgeInsets.all(AbmTokens.s12),
                            decoration: BoxDecoration(
                              color: AbmTokens.successSoft,
                              borderRadius: AbmTokens.br12,
                              border: Border.all(color: AbmTokens.success.withValues(alpha: 0.25)),
                            ),
                            child: Row(
                              children: [
                                const Icon(LucideIcons.badgeCheck, color: AbmTokens.success, size: 20),
                                const SizedBox(width: AbmTokens.s12),
                                Expanded(
                                  child: Text(
                                    'Family fee concession will be applied — $_siblingCount sibling(s) already enrolled.',
                                    style: AbmType.secondary.copyWith(
                                        color: AbmTokens.success, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s24),
                    _FormSection(
                      title: 'Transportation',
                      icon: LucideIcons.bus,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _needsTransport,
                          activeThumbColor: AbmTokens.brand,
                          onChanged: (v) => setState(() => _needsTransport = v),
                          title: Text('Opt-in for School Transportation', style: AbmType.name),
                          subtitle: Text('Transportation fee will be added to monthly dues',
                              style: AbmType.secondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s32),
                    AbmButton(
                      label: _isSubmitting ? 'Submitting…' : 'Submit Application',
                      icon: _isSubmitting ? null : LucideIcons.send,
                      expand: true,
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                    const SizedBox(height: AbmTokens.s24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(bottom: AbmTokens.s8),
        child: Text(s, style: AbmType.name),
      );

  InputDecoration _dec(String hint, {Widget? suffixIcon}) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: AbmTokens.fill,
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.brand)),
        errorBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.danger)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8,
            borderSide: const BorderSide(color: AbmTokens.danger)),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      );
}

class _FormSection extends StatelessWidget {
  const _FormSection({required this.title, required this.icon, required this.children});
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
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
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: const BoxDecoration(
                  color: AbmTokens.brandSoft,
                  borderRadius: AbmTokens.br8,
                ),
                child: Icon(icon, color: AbmTokens.brand, size: 20),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text(title, style: AbmType.section),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),
          ...children,
        ],
      ),
    );
  }
}

class _SuccessScreen extends StatelessWidget {
  const _SuccessScreen({required this.studentId});
  final String studentId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Padding(
              padding: const EdgeInsets.all(AbmTokens.s32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: const BoxDecoration(color: AbmTokens.successSoft, shape: BoxShape.circle),
                    child: const Icon(LucideIcons.checkCircle, color: AbmTokens.success, size: 56),
                  ),
                  const SizedBox(height: AbmTokens.s24),
                  Text('Application Submitted!', style: AbmType.title, textAlign: TextAlign.center),
                  const SizedBox(height: AbmTokens.s12),
                  Text(
                    'Your application has been received. The administration will review and contact you shortly.',
                    style: AbmType.secondary,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AbmTokens.s24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AbmTokens.s24),
                    decoration: BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: AbmTokens.br12,
                      border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      children: [
                        Text('Your Student ID', style: AbmType.secondary),
                        const SizedBox(height: AbmTokens.s8),
                        Text(studentId,
                            style: AbmType.stat.copyWith(color: AbmTokens.brand, letterSpacing: 3),
                            textAlign: TextAlign.center),
                        const SizedBox(height: AbmTokens.s4),
                        Text('Save this ID to track your child\'s progress',
                            style: AbmType.tiny, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                  const SizedBox(height: AbmTokens.s24),
                  AbmButton(
                    label: 'Track Student Progress',
                    icon: LucideIcons.search,
                    onPressed: () => context.go(RouteNames.parentPortal),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
