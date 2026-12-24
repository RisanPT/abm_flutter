import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:abm_madrasa/features/events/domain/event_model.dart';
import 'package:abm_madrasa/features/events/presentation/event_controller.dart';
import 'package:abm_madrasa/features/auth/presentation/auth_controller.dart';
import 'package:abm_madrasa/features/auth/domain/user_model.dart';

import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cached_network_image/cached_network_image.dart';

class EventListScreen extends ConsumerWidget {
  const EventListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventsAsync = ref.watch(eventControllerProvider);
    final user = ref.watch(authControllerProvider).value;
    final isAdmin = user?.role == AppRoles.itAdmin || user?.role == AppRoles.headMaster || user?.role == AppRoles.principal;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const AbmTopBar(
              title: 'Administration',
              subtitle: 'Upcoming madrasa events & announcements',
            ),
            const AbmHairline(),
            Expanded(
              child: eventsAsync.when(
                data: (events) {
                  if (events.isEmpty) {
                    return const AbmEmpty(
                      icon: LucideIcons.calendar,
                      title: 'No upcoming events.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(AbmTokens.s16),
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final event = events[index];
                      return _EventCard(event: event, isAdmin: isAdmin);
                    },
                  );
                },
                loading: () => const AbmListSkeleton(),
                error: (err, stack) => AbmError(
                  message: friendlyErrorMessage(err),
                  onRetry: () => ref.invalidate(eventControllerProvider),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _showEventDialog(context, ref),
              backgroundColor: AbmTokens.brand,
              foregroundColor: AbmTokens.onBrand,
              icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
              label: Text('Add Event', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
            )
          : null,
    );
  }

  void _showEventDialog(BuildContext context, WidgetRef ref, {EventModel? event}) {
     showDialog(
      context: context,
      builder: (context) => _AddEventDialog(event: event),
    );
  }
}

class _EventCard extends ConsumerWidget {
  final EventModel event;
  final bool isAdmin;
  const _EventCard({required this.event, required this.isAdmin});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageUrls = event.imageUrls ?? [];

