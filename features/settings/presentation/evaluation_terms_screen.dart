import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/features/timetable/data/planner_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

const List<String> kDefaultEvaluationTerms = ['Exam-1', 'Exam-2', 'Term-1', 'Term-2'];

/// The institute's evaluation terms (progress-report term options). Falls back to
/// the defaults on any error so the progress-report screen always has options.
final evaluationTermsProvider =
    FutureProvider.autoDispose.family<List<String>, String>((ref, instituteId) async {
  try {
    final terms = await ref.read(plannerRepositoryProvider).getEvaluationTerms(instituteId);
    return terms.isNotEmpty ? terms : kDefaultEvaluationTerms;
  } catch (_) {
    return kDefaultEvaluationTerms;
  }
});

/// Admin / principal screen to add, rename, reorder and delete the evaluation
/// terms offered when uploading a student's progress report.
class EvaluationTermsScreen extends ConsumerStatefulWidget {
  const EvaluationTermsScreen({super.key});

  @override
  ConsumerState<EvaluationTermsScreen> createState() => _EvaluationTermsScreenState();
}

class _EvaluationTermsScreenState extends ConsumerState<EvaluationTermsScreen> {
  final _addController = TextEditingController();
  List<String> _terms = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final list = await ref.read(plannerRepositoryProvider).getEvaluationTerms(id);
      if (mounted) {
        setState(() {
          _terms = list.isNotEmpty ? List<String>.from(list) : List<String>.from(kDefaultEvaluationTerms);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = friendlyErrorMessage(e); });
    }
  }

  bool _exists(String name, {int? ignoreIndex}) {
    final k = name.trim().toLowerCase();
    for (var i = 0; i < _terms.length; i++) {
      if (i == ignoreIndex) continue;
      if (_terms[i].toLowerCase() == k) return true;
    }
    return false;
  }

  void _add() {
    final name = _addController.text.trim();
    if (name.isEmpty) return;
    if (_exists(name)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That term already exists.')));
      return;
    }
    setState(() {
      _terms.add(name);
      _addController.clear();
    });
  }

  Future<void> _rename(int index) async {
    final controller = TextEditingController(text: _terms[index]);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename term'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Term name'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.isEmpty) return;
    if (_exists(result, ignoreIndex: index)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That term already exists.')));
      return;
    }
    setState(() => _terms[index] = result);
  }

  Future<void> _save() async {
    if (_terms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add at least one term.')));
      return;
    }
    setState(() => _saving = true);
    try {
      final id = ref.read(selectedInstituteProvider).id;
      final saved = await ref.read(plannerRepositoryProvider).setEvaluationTerms(id, _terms);
      ref.invalidate(evaluationTermsProvider(id));
      if (mounted) {
        setState(() => _terms = saved.isNotEmpty ? saved : _terms);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Evaluation terms saved'), backgroundColor: AbmTokens.success),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: const AbmTopBar(title: 'Evaluation Terms', showBack: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AbmTokens.brand))
          : _error != null
              ? AbmError(
                  message: _error!,
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _load();
                  },
                )
              : ListView(
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  children: [
                    Text(
                      'These are the terms teachers pick when uploading a progress report (e.g. Exam-1, Term-1). '
                      'Add, rename, reorder or remove them, then Save. Existing reports keep their saved term.',
                      style: AbmType.secondary,
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    // Add a new term.
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _addController,
                            textCapitalization: TextCapitalization.words,
                            decoration: InputDecoration(
                              hintText: 'New term name (e.g. Mid-Term)',
                              filled: true,
                              fillColor: AbmTokens.fill,
                              border: OutlineInputBorder(
                                borderRadius: AbmTokens.br12,
                                borderSide: const BorderSide(color: AbmTokens.hairline),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: AbmTokens.br12,
                                borderSide: const BorderSide(color: AbmTokens.hairline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: AbmTokens.br12,
                                borderSide: const BorderSide(color: AbmTokens.brand),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
                            ),
                            onSubmitted: (_) => _add(),
                          ),
                        ),
                        const SizedBox(width: AbmTokens.s12),
                        AbmButton(label: 'Add', icon: LucideIcons.plus, onPressed: _add),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s16),
                    if (_terms.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: AbmTokens.s24),
                        child: AbmEmpty(
                          icon: LucideIcons.listChecks,
                          title: 'No terms yet',
                          message: 'Add one above to get started.',
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: AbmTokens.canvas,
                          borderRadius: AbmTokens.br12,
                          border: Border.all(color: AbmTokens.hairline),
                        ),
                        child: ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
                          itemCount: _terms.length,
                          onReorder: (oldIndex, newIndex) {
                            setState(() {
                              if (newIndex > oldIndex) newIndex -= 1;
                              final item = _terms.removeAt(oldIndex);
                              _terms.insert(newIndex, item);
                            });
                          },
                          itemBuilder: (context, index) {
                            final term = _terms[index];
                            return ListTile(
                              key: ValueKey('$term-$index'),
                              leading: const Icon(LucideIcons.gripVertical, size: 18, color: AbmTokens.muted),
                              title: Text(term, style: AbmType.body),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(LucideIcons.pencil, size: 18, color: AbmTokens.brand),
                                    tooltip: 'Rename',
                                    onPressed: () => _rename(index),
                                  ),
                                  IconButton(
                                    icon: const Icon(LucideIcons.trash2, size: 18, color: AbmTokens.danger),
                                    tooltip: 'Remove',
                                    onPressed: () => setState(() => _terms.removeAt(index)),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: AbmTokens.s24),
                    AbmButton(
                      label: _saving ? 'Saving…' : 'Save',
                      expand: true,
                      onPressed: _saving ? null : _save,
                    ),
                    const SizedBox(height: AbmTokens.s24),
                  ],
                ),
    );
  }
}
