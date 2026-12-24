import 'package:abm_madrasa/core/router/route_names.dart';
import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/notifications/data/notification_repository.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// The one inbox screen used by every role. Token-based, so it renders correctly
/// both when pushed from the student portal and when opened inside the admin shell.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static const _manageRoles = {
    AppRoles.itAdmin,
    AppRoles.headMaster,
    AppRoles.principal,
    AppRoles.superAdmin,
    AppRoles.staff,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(myNotificationsProvider);
    final role = ref.watch(authControllerProvider).value?.role ?? '';
    final canManage = _manageRoles.contains(role);

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Inbox',
        subtitle: 'Notices, circulars and reminders',
        showBack: true,
        actions: [
          AbmIconButton(
            icon: LucideIcons.refreshCw,
            tooltip: 'Refresh',
            onTap: () => ref.invalidate(myNotificationsProvider),
          ),
          feedAsync.maybeWhen(
            data: (f) => f.unreadCount > 0
                ? AbmIconButton(
                    icon: LucideIcons.checkCheck,
                    tooltip: 'Mark all read',
                    onTap: () async {
                      await ref.read(notificationRepositoryProvider).markAllRead();
                      ref.invalidate(myNotificationsProvider);
                    },
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AbmTokens.brand,
        onRefresh: () async => ref.invalidate(myNotificationsProvider),
        child: feedAsync.when(
          loading: () => const AbmListSkeleton(rows: 7),
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              const SizedBox(height: 80),
              AbmError(
                message: friendlyErrorMessage(e),
                onRetry: () => ref.invalidate(myNotificationsProvider),
              ),
            ],
          ),
          data: (feed) => feed.items.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 100),
                    AbmEmpty(
                      icon: LucideIcons.bellOff,
                      title: 'No notifications',
                      message: 'You’re all caught up.',
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  itemCount: feed.items.length,
                  itemBuilder: (_, i) => _NotificationTile(
                    item: feed.items[i],
                    onTap: () => _markRead(ref, feed.items[i]),
                  ),
                ),
        ),
      ),
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              backgroundColor: AbmTokens.brand,
              foregroundColor: AbmTokens.onBrand,
              icon: const Icon(LucideIcons.plus),
              label: const Text('Compose'),
              onPressed: () => context.push(RouteNames.notificationsCompose),
            )
          : (role == AppRoles.teacher
              ? FloatingActionButton.extended(
                  backgroundColor: AbmTokens.brand,
                  foregroundColor: AbmTokens.onBrand,
                  icon: const Icon(LucideIcons.send),
                  label: const Text('Message Head Master'),
                  onPressed: () => _messageOffice(context, ref),
                )
              : null),
    );
  }

  /// Teacher → Head Master / office admin message.
  Future<void> _messageOffice(BuildContext context, WidgetRef ref) async {
    final titleC = TextEditingController();
    final bodyC = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Message Head Master'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This message will be delivered directly to the Head Master.',
              style: AbmType.secondary,
            ),
            const SizedBox(height: AbmTokens.s12),
            TextField(
              controller: titleC,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Subject'),
            ),
            const SizedBox(height: AbmTokens.s8),
            TextField(
              controller: bodyC,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send')),
        ],
      ),
    );
    if (send == true) {
      final title = titleC.text.trim();
      if (title.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a subject.')));
        }
      } else {
        try {
          await ref.read(notificationRepositoryProvider).messageAdmin(title: title, body: bodyC.text.trim());
          ref.invalidate(myNotificationsProvider);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Message sent to the office'), backgroundColor: AbmTokens.success),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
          }
        }
      }
    }
    titleC.dispose();
    bodyC.dispose();
  }

  Future<void> _markRead(WidgetRef ref, NotificationItem item) async {
    if (item.read) return;
    await ref.read(notificationRepositoryProvider).markRead(item.id);
    ref.invalidate(myNotificationsProvider);
  }
}