    return Container(
      margin: const EdgeInsets.only(bottom: AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AbmTokens.s16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Text(
                    DateFormat('dd MMM yyyy').format(event.date),
                    style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                  ),
                ),
                if (isAdmin)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AbmIconButton(
                        icon: LucideIcons.pencil,
                        tooltip: 'Edit event',
                        onTap: () => _showEditDialog(context, ref),
                      ),
                      AbmIconButton(
                        icon: LucideIcons.trash2,
                        tooltip: 'Delete event',
                        color: AbmTokens.danger,
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await confirmActionDialog(
                            context,
                            title: 'Delete Event',
                            message: 'Delete "${event.title}"? This cannot be undone.',
                            icon: LucideIcons.trash2,
                          );
                          if (!ok) return;
                          try {
                            await ref.read(eventControllerProvider.notifier).deleteEvent(event.id!);
                            messenger.showSnackBar(const SnackBar(content: Text('Event deleted.')));
                          } catch (e) {
                            messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: AbmTokens.s16),
            if (imageUrls.isNotEmpty) ...[
                SizedBox(
                  height: 200,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: imageUrls.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(right: AbmTokens.s12),
                        child: ClipRRect(
                          borderRadius: AbmTokens.br8,
                          child: CachedNetworkImage(
                            imageUrl: imageUrls[index],
                            height: 200,
                            width: 300,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Container(
                              width: 300,
                              color: AbmTokens.fill,
                            ),
                            errorWidget: (context, url, error) => const Icon(LucideIcons.imageOff, color: AbmTokens.muted),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AbmTokens.s16),
            ],
            Text(event.title, style: AbmType.title),
            if (event.description != null && event.description!.isNotEmpty) ...[
                const SizedBox(height: AbmTokens.s8),
                Text(event.description!, style: AbmType.body.copyWith(color: AbmTokens.muted)),
            ],
            const SizedBox(height: AbmTokens.s16),
            Row(
              children: [
                const Icon(LucideIcons.mapPin, size: 16, color: AbmTokens.muted),
                const SizedBox(width: AbmTokens.s8),
                Expanded(child: Text(event.location, style: AbmType.secondary)),
                const SizedBox(width: AbmTokens.s8),
                _StatusBadge(status: event.status),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => _AddEventDialog(event: event),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final EventStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status) {
      case EventStatus.upcoming: color = AbmTokens.brand; break;
      case EventStatus.completed: color = AbmTokens.success; break;
      case EventStatus.cancelled: color = AbmTokens.danger; break;
    }
    return AbmStatusPill(label: status.name.toUpperCase(), color: color);
  }
}

class _AddEventDialog extends ConsumerStatefulWidget {
  final EventModel? event;
  const _AddEventDialog({this.event});

  @override
  ConsumerState<_AddEventDialog> createState() => _AddEventDialogState();
}

class _AddEventDialogState extends ConsumerState<_AddEventDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late final TextEditingController _locController;
  late DateTime _date;
  final List<XFile> _images = [];
  final List<Uint8List> _imagesBytes = [];
  // Local working copy of the event's existing images, so removing one and then
  // cancelling doesn't permanently mutate the underlying event model.
  final List<String> _existingImageUrls = [];
  bool _isUploading = false;
  bool _notify = true; // notify students & teachers on create
  EventStatus _status = EventStatus.upcoming;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.event?.title);
    _descController = TextEditingController(text: widget.event?.description);
    _locController = TextEditingController(text: widget.event?.location);
    _date = widget.event?.date ?? DateTime.now();
    _status = widget.event?.status ?? EventStatus.upcoming;
    _existingImageUrls.addAll(widget.event?.imageUrls ?? const []);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _locController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage();
    if (picked.isNotEmpty) {
      final List<XFile> validFiles = [];
      final List<Uint8List> validBytes = [];
      bool hasLargeFiles = false;

      for (final file in picked) {
        final size = await file.length();
        if (size <= 5 * 1024 * 1024) { // 5MB Limit
          final bytes = await file.readAsBytes();
          validFiles.add(file);
          validBytes.add(bytes);
        } else {
          hasLargeFiles = true;
        }
      }

      if (mounted) {
        if (hasLargeFiles) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Some images were skipped because they exceed the 5MB limit.')),
          );
        }

        setState(() {
          _images.addAll(validFiles);
          _imagesBytes.addAll(validBytes);
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!mounted) return;
    if (_formKey.currentState!.validate()) {
      setState(() => _isUploading = true);

      // Capture messenger before any await calls
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context, rootNavigator: true);

      try {
        List<String> finalImageUrls = List<String>.from(_existingImageUrls);

        if (_images.isNotEmpty) {
          final List<String> newUrls = [];
          for (int i = 0; i < _images.length; i++) {
            final file = _images[i];
            final bytes = _imagesBytes[i];
            final dataUri = 'data:image/${file.path.split('.').last};base64,${base64Encode(bytes)}';

            final url = await ref.read(eventControllerProvider.notifier).uploadImage(dataUri, file.name);

            if (!mounted) return;

            if (url != null) {
              newUrls.add(url);
            } else {
              throw Exception('Failed to upload ${file.name}');
            }
          }
          finalImageUrls = newUrls;
        }

        final updatedEvent = EventModel(
          id: widget.event?.id,
          title: _titleController.text,
          description: _descController.text,
          date: _date,
          location: _locController.text,
          status: _status,
          imageUrls: finalImageUrls,
        );

        if (widget.event != null) {
          await ref.read(eventControllerProvider.notifier).updateEvent(widget.event!.id!, updatedEvent);
        } else {
          await ref.read(eventControllerProvider.notifier).addEvent(updatedEvent, notify: _notify);
        }

        if (!mounted) return;
        nav.pop();
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
          setState(() => _isUploading = false);
        }
      }
    }
  }

  void _removeImage(int index) {
    setState(() {
      _images.removeAt(index);
      _imagesBytes.removeAt(index);
    });
  }

