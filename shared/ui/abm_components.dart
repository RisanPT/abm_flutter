import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Shared redesign components. Token-pure: no raw colours, font sizes or radii —
/// everything comes from [AbmTokens] / [AbmType].

// ─────────────────────────────────────────────────────────────────────────────
// Pressable — 0.97 press-scale, respects reduce-motion. Base for tappable things.
// ─────────────────────────────────────────────────────────────────────────────
class AbmPressable extends StatefulWidget {
  const AbmPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.semanticLabel,
    this.haptic = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final String? semanticLabel;
  final bool haptic;

  @override
  State<AbmPressable> createState() => _AbmPressableState();
}

class _AbmPressableState extends State<AbmPressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final scale = (_down && !reduceMotion) ? 0.97 : 1.0;
    Widget child = AnimatedScale(
      scale: scale,
      duration: AbmTokens.fast,
      curve: AbmTokens.ease,
      child: widget.child,
    );
    if (widget.onTap == null && widget.onLongPress == null) {
      child = child;
    } else {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        child: child,
      );
    }
    if (widget.semanticLabel != null) {
      child = Semantics(button: true, label: widget.semanticLabel, child: child);
    }
    return child;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Avatar — circular image or initials, optional gold ring for "needs attention".
// ─────────────────────────────────────────────────────────────────────────────
class AbmAvatar extends StatelessWidget {
  const AbmAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.radius = 20,
    this.ring = false,
    this.tint,
  });

  final String name;
  final String? photoUrl;
  final double radius;
  final bool ring;
  final Color? tint;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = tint ?? AbmTokens.brand;
    final hasPhoto = photoUrl != null && photoUrl!.trim().isNotEmpty;
    Widget inner = hasPhoto
        ? ClipOval(
            child: Image.network(
              photoUrl!,
              width: radius * 2,
              height: radius * 2,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _initialsCircle(c),
              loadingBuilder: (ctx, child, progress) =>
                  progress == null ? child : _initialsCircle(c),
            ),
          )
        : _initialsCircle(c);

    if (ring) {
      inner = Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          border: Border.fromBorderSide(BorderSide(color: AbmTokens.gold, width: 2)),
        ),
        child: inner,
      );
    }
    return inner;
  }

  Widget _initialsCircle(Color c) => Container(
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Text(
          _initials,
          style: AbmType.name.copyWith(color: c, fontSize: radius * 0.72),
        ),
      );
}

/// Horizontal scroller of avatars with a caption under each — the Home "avatar
/// row" (children / today's classes / action items).
class AbmAvatarRowItem {
  const AbmAvatarRowItem({
    required this.name,
    required this.caption,
    this.photoUrl,
    this.ring = false,
    this.onTap,
  });
  final String name;
  final String caption;
  final String? photoUrl;
  final bool ring;
  final VoidCallback? onTap;
}

class AbmAvatarRow extends StatelessWidget {
  const AbmAvatarRow({super.key, required this.items, this.radius = 28});
  final List<AbmAvatarRowItem> items;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: radius * 2 + 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: AbmTokens.screenPad,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AbmTokens.s16),
        itemBuilder: (context, i) {
          final it = items[i];
          return AbmPressable(
            onTap: it.onTap,
            semanticLabel: '${it.name}, ${it.caption}',
            child: SizedBox(
              width: radius * 2 + 8,
              child: Column(
                children: [
                  AbmAvatar(name: it.name, photoUrl: it.photoUrl, radius: radius, ring: it.ring),
                  const SizedBox(height: AbmTokens.s4),
                  Text(
                    it.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AbmType.tiny,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Buttons
// ─────────────────────────────────────────────────────────────────────────────
enum AbmButtonKind { primary, secondary, text }

class AbmButton extends StatelessWidget {
  const AbmButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AbmButtonKind.primary,
    this.icon,
    this.expand = false,
    this.danger = false,
    this.fill,
  });

  final String label;
  final VoidCallback? onPressed;
  final AbmButtonKind kind;
  final IconData? icon;
  final bool expand;
  final bool danger;

  /// Optional custom background for a platform action button (e.g. the WhatsApp
  /// brand green). This is a deliberate, owner-approved exception to the
  /// token-only colour rule — a purity sweep should leave callers that set it
  /// alone. White foreground is used so a mid-tone brand colour stays legible.
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final accent = danger ? AbmTokens.danger : AbmTokens.brand;
    final isPrimary = kind == AbmButtonKind.primary;
    final bg = fill ?? (isPrimary ? accent : (kind == AbmButtonKind.secondary ? AbmTokens.canvas : Colors.transparent));
    final fg = fill != null ? AbmTokens.onBrand : (isPrimary ? AbmTokens.onBrand : accent);
    final border = (fill == null && kind == AbmButtonKind.secondary) ? Border.all(color: AbmTokens.hairline) : null;
    final disabled = onPressed == null;

    Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: AbmTokens.s8)],
        Flexible(
          child: Text(
            label,
            style: AbmType.name.copyWith(color: fg),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: AbmPressable(
        onTap: onPressed,
        haptic: true,
        semanticLabel: label,
        borderRadius: AbmTokens.br8,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, borderRadius: AbmTokens.br8, border: border),
          child: content,
        ),
      ),
    );
  }
}

