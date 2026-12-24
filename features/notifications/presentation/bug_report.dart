import 'dart:convert';
import 'dart:typed_data';

import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Shows the "Report a Bug" dialog. Any user (teacher / student / principal /
/// staff) can describe an issue and optionally attach a screenshot; it is
/// delivered to the IT Admin only.
Future<void> showBugReportDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _BugReportDialog(),
  );
}

class _BugReportDialog extends ConsumerStatefulWidget {
  const _BugReportDialog();

  @override
  ConsumerState<_BugReportDialog> createState() => _BugReportDialogState();
}

class _BugReportDialogState extends ConsumerState<_BugReportDialog> {
  final _titleC = TextEditingController();
  final _bodyC = TextEditingController();
  final _picker = ImagePicker();

  Uint8List? _imageBytes;
  String _imageName = '';
  bool _sending = false;

  @override
  void dispose() {
    _titleC.dispose();
    _bodyC.dispose();
    super.dispose();
  }

  Future<void> _pickScreenshot() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
        maxWidth: 1400,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _imageName = file.name;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  String _mimeFor(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  Future<void> _send() async {
    final title = _titleC.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please add a short title.')));
      return;
    }
    setState(() => _sending = true);
    try {
      String? screenshot;
      if (_imageBytes != null) {
        screenshot = 'data:${_mimeFor(_imageName)};base64,${base64Encode(_imageBytes!)}';
      }
      await ref.read(notificationRepositoryProvider).reportBug(
            title: title,
            body: _bodyC.text.trim(),
            screenshot: screenshot,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bug report sent to IT. Thank you!'), backgroundColor: AbmTokens.success),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  InputDecoration _fieldDecoration(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AbmTokens.fill,
        labelStyle: AbmType.secondary,
        hintStyle: AbmType.secondary,
        enabledBorder: const OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: BorderSide(color: AbmTokens.hairline),
        ),
        border: const OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: BorderSide(color: AbmTokens.hairline),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AbmTokens.br8,
          borderSide: BorderSide(color: AbmTokens.brand, width: 1.5),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AbmTokens.canvas,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: BoxDecoration(
              color: AbmTokens.danger.withValues(alpha: 0.12),
              borderRadius: AbmTokens.br8,
            ),
            child: const Icon(LucideIcons.bug, color: AbmTokens.danger, size: 20),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(child: Text('Report a Bug', style: AbmType.section)),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Noticed something wrong? Tell the IT team — a screenshot helps them understand it faster.',
                style: AbmType.secondary,
              ),
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: _titleC,
              textCapitalization: TextCapitalization.sentences,
              style: AbmType.body,
              decoration: _fieldDecoration('What happened? (short title)'),
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: _bodyC,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: AbmType.body,
              decoration: _fieldDecoration(
                'Details (optional)',
                hint: 'Which screen, what you tapped, what you expected…',
              ),
            ),
            const SizedBox(height: AbmTokens.s16),
            _buildScreenshotSection(context),
            const SizedBox(height: AbmTokens.s24),
            Row(
              children: [
                AbmButton(
                  label: 'Cancel',
                  kind: AbmButtonKind.text,
                  onPressed: _sending ? null : () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: AbmButton(
                    label: _sending ? 'Sending…' : 'Send',
                    icon: LucideIcons.send,
                    expand: true,
                    onPressed: _sending ? null : _send,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenshotSection(BuildContext context) {
    if (_imageBytes == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: AbmButton(
          label: 'Attach screenshot',
          kind: AbmButtonKind.secondary,
          icon: LucideIcons.imagePlus,
          onPressed: _sending ? null : _pickScreenshot,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: AbmTokens.br8,
          child: Image.memory(
            _imageBytes!,
            height: 130,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: AbmTokens.s8),
        Row(
          children: [
            AbmButton(
              label: 'Change',
              kind: AbmButtonKind.text,
              icon: LucideIcons.refreshCw,
              onPressed: _sending ? null : _pickScreenshot,
            ),
            const SizedBox(width: AbmTokens.s8),
            AbmButton(
              label: 'Remove',
              kind: AbmButtonKind.text,
              danger: true,
              icon: LucideIcons.trash2,
              onPressed: _sending ? null : () => setState(() { _imageBytes = null; _imageName = ''; }),
            ),
          ],
        ),
      ],
    );
  }
}
