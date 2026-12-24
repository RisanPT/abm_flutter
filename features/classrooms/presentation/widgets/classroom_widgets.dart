import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

class ClassroomCard extends StatelessWidget {
  final String title;
  final int studentCount;
  final int booksCount;
  final double booksTotalValue;
  final String? shift;
  final String classTeacherName;
  final bool internalMarksEnabled;
  final VoidCallback onViewStudents;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onManageSubjects;
  final VoidCallback? onManageTimetable;
  final VoidCallback? onViewBooks;

  const ClassroomCard({
    super.key,
    required this.title,
    required this.studentCount,
    this.booksCount = 0,
    this.booksTotalValue = 0.0,
    this.shift,
    this.classTeacherName = '',
    this.internalMarksEnabled = true,
    required this.onViewStudents,
    this.onEdit,
    this.onDelete,
    this.onManageSubjects,
    this.onManageTimetable,
    this.onViewBooks,
  });

  @override
  Widget build(BuildContext context) {
    final hasMenu = onEdit != null || onDelete != null || onManageSubjects != null || onManageTimetable != null || onViewBooks != null;
    // Colour-code by shift so sections group visually at a glance.
    final accent = (shift == 'Shift-2') ? AbmTokens.gold : AbmTokens.brand;

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: BorderRadius.circular(AbmTokens.r20),
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onViewStudents,
          borderRadius: BorderRadius.circular(AbmTokens.r20),
          child: Padding(
            padding: const EdgeInsets.all(AbmTokens.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1 — icon + name + menu (name ellipsizes; menu is the only
                    // fixed trailing item so the row never overflows).
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: AbmTokens.br12,
                          ),
                          child: Icon(LucideIcons.layers, color: accent, size: 21),
                        ),
                        const SizedBox(width: AbmTokens.s12),
                        Expanded(
                          child: Text(
                            title,
                            style: AbmType.section,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasMenu)
                          SizedBox(
                            height: 30,
                            width: 26,
                            child: PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                              shape: RoundedRectangleBorder(borderRadius: AbmTokens.br12),
                              itemBuilder: (context) => [
                                if (onViewBooks != null)
                                  const PopupMenuItem(value: 'books', child: _MenuRow(icon: LucideIcons.book, label: 'Curriculum Books')),
                                if (onEdit != null)
                                  const PopupMenuItem(value: 'edit', child: _MenuRow(icon: LucideIcons.pencil, label: 'Edit (name · teacher · marks)')),
                                if (onManageSubjects != null)
                                  const PopupMenuItem(value: 'subjects', child: _MenuRow(icon: LucideIcons.bookOpen, label: 'Define Subjects')),
                                if (onManageTimetable != null)
                                  const PopupMenuItem(value: 'timetable', child: _MenuRow(icon: LucideIcons.calendarDays, label: 'Manage Timetable')),
                                if (onDelete != null)
                                  const PopupMenuItem(value: 'delete', child: _MenuRow(icon: LucideIcons.trash2, label: 'Delete', danger: true)),
                              ],
                              onSelected: (val) {
                                if (val == 'books') onViewBooks?.call();
                                if (val == 'edit') onEdit?.call();
                                if (val == 'subjects') onManageSubjects?.call();
                                if (val == 'timetable') onManageTimetable?.call();
                                if (val == 'delete') onDelete?.call();
                              },
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s12),
                    // Row 2 — student count (fills the slack) + shift pill on the right.
                    Row(
                      children: [
                        const Icon(LucideIcons.users, size: 14, color: AbmTokens.muted),
                        const SizedBox(width: AbmTokens.s4),
                        Expanded(
                          child: Text(
                            studentCount == 1 ? '1 student' : '$studentCount students',
                            style: AbmType.secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (shift != null && shift!.isNotEmpty) ...[
                          const SizedBox(width: AbmTokens.s8),
                          AbmStatusPill(label: shift!, color: accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: AbmTokens.s8),
                    // Row 3 — class teacher (a "missed field" admins can spot and
                    // fill) + an "External only" marker when this class has internal
                    // marks turned off.
                    Row(
                      children: [
                        Expanded(
                          child: classTeacherName.trim().isNotEmpty
                              ? Row(
                                  children: [
                                    const Icon(LucideIcons.userCheck, size: 14, color: AbmTokens.muted),
                                    const SizedBox(width: AbmTokens.s4),
                                    Expanded(
                                      child: Text(
                                        classTeacherName.trim(),
                                        style: AbmType.secondary,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                )
                              : InkWell(
                                  onTap: onEdit,
                                  borderRadius: AbmTokens.br8,
                                  child: Row(
                                    children: [
                                      const Icon(LucideIcons.userPlus, size: 14, color: AbmTokens.warning),
                                      const SizedBox(width: AbmTokens.s4),
                                      Flexible(
                                        child: Text(
                                          onEdit != null ? 'Assign class teacher' : 'No class teacher',
                                          style: AbmType.secondary.copyWith(
                                            color: AbmTokens.warning,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        if (!internalMarksEnabled) ...[
                          const SizedBox(width: AbmTokens.s8),
                          const AbmStatusPill(label: 'External only', color: AbmTokens.muted),
                        ],
                      ],
                    ),
                    if (booksCount > 0) ...[
                      const SizedBox(height: AbmTokens.s8),
                      InkWell(
                        onTap: onViewBooks,
                        borderRadius: AbmTokens.br8,
                        child: Row(
                          children: [
                            const Icon(LucideIcons.book, size: 13, color: AbmTokens.brand),
                            const SizedBox(width: AbmTokens.s4),
                            Text(
                              '$booksCount Books (${sar(booksTotalValue)})',
                              style: AbmType.secondary.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                // Bottom: view students action.
                Material(
                  color: accent.withValues(alpha: 0.08),
                  borderRadius: AbmTokens.br12,
                  child: InkWell(
                    onTap: onViewStudents,
                    borderRadius: AbmTokens.br12,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AbmTokens.s12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('View Students', style: AbmType.name.copyWith(color: accent)),
                          const SizedBox(width: AbmTokens.s4),
                          Icon(LucideIcons.arrowRight, size: 16, color: accent),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, this.danger = false});
  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AbmTokens.danger : AbmTokens.ink;
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: AbmTokens.s8),
        Text(label, style: AbmType.body.copyWith(color: color)),
      ],
    );
  }
}