/// A circular icon button for top bars (≤2 per bar). 48px target.
class AbmIconButton extends StatelessWidget {
  const AbmIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.badge = false,
    this.color,
  });
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool badge;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: AbmPressable(
        onTap: onTap,
        semanticLabel: tooltip,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 24, color: color ?? AbmTokens.ink),
              if (badge)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AbmTokens.gold, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Chips
// ─────────────────────────────────────────────────────────────────────────────
class AbmChip extends StatelessWidget {
  const AbmChip({super.key, required this.label, this.selected = false, this.onTap});
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brand : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AbmType.tiny.copyWith(
            color: selected ? AbmTokens.onBrand : AbmTokens.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A single horizontally-scrolling row of filter chips.
class AbmFilterChips extends StatelessWidget {
  const AbmFilterChips({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });
  final List<String> labels;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: AbmTokens.screenPad,
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: AbmTokens.s8),
        itemBuilder: (context, i) => AbmChip(
          label: labels[i],
          selected: labels[i] == selected,
          onTap: () => onSelected(labels[i]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section header
// ─────────────────────────────────────────────────────────────────────────────
class AbmSectionHeader extends StatelessWidget {
  const AbmSectionHeader({super.key, required this.title, this.actionLabel, this.onAction});
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s24, AbmTokens.s16, AbmTokens.s12),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AbmType.section)),
          if (actionLabel != null && onAction != null)
            AbmPressable(
              onTap: onAction,
              semanticLabel: actionLabel,
              child: Text(actionLabel!, style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
  }
}

/// A full-width 1px hairline, with optional horizontal inset.
class AbmHairline extends StatelessWidget {
  const AbmHairline({super.key, this.indent = 0});
  final double indent;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: EdgeInsets.only(left: indent), child: const Divider(height: 1, thickness: 1, color: AbmTokens.hairline));
}

// ─────────────────────────────────────────────────────────────────────────────
// List row — flat, hairline-separated (the default for lists)
// ─────────────────────────────────────────────────────────────────────────────
class AbmListRow extends StatelessWidget {
  const AbmListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      semanticLabel: onTap != null ? title : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: AbmTokens.rowMin),
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: AbmTokens.s12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: AbmType.secondary, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: AbmTokens.s12), trailing!],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Status pill — semantic colour from a free-text status
// ─────────────────────────────────────────────────────────────────────────────
class AbmStatusPill extends StatelessWidget {
  const AbmStatusPill({super.key, required this.label, required this.color, this.icon});
  final String label;
  final Color color;
  final IconData? icon;

