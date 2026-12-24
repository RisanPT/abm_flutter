import 'package:abm_madrasa/core/utils/class_sort.dart';
import 'package:abm_madrasa/features/books/domain/book_model.dart';
import 'package:abm_madrasa/features/books/presentation/book_controller.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

class BookFormDialog extends ConsumerStatefulWidget {
  const BookFormDialog({
    super.key,
    this.initialBook,
    this.defaultClassroomId,
    this.defaultClassName,
  });

  final BookModel? initialBook;
  final String? defaultClassroomId;
  final String? defaultClassName;

  @override
  ConsumerState<BookFormDialog> createState() => _BookFormDialogState();
}

class _BookFormDialogState extends ConsumerState<BookFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _codeController;
  late final TextEditingController _isbnController;
  late final TextEditingController _priceController;
  late final TextEditingController _stockController;
  late final TextEditingController _authorController;
  late final TextEditingController _publisherController;
  late final TextEditingController _editionController;
  late final TextEditingController _descriptionController;

  String? _selectedClassroomId;
  String _selectedGrade = 'All';
  String _selectedSubject = 'General';
  bool _isSaving = false;

  static const List<String> _defaultSubjects = [
    'General',
    'Quran',
    'Tajweed',
    'Hadith',
    'Fiqh',
    'Aqeedah',
    'Seerah',
    'Arabic',
    'Islamic Studies',
    'Urdu',
    'English',
    'Mathematics',
    'Science',
    'Moral Science',
  ];

  @override
  void initState() {
    super.initState();
    final b = widget.initialBook;
    _titleController = TextEditingController(text: b?.title ?? '');
    _codeController = TextEditingController(text: b?.bookCode ?? '');
    _isbnController = TextEditingController(text: b?.isbn ?? '');
    _priceController = TextEditingController(text: b != null ? b.price.toStringAsFixed(2) : '0.00');
    _stockController = TextEditingController(text: b != null ? b.stockQuantity.toString() : '10');
    _authorController = TextEditingController(text: b?.author ?? '');
    _publisherController = TextEditingController(text: b?.publisher ?? '');
    _editionController = TextEditingController(text: b?.edition ?? '');
    _descriptionController = TextEditingController(text: b?.description ?? '');

    _selectedClassroomId = b?.classroomId ?? widget.defaultClassroomId;
    _selectedGrade = b?.grade ?? widget.defaultClassName ?? 'All';

    if (b != null && b.subject.isNotEmpty) {
      _selectedSubject = b.subject;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _codeController.dispose();
    _isbnController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _authorController.dispose();
    _publisherController.dispose();
    _editionController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;
    final stock = int.tryParse(_stockController.text.trim()) ?? 0;

    final data = {
      'title': _titleController.text.trim(),
      'bookCode': _codeController.text.trim(),
      'isbn': _isbnController.text.trim(),
      'subject': _selectedSubject,
      'classroomId': _selectedClassroomId,
      'grade': _selectedGrade,
      'price': price,
      'stockQuantity': stock,
      'author': _authorController.text.trim(),
      'publisher': _publisherController.text.trim(),
      'edition': _editionController.text.trim(),
      'description': _descriptionController.text.trim(),
    };

    final isEdit = widget.initialBook != null;
    final success = isEdit
        ? await ref.read(bookControllerProvider.notifier).updateBook(widget.initialBook!.id, data)
        : await ref.read(bookControllerProvider.notifier).addBook(data);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEdit ? 'Book updated successfully' : 'Book added successfully'),
          backgroundColor: AbmTokens.success,
        ),
      );
    } else {
      final err = ref.read(bookControllerProvider).errorMessage ?? 'Operation failed';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AbmTokens.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialBook != null;

    final classroomsAsync = ref.watch(classroomControllerProvider);
    final List<ClassroomModel> classrooms = classroomsAsync.value ?? [];
    final sortedClassrooms = sortByClassName<ClassroomModel>(classrooms, (c) => c.name);

    // Build subject choices incorporating subjects configured for this classroom
    final Set<String> subjectSet = {..._defaultSubjects};
    if (_selectedClassroomId != null) {
      final matchedClass = classrooms.where((c) => c.id == _selectedClassroomId).firstOrNull;
      if (matchedClass != null) {
        subjectSet.addAll(matchedClass.subjects);
      }
    }
    final List<String> availableSubjects = subjectSet.toList();
    if (!availableSubjects.contains(_selectedSubject)) {
      availableSubjects.add(_selectedSubject);
    }

    return Dialog(
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(AbmTokens.s24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AbmTokens.s8),
                      decoration: const BoxDecoration(
                        color: AbmTokens.brandSoft,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Icon(
                        isEdit ? LucideIcons.edit3 : LucideIcons.bookPlus,
                        color: AbmTokens.brand,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(isEdit ? 'Edit Book Record' : 'Add Book to Class Curriculum', style: AbmType.section),
                          const SizedBox(height: 2),
                          Text(
                            'Link book directly with madrasa classes, set price and manage stock',
                            style: AbmType.secondary,
                          ),
                        ],
                      ),
                    ),
                    AbmIconButton(
                      icon: LucideIcons.x,
                      tooltip: 'Close',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: AbmTokens.s16),
                const AbmHairline(),
                const SizedBox(height: AbmTokens.s16),

                // Form Scrollable Body
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Title
                        TextFormField(
                          controller: _titleController,
                          style: AbmType.body,
                          decoration: _dec(
                            label: 'Book Title *',
                            hint: 'e.g. Noorani Qaida, Fiqh Al-Muyassar Part 1',
                            icon: LucideIcons.book,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter book title' : null,
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Class / Grade Linkage & Code
                        Row(
                          children: [
                            // Class Linkage Dropdown
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<String>(
                                initialValue: _selectedGrade,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'Linked Class *',
                                  icon: LucideIcons.graduationCap,
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: 'All',
                                    child: Text('All Classes (General / Library)'),
                                  ),
                                  ...sortedClassrooms.map((c) => DropdownMenuItem(
                                        value: c.name,
                                        child: Text('${c.name} (${c.shift})'),
                                      )),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() {
                                      _selectedGrade = v;
                                      if (v == 'All') {
                                        _selectedClassroomId = null;
                                      } else {
                                        final matched = sortedClassrooms.where((c) => c.name == v).firstOrNull;
                                        _selectedClassroomId = matched?.id;
                                        if (matched != null && matched.subjects.isNotEmpty) {
                                          if (!matched.subjects.contains(_selectedSubject)) {
                                            _selectedSubject = matched.subjects.first;
                                          }
                                        }
                                      }
                                    });
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s12),
                            // Book Code
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: _codeController,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'Book Code / SKU',
                                  hint: 'e.g. BK-101',
                                  icon: LucideIcons.tag,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Subject & ISBN
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('subject_${_selectedGrade}_$_selectedSubject'),
                                initialValue: _selectedSubject,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'Subject / Category',
                                  icon: LucideIcons.folder,
                                ),
                                items: availableSubjects
                                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) setState(() => _selectedSubject = v);
                                },
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s12),
                            Expanded(
                              child: TextFormField(
                                controller: _isbnController,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'ISBN / Barcode',
                                  hint: 'Optional ISBN',
                                  icon: LucideIcons.hash,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Price & Stock
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _priceController,
                                style: AbmType.body,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                                ],
                                decoration: _dec(
                                  label: 'Price (SAR) *',
                                  hint: '0.00',
                                  icon: LucideIcons.tag,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Price is required';
                                  final num = double.tryParse(v.trim());
                                  if (num == null || num < 0) return 'Invalid price';
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s12),
                            Expanded(
                              child: TextFormField(
                                controller: _stockController,
                                style: AbmType.body,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: _dec(
                                  label: 'Stock Quantity *',
                                  hint: 'e.g. 50',
                                  icon: LucideIcons.boxes,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Stock is required';
                                  final num = int.tryParse(v.trim());
                                  if (num == null || num < 0) return 'Invalid quantity';
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Author & Publisher
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _authorController,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'Author / Compiler',
                                  hint: 'e.g. Sheikh Noor',
                                  icon: LucideIcons.user,
                                ),
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s12),
                            Expanded(
                              child: TextFormField(
                                controller: _publisherController,
                                style: AbmType.body,
                                decoration: _dec(
                                  label: 'Publisher',
                                  hint: 'e.g. Darul Kutub',
                                  icon: LucideIcons.building2,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Edition
                        TextFormField(
                          controller: _editionController,
                          style: AbmType.body,
                          decoration: _dec(
                            label: 'Edition / Year',
                            hint: 'e.g. 3rd Edition, 2024',
                            icon: LucideIcons.bookmark,
                          ),
                        ),
                        const SizedBox(height: AbmTokens.s12),

                        // Description
                        TextFormField(
                          controller: _descriptionController,
                          style: AbmType.body,
                          maxLines: 3,
                          decoration: _dec(
                            label: 'Description / Notes',
                            hint: 'Curriculum syllabus details or usage guide',
                            icon: LucideIcons.fileText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: AbmTokens.s16),
                const AbmHairline(),
                const SizedBox(height: AbmTokens.s16),

                // Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AbmButton(
                      label: 'Cancel',
                      kind: AbmButtonKind.secondary,
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: AbmTokens.s12),
                    AbmButton(
                      label: _isSaving ? 'Saving…' : (isEdit ? 'Save Changes' : 'Link Book to Class'),
                      icon: _isSaving ? null : LucideIcons.check,
                      onPressed: _isSaving ? null : _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _dec({required String label, String? hint, IconData? icon}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon != null ? Icon(icon, size: 18, color: AbmTokens.muted) : null,
        filled: true,
        fillColor: AbmTokens.fill,
        labelStyle: AbmType.secondary,
        floatingLabelStyle: AbmType.secondary.copyWith(color: AbmTokens.brand),
        hintStyle: AbmType.secondary,
        border: OutlineInputBorder(
            borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        enabledBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
        focusedBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.brand)),
        errorBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.danger)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.danger)),
        errorStyle: AbmType.tiny.copyWith(color: AbmTokens.danger),
        contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
      );
}
