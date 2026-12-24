import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

class ClassroomSubjectsDialog extends ConsumerStatefulWidget {
  const ClassroomSubjectsDialog({super.key, required this.classroom});
  final ClassroomModel classroom;

  @override
  ConsumerState<ClassroomSubjectsDialog> createState() => _ClassroomSubjectsDialogState();
}

class _ClassroomSubjectsDialogState extends ConsumerState<ClassroomSubjectsDialog> {
  final List<TextEditingController> _controllers = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    for (final s in widget.classroom.subjects) {
      _controllers.add(TextEditingController(text: s));
    }
    // Always show at least one empty row to type into.
    if (_controllers.isEmpty) _controllers.add(TextEditingController());
  }

  void _addRow() => setState(() => _controllers.add(TextEditingController()));

  void _removeRow(int index) {
    setState(() {
      _controllers.removeAt(index).dispose();
      if (_controllers.isEmpty) _controllers.add(TextEditingController());
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final subjects = _controllers
          .map((c) => c.text.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      await ref
          .read(classroomControllerProvider.notifier)
          .updateSubjects(widget.classroom.id, subjects);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Subjects updated successfully')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyErrorMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(AbmTokens.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Define Subjects', style: AbmType.section),
                        const SizedBox(height: AbmTokens.s4),
                        Text(
                          'Class: ${widget.classroom.name}',
                          style: AbmType.secondary,
                        ),
                      ],
                    ),
                  ),
                  AbmIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              const AbmHairline(),
              const SizedBox(height: AbmTokens.s16),
              Text(
                'Add as many subjects as the class needs. These will be available in the timetable grid.',
                style: AbmType.secondary,
              ),
              const SizedBox(height: AbmTokens.s16),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _controllers.length,
                  itemBuilder: (context, index) {
                    final isOnlyRow = _controllers.length == 1;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AbmTokens.s12),
                      child: Row(
                        children: [
                          Expanded(
                            child: ABMTextField(
                              label: 'Subject ${index + 1}',
                              hint: 'e.g. Arabic, Fiqh...',
                              controller: _controllers[index],
                            ),
                          ),
                          AbmIconButton(
                            icon: LucideIcons.trash2,
                            tooltip: 'Remove',
                            color: isOnlyRow
                                ? AbmTokens.muted.withValues(alpha: 0.4)
                                : AbmTokens.muted,
                            onTap: isOnlyRow ? () {} : () => _removeRow(index),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AbmTokens.s8),
              Align(
                alignment: Alignment.centerLeft,
                child: AbmButton(
                  label: 'Add subject',
                  icon: LucideIcons.plus,
                  kind: AbmButtonKind.text,
                  onPressed: _addRow,
                ),
              ),
              const SizedBox(height: AbmTokens.s16),
              const AbmHairline(),
              const SizedBox(height: AbmTokens.s16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AbmButton(
                    label: 'Cancel',
                    kind: AbmButtonKind.text,
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  AbmButton(
                    label: _isSaving ? 'Saving…' : 'Save Subjects',
                    onPressed: _isSaving ? null : _save,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