  factory AbmStatusPill.status(String status, {IconData? icon}) {
    final s = status.trim().toLowerCase();
    Color c;
    if (['present', 'paid', 'active', 'completed', 'approved', 'done', 'cleared'].contains(s)) {
      c = AbmTokens.success;
    } else if (['late', 'partial', 'partially paid', 'pending', 'due soon'].contains(s)) {
      c = AbmTokens.warning;
    } else if (['absent', 'due', 'overdue', 'unpaid', 'failed', 'rejected'].contains(s)) {
      c = AbmTokens.danger;
    } else if (['inactive', 'cancelled', 'canceled', 'waived', 'holiday', 'leave'].contains(s)) {
      c = AbmTokens.muted;
    } else {
      c = AbmTokens.brand;
    }
    final label = status.isEmpty ? '—' : status[0].toUpperCase() + status.substring(1);
    return AbmStatusPill(label: label, color: c, icon: icon);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.brFull),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: AbmTokens.s4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stats — number + label (no icon square, no shadow); row for profile/dashboard
// ─────────────────────────────────────────────────────────────────────────────
class AbmStat {
  const AbmStat({required this.value, required this.label, this.color, this.onTap});
  final String value;
  final String label;
  final Color? color;
  final VoidCallback? onTap;
}

/// A single big stat (value over label), left-aligned.
class AbmStatTile extends StatelessWidget {
  const AbmStatTile({super.key, required this.stat});
  final AbmStat stat;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            stat.value,
            style: AbmType.stat.copyWith(color: stat.color ?? AbmTokens.ink),
            maxLines: 1,
          ),
        ),
        const SizedBox(height: 2),
        Text(stat.label, style: AbmType.secondary, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    );
    return AbmPressable(onTap: stat.onTap, semanticLabel: stat.onTap != null ? '${stat.label}: ${stat.value}' : null, child: body);
  }
}

/// A row of stats separated by thin vertical hairlines (3 for profile, 4 for
/// the dashboard number row). Wraps/scrolls safely; no boxes.
class AbmStatRow extends StatelessWidget {
  const AbmStatRow({super.key, required this.stats});
  final List<AbmStat> stats;

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final useTwoCol = stats.length > 2 && constraints.maxWidth < 540;
        if (!useTwoCol) {
          final children = <Widget>[];
          for (var i = 0; i < stats.length; i++) {
            children.add(Expanded(child: AbmStatTile(stat: stats[i])));
            if (i != stats.length - 1) {
              children.add(Container(width: 1, height: 36, color: AbmTokens.hairline, margin: const EdgeInsets.symmetric(horizontal: AbmTokens.s12)));
            }
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.center, children: children);
        }

        final rows = <Widget>[];
        for (var i = 0; i < stats.length; i += 2) {
          final hasSecond = i + 1 < stats.length;
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: AbmStatTile(stat: stats[i])),
                if (hasSecond) ...[
                  Container(width: 1, height: 36, color: AbmTokens.hairline, margin: const EdgeInsets.symmetric(horizontal: AbmTokens.s12)),
                  Expanded(child: AbmStatTile(stat: stats[i + 1])),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          );
          if (i + 2 < stats.length) rows.add(const SizedBox(height: AbmTokens.s12));
        }
        return Column(mainAxisSize: MainAxisSize.min, children: rows);
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Profile header — big avatar, name, subtitle, 3 stats, two buttons
// ─────────────────────────────────────────────────────────────────────────────
class AbmProfileHeader extends StatelessWidget {
  const AbmProfileHeader({
    super.key,
    required this.name,
    required this.subtitle,
    required this.stats,
    this.photoUrl,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.statusChild,
  });