/// Icon + token tint for a notification type.
({IconData icon, Color color}) notificationVisual(String type) {
  switch (type) {
    case 'Event':
      return (icon: LucideIcons.calendarDays, color: AbmTokens.gold);
    case 'FeeDue':
      return (icon: LucideIcons.wallet, color: AbmTokens.danger);
    case 'Holiday':
      return (icon: LucideIcons.palmtree, color: AbmTokens.success);
    case 'Message':
      return (icon: LucideIcons.messageSquare, color: AbmTokens.brand);
    case 'DirectMessage':
      return (icon: LucideIcons.mail, color: AbmTokens.gold);
    case 'BugReport':
      return (icon: LucideIcons.bug, color: AbmTokens.danger);
    case 'Announcement':
    case 'General':
    default:
      return (icon: LucideIcons.megaphone, color: AbmTokens.brand);
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});
  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = notificationVisual(item.type);
    final unread = !item.read;

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s12),
      decoration: BoxDecoration(
        color: unread ? v.color.withValues(alpha: 0.06) : AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(
            color: unread ? v.color.withValues(alpha: 0.35) : AbmTokens.hairline),
      ),
      child: AbmPressable(
        onTap: onTap,
        borderRadius: AbmTokens.br12,
        semanticLabel: item.title,
        child: Padding(
          padding: const EdgeInsets.all(AbmTokens.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: v.color.withValues(alpha: 0.12),
                    borderRadius: AbmTokens.br8),
                child: Icon(v.icon, size: 19, color: v.color),
              ),
              const SizedBox(width: AbmTokens.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: unread
                                ? AbmType.name
                                : AbmType.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: AbmTokens.s8),
                          Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  color: v.color, shape: BoxShape.circle)),
                        ],
                      ],
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: AbmTokens.s4),
                      Text(
                        item.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AbmType.secondary,
                      ),
                    ],
                    if (item.hasImage) ...[
                      const SizedBox(height: AbmTokens.s8),
                      GestureDetector(
                        onTap: () => _showFullImage(context, item.imageUrl),
                        child: ClipRRect(
                          borderRadius: AbmTokens.br8,
                          child: Image.network(
                            item.imageUrl,
                            height: 130,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            loadingBuilder: (c, child, progress) => progress == null
                                ? child
                                : Container(
                                    height: 130,
                                    alignment: Alignment.center,
                                    color: AbmTokens.fill,
                                    child: const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                            errorBuilder: (c, e, s) => Container(
                              height: 130,
                              alignment: Alignment.center,
                              color: AbmTokens.fill,
                              child: const Icon(LucideIcons.imageOff,
                                  color: AbmTokens.muted),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AbmTokens.s8),
                    Wrap(
                      spacing: AbmTokens.s8,
                      runSpacing: AbmTokens.s4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.isDirectMessage)
                          _tag('Direct message', AbmTokens.gold),
                        if (item.isImportant)
                          _tag('Important', AbmTokens.danger),
                        Text(
                          [
                            if (item.postedByName.isNotEmpty)
                              'From ${item.postedByName}',
                            if (item.createdAt != null)
                              DateFormat('dd MMM · h:mm a')
                                  .format(item.createdAt!.toLocal()),
                          ].join('  ·  '),
                          style: AbmType.tiny,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AbmTokens.s8, vertical: 2),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: AbmTokens.brFull),
        child: Text(label,
            style: AbmType.tiny
                .copyWith(color: color, fontWeight: FontWeight.w700)),
      );
}

/// Full-screen, pinch-to-zoom viewer for a notification's attached image.
void _showFullImage(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(AbmTokens.s12),
      child: Stack(
        children: [
          InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (c, e, s) => const Icon(LucideIcons.imageOff,
                    color: Colors.white, size: 48),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: const Icon(LucideIcons.x, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ),
        ],
      ),
    ),
  );
}