  void _removeExistingImage(int index) {
    if (index >= 0 && index < _existingImageUrls.length) {
      setState(() {
        _existingImageUrls.removeAt(index);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: BorderRadius.circular(AbmTokens.r20),
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AbmTokens.r20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(AbmTokens.s16),
                decoration: const BoxDecoration(
                  color: AbmTokens.brandSoft,
                  border: AbmTokens.hairBottom,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AbmTokens.s12),
                      decoration: const BoxDecoration(
                        color: AbmTokens.brandSoft,
                        borderRadius: AbmTokens.br12,
                      ),
                      child: Icon(
                        widget.event == null ? LucideIcons.calendarPlus : LucideIcons.calendarClock,
                        color: AbmTokens.brand,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.event == null ? 'Add New Event' : 'Edit Event',
                            style: AbmType.section,
                          ),
                          Text(
                            'Enter the details for this administration event',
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
              ),

              // Content
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AbmTokens.s16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Section: General Information
                        const _SectionHeader(title: 'General Information', icon: LucideIcons.info),
                        const SizedBox(height: AbmTokens.s16),
                        ABMTextField(
                          label: 'Title',
                          hint: 'e.g. Annual Sports Day 2026',
                          controller: _titleController,
                          validator: (val) => val == null || val.isEmpty ? 'Title is required' : null,
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        ABMTextField(
                          label: 'Description',
                          hint: 'Provide a brief summary of the event...',
                          controller: _descController,
                          maxLines: 3,
                        ),

                        const SizedBox(height: AbmTokens.s24),
                        const AbmHairline(),
                        const SizedBox(height: AbmTokens.s24),

                        // Section: Details
                        const _SectionHeader(title: 'Event Details', icon: LucideIcons.mapPin),
                        const SizedBox(height: AbmTokens.s16),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: ABMTextField(
                                label: 'Location',
                                hint: 'e.g. Main Hall',
                                controller: _locController,
                                validator: (val) => val == null || val.isEmpty ? 'Location is required' : null,
                              ),
                            ),
                            const SizedBox(width: AbmTokens.s16),
                            Expanded(
                              child: _CustomDropdown<EventStatus>(
                                label: 'Status',
                                value: _status,
                                items: EventStatus.values
                                    .map((s) => DropdownMenuItem(value: s, child: Text(s.name.toUpperCase())))
                                    .toList(),
                                onChanged: (val) { if (val != null) setState(() => _status = val); },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AbmTokens.s16),
                        _DatePickerField(
                          label: 'Event Date',
                          date: _date,
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setState(() => _date = picked);
                          },
                        ),

                        const SizedBox(height: AbmTokens.s24),
                        const AbmHairline(),
                        const SizedBox(height: AbmTokens.s24),

                        // Section: Media
                        const _SectionHeader(title: 'Event Media', icon: LucideIcons.image),
                        const SizedBox(height: AbmTokens.s16),
                        _ImageManager(
                          imagesBytes: _imagesBytes,
                          imageUrls: _existingImageUrls,
                          onPick: _pickImages,
                          onRemoveNew: _removeImage,
                          onRemoveExisting: _removeExistingImage,
                        ),
                        // Only new events fire a notification (an edit shouldn't
                        // re-notify everyone).
                        if (widget.event == null) ...[
                          const SizedBox(height: AbmTokens.s8),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AbmTokens.brand,
                            value: _notify,
                            onChanged: (v) => setState(() => _notify = v ?? true),
                            title: Text('Notify students & teachers', style: AbmType.name),
                            subtitle: Text('Send an in-app notification about this event.', style: AbmType.secondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              // Actions
              Container(
                padding: const EdgeInsets.all(AbmTokens.s16),
                decoration: const BoxDecoration(
                  color: AbmTokens.fill,
                  border: AbmTokens.hairTop,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AbmButton(
                      label: 'Cancel',
                      kind: AbmButtonKind.text,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: AbmTokens.s16),
                    AbmButton(
                      label: _isUploading
                          ? 'Working…'
                          : (widget.event == null ? 'Create Event' : 'Update Event'),
                      onPressed: _isUploading ? null : _submit,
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
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  const _SectionHeader({required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AbmTokens.brand),
        const SizedBox(width: AbmTokens.s8),
        Text(title, style: AbmType.name.copyWith(color: AbmTokens.brand)),
      ],
    );
  }
}

class _CustomDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _CustomDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
        const SizedBox(height: AbmTokens.s8),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          style: AbmType.body,
          dropdownColor: AbmTokens.canvas,
          decoration: InputDecoration(
            filled: true,
            fillColor: AbmTokens.fill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
            border: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.hairline)),
            enabledBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.hairline)),
            focusedBorder: const OutlineInputBorder(borderRadius: AbmTokens.br8, borderSide: BorderSide(color: AbmTokens.brand, width: 2)),
          ),
        ),
      ],
    );
  }
}

