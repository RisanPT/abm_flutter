import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

class PhotoPickerCard extends StatelessWidget {
  const PhotoPickerCard({
    super.key,
    required this.imageBytes,
    required this.photoUrl,
    required this.studentName,
    required this.onPick,
  });

  final Uint8List? imageBytes;
  final String? photoUrl;
  final String studentName;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    ImageProvider? provider;
    if (imageBytes != null) {
      provider = MemoryImage(imageBytes!);
    } else if (photoUrl != null && photoUrl!.isNotEmpty) {
      provider = NetworkImage(photoUrl!);
    }

    final avatar = provider != null
        ? ClipOval(
            child: Image(image: provider, width: 80, height: 80, fit: BoxFit.cover),
          )
        : Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AbmTokens.brand.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Text(
              (studentName.isEmpty ? 'S' : studentName[0]).toUpperCase(),
              style: AbmType.title.copyWith(color: AbmTokens.brand),
            ),
          );

    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Upload student photo', style: AbmType.name),
        const SizedBox(height: AbmTokens.s4),
        Text(
          'Images will be uploaded to Cloudinary and stored in the student record.',
          style: AbmType.secondary,
        ),
      ],
    );

    final pickButton = AbmButton(
      label: 'Choose Image',
      icon: LucideIcons.upload,
      kind: AbmButtonKind.secondary,
      onPressed: onPick,
    );

    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: context.isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    avatar,
                    const SizedBox(width: AbmTokens.s16),
                    Expanded(child: caption),
                  ],
                ),
                const SizedBox(height: AbmTokens.s16),
                pickButton,
              ],
            )
          : Row(
              children: [
                avatar,
                const SizedBox(width: AbmTokens.s16),
                Expanded(child: caption),
                const SizedBox(width: AbmTokens.s16),
                pickButton,
              ],
            ),
    );
  }
}

class FormSectionTitle extends StatelessWidget {
  final String title;

  const FormSectionTitle({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(title, style: AbmType.title);
  }
}

class SectionHeader extends StatelessWidget {
  final String title;

  const SectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(title, style: AbmType.section);
  }
}
