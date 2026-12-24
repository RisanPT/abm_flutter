import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/features/students/domain/student_model.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

class StudentCard extends StatelessWidget {
  final StudentModel student;

  const StudentCard({super.key, required this.student});

  @override
  Widget build(BuildContext context) {
    final shiftColor = (student.shift?.toLowerCase().contains('2') ?? false)
        ? AbmTokens.brand
        : AbmTokens.gold;

    return AbmPressable(
      onTap: () {
        context.pushNamed(
          RouteNames.studentProfile,
          pathParameters: {'id': student.id},
          extra: student,
        );
      },
      borderRadius: AbmTokens.br12,
      semanticLabel: student.fullName,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Row(
          children: [
            Hero(
              tag: 'student_photo_${student.id}',
              child: AbmAvatar(name: student.fullName, photoUrl: student.photoUrl, radius: 22),
            ),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student.fullName,
                    style: AbmType.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AbmTokens.s4),
                  Row(
                    children: [
                      AbmStatusPill(
                        label: student.classroom.isNotEmpty ? student.classroom : 'No Class',
                        color: AbmTokens.brand,
                      ),
                      const SizedBox(width: AbmTokens.s4),
                      AbmStatusPill(
                        label: student.shift?.isNotEmpty == true ? student.shift! : 'No Shift',
                        color: shiftColor,
                      ),
                      if (student.admissionNumber.isNotEmpty) ...[
                        const SizedBox(width: AbmTokens.s8),
                        Flexible(
                          child: Text(
                            '#${student.admissionNumber}',
                            style: AbmType.tiny,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AbmTokens.s8),
            AbmStatusPill.status(student.isActive ? 'Active' : 'Inactive'),
            const SizedBox(width: AbmTokens.s4),
            const Icon(LucideIcons.chevronRight, color: AbmTokens.muted, size: 18),
          ],
        ),
      ),
    );
  }
}

class StudentSearchField extends StatelessWidget {
  final ValueChanged<String> onChanged;
  const StudentSearchField({super.key, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AbmTokens.fill,
        borderRadius: AbmTokens.br8,
      ),
      child: TextField(
        onChanged: onChanged,
        style: AbmType.body,
        decoration: InputDecoration(
          hintText: 'Search by name or admission number...',
          hintStyle: AbmType.secondary,
          prefixIcon: const Icon(LucideIcons.search, color: AbmTokens.muted, size: 20),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
        ),
      ),
    );
  }
}