class _DatePickerField extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const _DatePickerField({required this.label, required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
        const SizedBox(height: AbmTokens.s8),
        AbmPressable(
          onTap: onTap,
          borderRadius: AbmTokens.br8,
          semanticLabel: 'Select event date',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s16),
            decoration: BoxDecoration(
              color: AbmTokens.fill,
              borderRadius: AbmTokens.br8,
              border: Border.all(color: AbmTokens.hairline),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.calendar, size: 20, color: AbmTokens.brand),
                const SizedBox(width: AbmTokens.s12),
                Text(DateFormat('EEEE, dd MMMM yyyy').format(date), style: AbmType.body),
                const Spacer(),
                const Icon(LucideIcons.chevronDown, color: AbmTokens.muted),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImageManager extends StatelessWidget {
  final List<Uint8List> imagesBytes;
  final List<String> imageUrls;
  final VoidCallback onPick;
  final Function(int) onRemoveNew;
  final Function(int) onRemoveExisting;

  const _ImageManager({
    required this.imagesBytes,
    required this.imageUrls,
    required this.onPick,
    required this.onRemoveNew,
    required this.onRemoveExisting,
  });

  @override
  Widget build(BuildContext context) {
    final hasImages = imagesBytes.isNotEmpty || imageUrls.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasImages) ...[
          SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                // Existing Images
                ...imageUrls.asMap().entries.map((entry) => _ImagePreview(
                      url: entry.value,
                      onRemove: () => onRemoveExisting(entry.key),
                    )),
                // New Images
                ...imagesBytes.asMap().entries.map((entry) => _ImagePreview(
                      bytes: entry.value,
                      onRemove: () => onRemoveNew(entry.key),
                    )),
              ],
            ),
          ),
          const SizedBox(height: AbmTokens.s16),
        ],
        AbmPressable(
          onTap: onPick,
          borderRadius: AbmTokens.br12,
          semanticLabel: hasImages ? 'Add more images' : 'Upload event images',
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AbmTokens.s32),
            decoration: BoxDecoration(
              color: AbmTokens.brandSoft,
              borderRadius: AbmTokens.br12,
              border: Border.all(color: AbmTokens.brand.withValues(alpha: 0.3), width: 1.5),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: const BoxDecoration(color: AbmTokens.brandSoft, shape: BoxShape.circle),
                  child: const Icon(LucideIcons.imagePlus, color: AbmTokens.brand),
                ),
                const SizedBox(height: AbmTokens.s12),
                Text(hasImages ? 'Add More Images' : 'Upload Event Images',
                    style: AbmType.name.copyWith(color: AbmTokens.brand)),
                Text('JPG, PNG up to 5MB', style: AbmType.tiny),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ImagePreview extends StatelessWidget {
  final String? url;
  final Uint8List? bytes;
  final VoidCallback onRemove;

  const _ImagePreview({this.url, this.bytes, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      margin: const EdgeInsets.only(right: AbmTokens.s12),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: AbmTokens.br8,
            child: url != null
                ? CachedNetworkImage(imageUrl: url!, width: 120, height: 120, fit: BoxFit.cover)
                : Image.memory(bytes!, width: 120, height: 120, fit: BoxFit.cover),
          ),
          Positioned(
            top: AbmTokens.s4,
            right: AbmTokens.s4,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(AbmTokens.s4),
                decoration: const BoxDecoration(color: AbmTokens.danger, shape: BoxShape.circle),
                child: const Icon(LucideIcons.x, size: 14, color: AbmTokens.onBrand),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
