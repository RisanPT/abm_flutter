import 'package:abm_madrasa/core/error/error_utils.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart' show ThemeContext;
import 'package:abm_madrasa/features/materials/data/materials_repository.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/abm_text_field.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

/// Staff screen to organize, filter class-wise, and manage study materials (PDFs, notes, docs, videos).
class MaterialsScreen extends ConsumerStatefulWidget {
  const MaterialsScreen({super.key});

  @override
  ConsumerState<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends ConsumerState<MaterialsScreen> {
  String _selectedClass = 'all'; // 'all' = all materials, 'general' = all classes, or specific grade
  String _selectedSubject = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;
    final async = ref.watch(materialsListProvider);
    final classroomsAsync = ref.watch(classroomControllerProvider);
    final classroomList = classroomsAsync.value?.map((c) => c.name).toList() ?? <String>[];

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            AbmTopBar(
              title: 'Study Materials',
              subtitle: 'Share class notes, guides, PDFs & digital learning resources',
              actions: [
                AbmIconButton(
                  icon: LucideIcons.helpCircle,
                  tooltip: 'Student Access Guide',
                  onTap: () => _showStudentAccessGuide(context),
                ),
                AbmIconButton(
                  icon: LucideIcons.refreshCw,
                  tooltip: 'Refresh',
                  onTap: () => ref.invalidate(materialsListProvider),
                ),
              ],
            ),
            const AbmHairline(),
            Expanded(
              child: RefreshIndicator(
                color: AbmTokens.brand,
                onRefresh: () async => ref.invalidate(materialsListProvider),
                child: async.when(
                  data: (allItems) {
                    // Filter items
                    var items = allItems;

                    if (_selectedClass == 'general') {
                      items = items.where((m) => m.grade == 'all').toList();
                    } else if (_selectedClass != 'all') {
                      items = items.where((m) => m.grade == _selectedClass).toList();
                    }

                    if (_selectedSubject != 'all') {
                      items = items.where((m) => m.subject.toLowerCase() == _selectedSubject.toLowerCase()).toList();
                    }

                    if (_searchQuery.isNotEmpty) {
                      final q = _searchQuery.toLowerCase();
                      items = items.where((m) {
                        return m.title.toLowerCase().contains(q) ||
                            m.subject.toLowerCase().contains(q) ||
                            m.description.toLowerCase().contains(q) ||
                            m.grade.toLowerCase().contains(q);
                      }).toList();
                    }

                    // Available subjects for dropdown
                    final allSubjects = allItems
                        .map((m) => m.subject.trim())
                        .where((s) => s.isNotEmpty)
                        .toSet()
                        .toList()
                      ..sort();

                    return ListView(
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? AbmTokens.s24 : AbmTokens.s16,
                        vertical: AbmTokens.s16,
                      ),
                      children: [
                        // ─── Stat KPI Cards ──────────────────────────────────
                        _buildStatsRow(context, allItems, classroomList),
                        const SizedBox(height: AbmTokens.s16),

                        // ─── Class-wise Filter Tabs Strip ────────────────────
                        _buildClassSelectorStrip(allItems, classroomList),
                        const SizedBox(height: AbmTokens.s12),

                        // ─── Search & Subject Filter Bar ─────────────────────
                        _buildSearchToolbar(context, allSubjects),
                        const SizedBox(height: AbmTokens.s16),

                        // ─── Document List ───────────────────────────────────
                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: AbmTokens.s32),
                            child: AbmEmpty(
                              icon: LucideIcons.folderOpen,
                              title: _searchQuery.isNotEmpty
                                  ? 'No matching materials'
                                  : (_selectedClass != 'all'
                                      ? 'No materials for $_selectedClass'
                                      : 'No study materials yet'),
                              message: _searchQuery.isNotEmpty
                                  ? 'Try searching for another keyword or clear filters.'
                                  : 'Tap "Add material" below to share class notes or PDF links.',
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: AbmTokens.s12),
                            itemBuilder: (_, i) => _MaterialCard(
                              item: items[i],
                              onOpen: () => _openUrl(context, items[i].url),
                              onCopy: () => _copyUrl(context, items[i].url),
                              onDelete: () => _delete(context, ref, items[i]),
                            ),
                          ),
                      ],
                    );
                  },
                  loading: () => const AbmListSkeleton(rows: 6),
                  error: (e, _) => AbmError(
                    message: friendlyErrorMessage(e),
                    onRetry: () => ref.invalidate(materialsListProvider),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref, classroomList),
        backgroundColor: AbmTokens.brand,
        foregroundColor: AbmTokens.onBrand,
        icon: const Icon(LucideIcons.plus, color: AbmTokens.onBrand),
        label: Text('Add material', style: AbmType.name.copyWith(color: AbmTokens.onBrand)),
      ),
    );
  }

  Widget _buildStatsRow(
    BuildContext context,
    List<StudyMaterialItem> all,
    List<String> classrooms,
  ) {
    final isDesktop = context.isDesktop;

    final totalCount = all.length;
    final generalCount = all.where((m) => m.grade == 'all').length;
    final classSpecificCount = all.where((m) => m.grade != 'all').length;
    final subjectsCount = all.map((m) => m.subject.trim().toLowerCase()).where((s) => s.isNotEmpty).toSet().length;

    final cards = [
      _StatMiniCard(
        label: 'Total Materials',
        count: totalCount,
        icon: LucideIcons.bookCopy,
        accentColor: AbmTokens.brand,
        isSelected: _selectedClass == 'all',
        onTap: () => setState(() => _selectedClass = 'all'),
      ),
      _StatMiniCard(
        label: 'All Classes (General)',
        count: generalCount,
        icon: LucideIcons.globe,
        accentColor: AbmTokens.success,
        isSelected: _selectedClass == 'general',
        onTap: () => setState(() => _selectedClass = 'general'),
      ),
      _StatMiniCard(
        label: 'Class-Specific',
        count: classSpecificCount,
        icon: LucideIcons.graduationCap,
        accentColor: AbmTokens.gold,
        isSelected: _selectedClass != 'all' && _selectedClass != 'general',
        onTap: () {
          if (classrooms.isNotEmpty) {
            setState(() => _selectedClass = classrooms.first);
          }
        },
      ),
      _StatMiniCard(
        label: 'Subjects Covered',
        count: subjectsCount,
        icon: LucideIcons.bookmark,
        accentColor: AbmTokens.warning,
        isSelected: false,
        onTap: () {},
      ),
    ];

    if (isDesktop) {
      return Row(
        children: cards
            .map((c) => Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4),
                    child: c,
                  ),
                ))
            .toList(),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: cards
            .map((c) => Padding(
                  padding: const EdgeInsets.only(right: AbmTokens.s12),
                  child: SizedBox(width: 150, child: c),
                ))
            .toList(),
      ),
    );
  }

  Widget _buildClassSelectorStrip(
    List<StudyMaterialItem> all,
    List<String> classrooms,
  ) {
    int countForClass(String g) {
      if (g == 'all') return all.length;
      if (g == 'general') return all.where((m) => m.grade == 'all').length;
      return all.where((m) => m.grade == g).length;
    }

    final options = [
      ('all', 'All Materials'),
      ('general', 'All Classes (General)'),
      ...classrooms.map((c) => (c, c)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((opt) {
          final isSel = _selectedClass == opt.$1;
          final icon = opt.$1 == 'all'
              ? LucideIcons.layers
              : (opt.$1 == 'general' ? LucideIcons.globe : LucideIcons.graduationCap);

          return Padding(
            padding: const EdgeInsets.only(right: AbmTokens.s8),
            child: _ClassChip(
              icon: icon,
              label: opt.$2,
              count: countForClass(opt.$1),
              selected: isSel,
              onTap: () => setState(() => _selectedClass = opt.$1),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSearchToolbar(BuildContext context, List<String> subjects) {
    final isDesktop = context.isDesktop;

    final searchField = Container(
      height: 44,
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
        style: AbmType.body,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search study material or topic...',
          hintStyle: AbmType.secondary,
          prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 12),
        ),
      ),
    );

    final subjectDropdown = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
      decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedSubject,
          icon: const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
          style: AbmType.body,
          dropdownColor: AbmTokens.canvas,
          items: [
            const DropdownMenuItem(value: 'all', child: Text('All Subjects')),
            ...subjects.map((s) => DropdownMenuItem(value: s, child: Text(s))),
          ],
          onChanged: (val) => setState(() => _selectedSubject = val ?? 'all'),
        ),
      ),
    );

    if (isDesktop) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: AbmTokens.s12),
            subjectDropdown,
          ],
        ),
      );
    }

    return Column(
      children: [
        searchField,
        const SizedBox(height: AbmTokens.s8),
        Row(
          children: [
            Expanded(child: subjectDropdown),
          ],
        ),
      ],
    );
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the resource URL.')),
      );
    }
  }

  void _copyUrl(BuildContext context, String url) {
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(LucideIcons.copy, color: AbmTokens.onBrand, size: 15),
            SizedBox(width: AbmTokens.s8),
            Text('Resource link copied to clipboard!'),
          ],
        ),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, StudyMaterialItem item) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmActionDialog(
      context,
      title: 'Delete Material',
      message: 'Remove "${item.title}"? Students in ${item.grade == 'all' ? 'All Classes' : item.grade} will no longer see it.',
      icon: LucideIcons.trash2,
    );
    if (!ok) return;
    try {
      await ref.read(materialsRepositoryProvider).delete(item.id);
      ref.invalidate(materialsListProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Study material deleted.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
    }
  }

  Future<void> _add(BuildContext context, WidgetRef ref, List<String> classes) async {
    final ok = await showAbmSheet<bool>(
      context,
      child: _MaterialForm(classes: classes),
    );
    if (ok == true) ref.invalidate(materialsListProvider);
  }

  void _showStudentAccessGuide(BuildContext context) {
    showAbmSheet(
      context,
      child: SingleChildScrollView(
        padding: AbmTokens.screenPad,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s8),
                  decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                  child: const Icon(LucideIcons.info, size: 20, color: AbmTokens.brand),
                ),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Text('How Students Access Documents', style: AbmType.section),
                ),
              ],
            ),
            const SizedBox(height: AbmTokens.s16),
            _guideStep(
              '1',
              'Class-Scoped Access',
              'When you assign a document to a specific class (e.g. "Grade 1"), only students registered in Grade 1 can view it.',
            ),
            const SizedBox(height: AbmTokens.s12),
            _guideStep(
              '2',
              'All-Classes (General) Resources',
              'Materials set to "All classes" are accessible by every enrolled student in the Madrasa.',
            ),
            const SizedBox(height: AbmTokens.s12),
            _guideStep(
              '3',
              'Student Portal Access',
              'Students open the Student Portal app or web portal, tap the "Materials" (Kitab) tile in Quick Services, and can open or download docs directly.',
            ),
            const SizedBox(height: AbmTokens.s12),
            _guideStep(
              '4',
              'Supported Formats',
              'You can share Google Drive folders, PDF documents, YouTube video lessons, and digital audio recitations.',
            ),
            const SizedBox(height: AbmTokens.s24),
            AbmButton(
              label: 'Got it, thanks!',
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guideStep(String num, String title, String body) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AbmTokens.success.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Text(
            num,
            style: AbmType.tiny.copyWith(color: AbmTokens.success, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: AbmTokens.s12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AbmType.name.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(body, style: AbmType.secondary),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Stat Mini Card ──────────────────────────────────────────────────────────

class _StatMiniCard extends StatelessWidget {
  const _StatMiniCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.accentColor,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.br12,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s12),
        decoration: BoxDecoration(
          color: AbmTokens.canvas,
          borderRadius: AbmTokens.br12,
          border: Border.all(
            color: isSelected ? accentColor : AbmTokens.hairline,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AbmTokens.s8),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: AbmTokens.br8,
              ),
              child: Icon(icon, size: 16, color: accentColor),
            ),
            const SizedBox(width: AbmTokens.s8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count',
                    style: AbmType.section.copyWith(color: isSelected ? accentColor : AbmTokens.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: AbmType.tiny,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Class filter chip (icon + label + count) ─────────────────────────────────

class _ClassChip extends StatelessWidget {
  const _ClassChip({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AbmTokens.onBrand : AbmTokens.ink;
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.brFull,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brand : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? AbmTokens.onBrand : AbmTokens.muted),
            const SizedBox(width: AbmTokens.s8),
            Text(label, style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w600)),
            const SizedBox(width: AbmTokens.s8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 1),
              decoration: BoxDecoration(
                color: selected ? AbmTokens.onBrand.withValues(alpha: 0.22) : AbmTokens.brand.withValues(alpha: 0.10),
                borderRadius: AbmTokens.brFull,
              ),
              child: Text(
                '$count',
                style: AbmType.tiny.copyWith(
                  color: selected ? AbmTokens.onBrand : AbmTokens.brand,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Material Card ───────────────────────────────────────────────────────────

class _MaterialCard extends StatelessWidget {
  const _MaterialCard({
    required this.item,
    required this.onOpen,
    required this.onCopy,
    required this.onDelete,
  });

  final StudyMaterialItem item;
  final VoidCallback onOpen;
  final VoidCallback onCopy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    // Visual attributes based on type — token accents only.
    Color typeColor;
    IconData typeIcon;
    final String typeLabel = item.displayType;

    if (item.isPdf) {
      typeColor = AbmTokens.danger;
      typeIcon = LucideIcons.fileText;
    } else if (item.isVideo) {
      typeColor = AbmTokens.gold;
      typeIcon = LucideIcons.video;
    } else if (item.isAudio) {
      typeColor = AbmTokens.success;
      typeIcon = LucideIcons.headphones;
    } else if (item.isDrive) {
      typeColor = AbmTokens.brand;
      typeIcon = LucideIcons.hardDrive;
    } else {
      typeColor = AbmTokens.brand;
      typeIcon = LucideIcons.globe;
    }

    final isGeneral = item.grade == 'all';

    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Card Header ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s12, AbmTokens.s8, AbmTokens.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: 0.12),
                    borderRadius: AbmTokens.br12,
                  ),
                  child: Icon(typeIcon, color: typeColor, size: 22),
                ),
                const SizedBox(width: AbmTokens.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title, style: AbmType.name.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: AbmTokens.s4),
                      Wrap(
                        spacing: AbmTokens.s4,
                        runSpacing: AbmTokens.s4,
                        children: [
                          // Class pill
                          _typePill(
                            isGeneral ? 'All Classes' : item.grade,
                            isGeneral ? AbmTokens.success : AbmTokens.brand,
                            icon: isGeneral ? LucideIcons.globe : LucideIcons.graduationCap,
                          ),
                          // Subject pill
                          if (item.subject.isNotEmpty) _typePill(item.subject, AbmTokens.brand),
                          // Type pill
                          _typePill(typeLabel, typeColor),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(LucideIcons.moreVertical, size: 18, color: AbmTokens.muted),
                  shape: const RoundedRectangleBorder(borderRadius: AbmTokens.br12),
                  color: AbmTokens.canvas,
                  onSelected: (val) {
                    if (val == 'open') onOpen();
                    if (val == 'copy') onCopy();
                    if (val == 'delete') onDelete();
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(
                      value: 'open',
                      child: Row(
                        children: [
                          const Icon(LucideIcons.externalLink, size: 16, color: AbmTokens.ink),
                          const SizedBox(width: AbmTokens.s8),
                          Text('Open Resource', style: AbmType.body),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'copy',
                      child: Row(
                        children: [
                          const Icon(LucideIcons.copy, size: 16, color: AbmTokens.ink),
                          const SizedBox(width: AbmTokens.s8),
                          Text('Copy Link', style: AbmType.body),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          const Icon(LucideIcons.trash2, size: 16, color: AbmTokens.danger),
                          const SizedBox(width: AbmTokens.s8),
                          Text('Delete', style: AbmType.body.copyWith(color: AbmTokens.danger)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ─── Description Snippet ──────────────────────────────────
          if (item.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.br8),
                child: Text(
                  item.description,
                  style: AbmType.secondary.copyWith(color: AbmTokens.ink),
                ),
              ),
            ),

          // ─── Footer Action Strip ──────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(AbmTokens.s16, AbmTokens.s8, AbmTokens.s16, AbmTokens.s12),
            decoration: const BoxDecoration(border: AbmTokens.hairTop),
            child: Row(
              children: [
                if (item.postedByName.isNotEmpty)
                  Expanded(
                    child: Text(
                      'Shared by ${item.postedByName}',
                      style: AbmType.tiny,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                _cardActionButton(
                  label: 'Copy link',
                  icon: LucideIcons.copy,
                  onTap: onCopy,
                  filled: false,
                ),
                const SizedBox(width: AbmTokens.s8),
                _cardActionButton(
                  label: 'Open Doc',
                  icon: LucideIcons.externalLink,
                  onTap: onOpen,
                  filled: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tinted label pill used for class / subject / type tags on a material card.
Widget _typePill(String text, Color color, {IconData? icon}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: AbmTokens.br8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: AbmTokens.s4)],
        Text(text, style: AbmType.tiny.copyWith(color: color, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

/// Compact pressable action used in a material card footer.
Widget _cardActionButton({
  required String label,
  required IconData icon,
  required VoidCallback onTap,
  required bool filled,
}) {
  final fg = filled ? AbmTokens.onBrand : AbmTokens.brand;
  return AbmPressable(
    onTap: onTap,
    haptic: true,
    semanticLabel: label,
    borderRadius: AbmTokens.br8,
    child: Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? AbmTokens.brand : AbmTokens.brandSoft,
        borderRadius: AbmTokens.br8,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: AbmTokens.s4),
          Text(label, style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w700)),
        ],
      ),
    ),
  );
}

// ─── Add Material Form Modal ─────────────────────────────────────────────────

class _MaterialForm extends ConsumerStatefulWidget {
  const _MaterialForm({required this.classes});
  final List<String> classes;

  @override
  ConsumerState<_MaterialForm> createState() => _MaterialFormState();
}

class _MaterialFormState extends ConsumerState<_MaterialForm> {
  final _title = TextEditingController();
  final _subject = TextEditingController();
  final _desc = TextEditingController();
  final _url = TextEditingController();
  String _grade = 'all';
  String _resourceType = 'Document';
  bool _saving = false;

  final _commonSubjects = [
    'Tajweed',
    'Hifz',
    'Fiqh',
    'Arabic',
    'Hadith',
    'Tafseer',
    'Islamic History',
    'Taleem',
  ];

  @override
  void dispose() {
    _title.dispose();
    _subject.dispose();
    _desc.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    final url = _url.text.trim();

    if (title.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Please enter a title.')));
      return;
    }
    if (url.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Please enter a resource link (URL).')));
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(materialsRepositoryProvider).create(
            title: title,
            url: url,
            subject: _subject.text.trim(),
            description: _desc.text.trim(),
            grade: _grade,
            resourceType: _resourceType,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        messenger.showSnackBar(SnackBar(content: Text(friendlyErrorMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final gradeOptions = ['all', ...widget.classes];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AbmTokens.s16, 0, AbmTokens.s16, AbmTokens.s16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AbmTokens.s8),
                decoration: const BoxDecoration(color: AbmTokens.brandSoft, borderRadius: AbmTokens.br8),
                child: const Icon(LucideIcons.filePlus, size: 18, color: AbmTokens.brand),
              ),
              const SizedBox(width: AbmTokens.s12),
              Text('Add Study Material', style: AbmType.section),
            ],
          ),
          const SizedBox(height: AbmTokens.s16),

          // Target Class Dropdown (Visible to)
          DropdownButtonFormField<String>(
            initialValue: _grade,
            style: AbmType.body,
            dropdownColor: AbmTokens.canvas,
            decoration: InputDecoration(
              labelText: 'Visible To (Target Class)',
              labelStyle: AbmType.secondary,
              prefixIcon: const Icon(LucideIcons.graduationCap, size: 18, color: AbmTokens.muted),
              isDense: true,
              helperText: _grade == 'all'
                  ? 'All enrolled students across every grade will see this document.'
                  : 'Only students registered in $_grade will see this document.',
              helperStyle: AbmType.tiny,
              helperMaxLines: 2,
              border: const OutlineInputBorder(
                borderRadius: AbmTokens.br12,
                borderSide: BorderSide(color: AbmTokens.hairline),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: AbmTokens.br12,
                borderSide: BorderSide(color: AbmTokens.hairline),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: AbmTokens.br12,
                borderSide: BorderSide(color: AbmTokens.brand, width: 2),
              ),
            ),
            items: gradeOptions.map((g) {
              return DropdownMenuItem(
                value: g,
                child: Text(g == 'all' ? 'All classes (Entire Madrasa)' : g),
              );
            }).toList(),
            onChanged: (v) => setState(() => _grade = v ?? 'all'),
          ),
          const SizedBox(height: AbmTokens.s12),

          // Resource Type Selector
          Text(
            'Resource Type',
            style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            children: [
              ('Document', LucideIcons.fileText),
              ('PDF', LucideIcons.file),
              ('Video', LucideIcons.video),
              ('Audio', LucideIcons.headphones),
              ('Link', LucideIcons.globe),
            ].map((t) {
              final isSel = _resourceType == t.$1;
              return _TypeChip(
                label: t.$1,
                icon: t.$2,
                selected: isSel,
                onTap: () => setState(() => _resourceType = t.$1),
              );
            }).toList(),
          ),
          const SizedBox(height: AbmTokens.s12),

          // Title
          ABMTextField(
            label: 'Title',
            hint: 'e.g. Tajweed Rules Reference Book',
            controller: _title,
          ),
          const SizedBox(height: AbmTokens.s12),

          // Resource Link
          ABMTextField(
            label: 'Resource link (URL)',
            hint: _resourceType == 'PDF'
                ? 'https://.../notes.pdf or Google Drive link'
                : (_resourceType == 'Video'
                    ? 'https://youtube.com/... or Vimeo'
                    : 'https://drive.google.com/... or cloud document URL'),
            controller: _url,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: AbmTokens.s12),

          // Subject with quick-chips
          ABMTextField(
            label: 'Subject (optional)',
            hint: 'e.g. Tajweed, Fiqh, Arabic',
            controller: _subject,
          ),
          const SizedBox(height: AbmTokens.s8),
          Wrap(
            spacing: AbmTokens.s4,
            runSpacing: AbmTokens.s4,
            children: _commonSubjects.map((sub) {
              return AbmChip(
                label: sub,
                onTap: () => _subject.text = sub,
              );
            }).toList(),
          ),
          const SizedBox(height: AbmTokens.s12),

          // Description
          ABMTextField(
            label: 'Description / Instructions (optional)',
            hint: 'e.g. Read chapters 1 to 3 before Thursday\'s class.',
            controller: _desc,
            maxLines: 2,
          ),
          const SizedBox(height: AbmTokens.s24),

          AbmButton(
            label: _saving ? 'Saving…' : 'Save & Publish Material',
            expand: true,
            onPressed: _saving ? null : _save,
          ),
          const SizedBox(height: AbmTokens.s8),
        ],
      ),
    );
  }
}

// ─── Resource type chip (icon + label) ────────────────────────────────────────

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AbmTokens.onBrand : AbmTokens.ink;
    return AbmPressable(
      onTap: onTap,
      haptic: true,
      semanticLabel: label,
      borderRadius: AbmTokens.brFull,
      child: AnimatedContainer(
        duration: AbmTokens.fast,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
        decoration: BoxDecoration(
          color: selected ? AbmTokens.brand : AbmTokens.fill,
          borderRadius: AbmTokens.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? AbmTokens.onBrand : AbmTokens.brand),
            const SizedBox(width: AbmTokens.s4),
            Text(label, style: AbmType.tiny.copyWith(color: fg, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