  final String name;
  final String subtitle;
  final List<AbmStat> stats;
  final String? photoUrl;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final Widget? statusChild;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s16),
      child: Column(
        children: [
          AbmAvatar(name: name, photoUrl: photoUrl, radius: 44),
          const SizedBox(height: AbmTokens.s12),
          Text(name, style: AbmType.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(subtitle, style: AbmType.secondary, textAlign: TextAlign.center),
          if (statusChild != null) ...[const SizedBox(height: AbmTokens.s12), statusChild!],
          const SizedBox(height: AbmTokens.s24),
          AbmStatRow(stats: stats),
          if (primaryLabel != null || secondaryLabel != null) ...[
            const SizedBox(height: AbmTokens.s24),
            LayoutBuilder(
              builder: (context, constraints) {
                final stack = constraints.maxWidth < 340 && primaryLabel != null && secondaryLabel != null;
                if (stack) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AbmButton(label: primaryLabel!, onPressed: onPrimary, expand: true),
                      const SizedBox(height: AbmTokens.s8),
                      AbmButton(label: secondaryLabel!, onPressed: onSecondary, kind: AbmButtonKind.secondary, expand: true),
                    ],
                  );
                }
                return Row(
                  children: [
                    if (primaryLabel != null)
                      Expanded(child: AbmButton(label: primaryLabel!, onPressed: onPrimary, expand: true)),
                    if (primaryLabel != null && secondaryLabel != null) const SizedBox(width: AbmTokens.s12),
                    if (secondaryLabel != null)
                      Expanded(child: AbmButton(label: secondaryLabel!, onPressed: onSecondary, kind: AbmButtonKind.secondary, expand: true)),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Update item — notice/event feed row. No likes/comments/shares/counts.
// ─────────────────────────────────────────────────────────────────────────────
class AbmUpdateItem extends StatefulWidget {
  const AbmUpdateItem({
    super.key,
    required this.author,
    required this.time,
    required this.body,
    this.title,
    this.photoUrl,
    this.imageUrl,
    this.important = false,
    this.unread = false,
    this.onTap,
  });

  final String author;
  final String time;
  final String body;
  final String? title;
  final String? photoUrl;
  final String? imageUrl;
  final bool important;
  final bool unread;
  final VoidCallback? onTap;

  @override
  State<AbmUpdateItem> createState() => _AbmUpdateItemState();
}

class _AbmUpdateItemState extends State<AbmUpdateItem> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final showMore = widget.body.length > 120 && !_expanded;
    return AbmPressable(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AbmAvatar(name: widget.author, photoUrl: widget.photoUrl, radius: 20),
            const SizedBox(width: AbmTokens.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(widget.author, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Text(widget.time, style: AbmType.tiny),
                      if (widget.unread) ...[
                        const SizedBox(width: AbmTokens.s8),
                        Container(width: 8, height: 8, decoration: const BoxDecoration(color: AbmTokens.gold, shape: BoxShape.circle)),
                      ],
                    ],
                  ),
                  if (widget.title != null && widget.title!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(widget.title!, style: AbmType.name.copyWith(fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    widget.body,
                    style: AbmType.body.copyWith(color: AbmTokens.ink.withValues(alpha: 0.85)),
                    maxLines: _expanded ? null : 3,
                    overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  ),
                  if (showMore)
                    AbmPressable(
                      onTap: () => setState(() => _expanded = true),
                      semanticLabel: 'Show more',
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('more', style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  if (widget.imageUrl != null && widget.imageUrl!.isNotEmpty) ...[
                    const SizedBox(height: AbmTokens.s8),
                    ClipRRect(
                      borderRadius: AbmTokens.br8,
                      child: Image.network(widget.imageUrl!, height: 150, width: double.infinity, fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    ),
                  ],
                  if (widget.important) ...[
                    const SizedBox(height: AbmTokens.s8),
                    const AbmStatusPill(label: 'Important', color: AbmTokens.warning, icon: LucideIcons.alertTriangle),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Skeleton (shimmer) — matches real layout instead of a bare spinner
// ─────────────────────────────────────────────────────────────────────────────
class AbmSkeleton extends StatefulWidget {
  const AbmSkeleton({super.key, this.width = double.infinity, this.height = 14, this.radius = AbmTokens.r8, this.circle = false});
  final double width;
  final double height;
  final double radius;
  final bool circle;

  @override
  State<AbmSkeleton> createState() => _AbmSkeletonState();
}

class _AbmSkeletonState extends State<AbmSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = reduceMotion ? 0.5 : _c.value;
        final color = Color.lerp(AbmTokens.fill, const Color(0xFFE9ECEA), t)!;
        return Container(
          width: widget.width,
          height: widget.circle ? widget.width : widget.height,
          decoration: BoxDecoration(
            color: color,
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

/// A skeleton that looks like a list of [AbmListRow]s.
class AbmListSkeleton extends StatelessWidget {
  const AbmListSkeleton({super.key, this.rows = 6});
  final int rows;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(rows, (_) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
            child: Row(
              children: [
                const AbmSkeleton(width: 40, circle: true),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      AbmSkeleton(width: 160, height: 13),
                      SizedBox(height: 8),
                      AbmSkeleton(width: 100, height: 11),
                    ],
                  ),
                ),
                const AbmSkeleton(width: 48, height: 20),
              ],
            ),
          )),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty / error states
// ─────────────────────────────────────────────────────────────────────────────
class AbmEmpty extends StatelessWidget {
  const AbmEmpty({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction});
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AbmTokens.s32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: AbmTokens.muted.withValues(alpha: 0.5)),
            const SizedBox(height: AbmTokens.s16),
            Text(title, textAlign: TextAlign.center, style: AbmType.section),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: AbmTokens.s8),
              Text(message!, textAlign: TextAlign.center, style: AbmType.secondary),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AbmTokens.s24),
              AbmButton(label: actionLabel!, onPressed: onAction, icon: LucideIcons.plus),
            ],
          ],
        ),
      ),
    );
  }
}

class AbmError extends StatelessWidget {
  const AbmError({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AbmTokens.s32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.alertCircle, size: 44, color: AbmTokens.danger.withValues(alpha: 0.8)),
            const SizedBox(height: AbmTokens.s12),
            Text(message, textAlign: TextAlign.center, style: AbmType.secondary),
            if (onRetry != null) ...[
              const SizedBox(height: AbmTokens.s16),
              AbmButton(label: 'Retry', onPressed: onRetry, kind: AbmButtonKind.secondary, icon: LucideIcons.refreshCw),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Bottom sheet helper (mobile) — rounded top, grab handle, token-styled.
// ─────────────────────────────────────────────────────────────────────────────
Future<T?> showAbmSheet<T>(BuildContext context, {required Widget child, String? title}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: AbmTokens.canvas,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AbmTokens.r20)),
    ),
    builder: (ctx) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AbmTokens.s12),
              Container(width: 36, height: 4, decoration: BoxDecoration(color: AbmTokens.hairline, borderRadius: BorderRadius.circular(2))),
              if (title != null) ...[
                const SizedBox(height: AbmTokens.s12),
                Padding(
                  padding: AbmTokens.screenPad,
                  child: Text(
                    title,
                    style: AbmType.section,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              const SizedBox(height: AbmTokens.s8),
              Flexible(child: child),
              const SizedBox(height: AbmTokens.s16),
            ],
          ),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Data table (web) — sticky header, 44px rows, right-aligned numbers, hover
// ─────────────────────────────────────────────────────────────────────────────
class AbmColumn {
  const AbmColumn(this.label, {this.numeric = false, this.flex = 1});
  final String label;
  final bool numeric;
  final int flex;
}

class AbmDataTable extends StatelessWidget {
  const AbmDataTable({super.key, required this.columns, required this.rows, this.onRowTap});
  final List<AbmColumn> columns;

  /// Each row: a list of cell widgets, same length as [columns].
  final List<List<Widget>> rows;
  final void Function(int index)? onRowTap;

  @override
  Widget build(BuildContext context) {
    final table = Container(
      decoration: BoxDecoration(border: AbmTokens.hairAll, borderRadius: AbmTokens.br12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Sticky header
          Container(
            color: AbmTokens.fill,
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
            child: Row(
              children: [
                for (final col in columns)
                  Expanded(
                    flex: col.flex,
                    child: Text(
                      col.label,
                      textAlign: col.numeric ? TextAlign.right : TextAlign.left,
                      style: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++) _Row(columns: columns, cells: rows[i], onTap: onRowTap == null ? null : () => onRowTap!(i), last: i == rows.length - 1),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = columns.length * 105.0;
        if (constraints.maxWidth >= minWidth) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: minWidth, child: table),
        );
      },
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({required this.columns, required this.cells, required this.onTap, required this.last});
  final List<AbmColumn> columns;
  final List<Widget> cells;
  final VoidCallback? onTap;
  final bool last;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AbmTokens.tableRow),
          decoration: BoxDecoration(
            color: _hover ? AbmTokens.fill.withValues(alpha: 0.6) : AbmTokens.canvas,
            border: widget.last ? null : AbmTokens.hairBottom,
          ),
          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s8),
          child: Row(
            children: [
              for (var j = 0; j < widget.columns.length; j++)
                Expanded(
                  flex: widget.columns[j].flex,
                  child: Align(
                    alignment: widget.columns[j].numeric ? Alignment.centerRight : Alignment.centerLeft,
                    child: j < widget.cells.length ? widget.cells[j] : const SizedBox.shrink(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Relative, calm date text: "Today, 8:30 AM" / "Yesterday" / "Mon" / "3 Sep".
String abmRelativeTime(DateTime? dt) {
  if (dt == null) return '';
  final now = DateTime.now();
  final d = DateTime(dt.year, dt.month, dt.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  final h = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
  final m = dt.minute.toString().padLeft(2, '0');
  final ap = dt.hour >= 12 ? 'PM' : 'AM';
  final time = '$h:$m $ap';
  if (diff == 0) return 'Today, $time';
  if (diff == 1) return 'Yesterday, $time';
  if (diff < 7) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[dt.weekday - 1];
  }
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${dt.day} ${months[dt.month - 1]}';
}
