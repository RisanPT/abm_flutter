import 'package:abm_madrasa/core/providers/institute_provider.dart';
import 'package:abm_madrasa/core/theme/app_theme.dart';
import 'package:abm_madrasa/core/utils/class_sort.dart';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/features/books/domain/book_model.dart';
import 'package:abm_madrasa/features/books/presentation/book_controller.dart';
import 'package:abm_madrasa/features/books/presentation/widgets/book_csv_exporter.dart';
import 'package:abm_madrasa/features/books/presentation/widgets/book_form_dialog.dart';
import 'package:abm_madrasa/features/books/presentation/widgets/book_import_dialog.dart';
import 'package:abm_madrasa/features/books/presentation/widgets/book_pdf_exporter.dart';
import 'package:abm_madrasa/features/students/domain/classroom_model.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_shell.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:abm_madrasa/shared/widgets/confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

/// Semantic stock colour for a book: in-stock → success, low → warning, out → danger.
Color _stockColor(BookModel b) =>
    b.isOutOfStock ? AbmTokens.danger : (b.isLowStock ? AbmTokens.warning : AbmTokens.success);

class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({
    super.key,
    this.initialGrade,
  });

  final String? initialGrade;

  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isTableView = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialGrade != null && widget.initialGrade!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(bookControllerProvider.notifier).setSelectedGrade(widget.initialGrade!);
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddBookDialog({String? defaultClass}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BookFormDialog(defaultClassName: defaultClass),
    );
  }

  void _openEditBookDialog(BookModel book) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => BookFormDialog(initialBook: book),
    );
  }

  void _openImportDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const BookImportDialog(),
    );
  }

  Future<void> _confirmDeleteBook(BookModel book) async {
    final confirmed = await confirmActionDialog(
      context,
      title: 'Delete Book',
      message: 'Are you sure you want to remove "${book.title}" from books inventory?',
      confirmLabel: 'Delete',
      icon: LucideIcons.trash2,
    );

    if (confirmed && mounted) {
      final success = await ref.read(bookControllerProvider.notifier).deleteBook(book.id);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Deleted "${book.title}"'),
              backgroundColor: AbmTokens.success,
            ),
          );
        } else {
          final err = ref.read(bookControllerProvider).errorMessage ?? 'Failed to delete';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: AbmTokens.danger),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobile;
    final bookState = ref.watch(bookControllerProvider);
    final institute = ref.watch(selectedInstituteProvider);

    final classroomsAsync = ref.watch(classroomControllerProvider);
    final List<ClassroomModel> classrooms = classroomsAsync.value ?? [];
    final classNames = sortClassNames(classrooms.map((c) => c.name));

    // Combine classrooms with classes from bookState
    final Set<String> allGradeChoices = {'All', ...classNames, ...bookState.availableGrades};
    final sortedGrades = ['All', ...sortClassNames(allGradeChoices.where((g) => g != 'All'))];

    final filteredBooks = bookState.filteredBooks;

    // Check if a specific class is currently selected to show Class Bundle details
    final isClassSelected = bookState.selectedGrade != 'All';
    final classBooks = isClassSelected
        ? bookState.books.where((b) => b.grade.toLowerCase() == bookState.selectedGrade.toLowerCase()).toList()
        : <BookModel>[];
    final classBundlePrice = classBooks.fold<double>(0.0, (s, b) => s + b.price);

    final hasFilter = bookState.selectedGrade != 'All' ||
        bookState.selectedSubject != 'All' ||
        bookState.selectedStatus != 'All' ||
        bookState.searchQuery.isNotEmpty;

    return Scaffold(
      backgroundColor: AbmTokens.canvas,
      appBar: AbmTopBar(
        title: 'Books & Class Curriculum',
        subtitle: 'Manage curriculum textbooks, pricing and class-wise bundles',
        actions: [
          _exportMenu(bookState, institute.name, filteredBooks),
          AbmIconButton(
            icon: LucideIcons.fileInput,
            tooltip: 'Import CSV / Excel',
            onTap: _openImportDialog,
          ),
          AbmIconButton(
            icon: LucideIcons.plus,
            tooltip: 'Add book',
            color: AbmTokens.brand,
            onTap: () => _openAddBookDialog(defaultClass: isClassSelected ? bookState.selectedGrade : null),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AbmTokens.brand,
        onRefresh: () => ref.read(bookControllerProvider.notifier).loadBooks(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: isMobile ? AbmTokens.s16 : AbmTokens.s24,
            vertical: AbmTokens.s16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Metric Summary Cards
              _buildMetricCards(bookState, isMobile),
              const SizedBox(height: AbmTokens.s16),

              // Class Bundle Callout if a class is filtered
              if (isClassSelected)
                _buildClassBundleCard(
                  className: bookState.selectedGrade,
                  booksCount: classBooks.length,
                  bundlePrice: classBundlePrice,
                  onAddBook: () => _openAddBookDialog(defaultClass: bookState.selectedGrade),
                ),

              if (isClassSelected) const SizedBox(height: AbmTokens.s16),

              // Filter & Search Toolbar
              _buildToolbar(bookState, sortedGrades, isMobile),
              const SizedBox(height: AbmTokens.s16),

              // Active Filters Chips Bar
              if (hasFilter) _buildActiveFilters(bookState),

              const SizedBox(height: AbmTokens.s12),

              // Content View
              if (bookState.isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AbmTokens.s24),
                  child: AbmListSkeleton(),
                )
              else if (filteredBooks.isEmpty)
                _buildEmptyState(hasFilter)
              else if (_isTableView)
                _buildTableView(filteredBooks)
              else
                _buildGridView(filteredBooks),
            ],
          ),
        ),
      ),
    );
  }

  // ── Export menu ───────────────────────────────────────────────────────────

  Widget _exportMenu(BookListState bookState, String instituteName, List<BookModel> filteredBooks) {
    final isClassSelected = bookState.selectedGrade != 'All';
    return PopupMenuButton<String>(
      tooltip: 'Export & Download',
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r12)),
      color: AbmTokens.canvas,
      position: PopupMenuPosition.under,
      icon: const Icon(LucideIcons.download, size: 22, color: AbmTokens.ink),
      onSelected: (val) {
        if (val == 'pdf_preview') {
          BookPdfExporter.printOrPreview(
            books: filteredBooks,
            instituteName: instituteName,
          );
        } else if (val == 'pdf_download') {
          BookPdfExporter.downloadDirect(
            books: filteredBooks,
            instituteName: instituteName,
            context: context,
          );
        } else if (val == 'csv_download') {
          BookCsvExporter.exportBooks(filteredBooks, context);
        } else if (val == 'sample_template') {
          BookCsvExporter.downloadSampleTemplate(context);
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'pdf_preview',
          child: _menuRow(
            LucideIcons.printer,
            isClassSelected ? 'Print ${bookState.selectedGrade} Book List' : 'Preview / Print PDF',
            AbmTokens.brand,
          ),
        ),
        PopupMenuItem(
          value: 'pdf_download',
          child: _menuRow(LucideIcons.fileText, 'Download PDF Report', AbmTokens.brand),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'csv_download',
          child: _menuRow(LucideIcons.fileSpreadsheet, 'Download CSV File', AbmTokens.brand),
        ),
        PopupMenuItem(
          value: 'sample_template',
          child: _menuRow(LucideIcons.downloadCloud, 'Download Sample Template', AbmTokens.gold),
        ),
      ],
    );
  }

  Widget _menuRow(IconData icon, String label, Color color) => Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AbmTokens.s12),
          Text(label, style: AbmType.body),
        ],
      );

  // ── Class bundle card ───────────────────────────────────────────────────────

  Widget _buildClassBundleCard({
    required String className,
    required int booksCount,
    required double bundlePrice,
    required VoidCallback onAddBook,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s16, vertical: AbmTokens.s12),
      decoration: const BoxDecoration(
        color: AbmTokens.brand,
        borderRadius: AbmTokens.br12,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s8),
            decoration: BoxDecoration(
              color: AbmTokens.onBrand.withValues(alpha: 0.15),
              borderRadius: AbmTokens.br8,
            ),
            child: const Icon(LucideIcons.graduationCap, color: AbmTokens.onBrand, size: 24),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Class $className Curriculum',
                        style: AbmType.name.copyWith(color: AbmTokens.onBrand),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AbmTokens.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                      decoration: const BoxDecoration(
                        color: AbmTokens.gold,
                        borderRadius: AbmTokens.br8,
                      ),
                      child: Text(
                        '$booksCount Books',
                        style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'Complete book set bundle price for student enrolment: ${sar(bundlePrice, decimals: 2)}',
                  style: AbmType.secondary.copyWith(color: AbmTokens.onBrand.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s12),
          AbmButton(
            label: 'Add to this Class',
            kind: AbmButtonKind.secondary,
            icon: LucideIcons.plus,
            onPressed: onAddBook,
          ),
        ],
      ),
    );
  }

  // ── Metric cards ──────────────────────────────────────────────────────────

  Widget _buildMetricCards(BookListState state, bool isMobile) {
    final stats = state.stats;

    final cards = [
      _MetricTile(
        title: 'Total Titles',
        value: '${stats.totalTitles}',
        subtitle: 'Curriculum Books',
        icon: LucideIcons.bookOpen,
        color: AbmTokens.brand,
      ),
      _MetricTile(
        title: 'Inventory Stock',
        value: number(stats.totalQuantity),
        subtitle: 'Available Copies',
        icon: LucideIcons.boxes,
        color: AbmTokens.success,
      ),
      _MetricTile(
        title: 'Total Value',
        value: sar(stats.totalInventoryValue, decimals: 0),
        subtitle: 'Valuation at Price',
        icon: LucideIcons.tag,
        color: AbmTokens.gold,
      ),
      _MetricTile(
        title: 'Low / Out of Stock',
        value: '${stats.lowStockCount} / ${stats.outOfStockCount}',
        subtitle: 'Attention Needed',
        icon: LucideIcons.alertTriangle,
        color: stats.outOfStockCount > 0 ? AbmTokens.danger : AbmTokens.warning,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 840) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(child: cards[1]),
                ],
              ),
              const SizedBox(height: AbmTokens.s12),
              Row(
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(child: cards[3]),
                ],
              ),
            ],
          );
        }
        return Row(
          children: cards
              .map((c) => Expanded(
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s4), child: c),
                  ))
              .toList(),
        );
      },
    );
  }

  // ── Toolbar ─────────────────────────────────────────────────────────────────

  Widget _buildToolbar(
    BookListState state,
    List<String> sortedGrades,
    bool isMobile,
  ) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s12),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Wrap(
        spacing: AbmTokens.s12,
        runSpacing: AbmTokens.s12,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          // Search Box
          SizedBox(
            width: isMobile ? double.infinity : 280,
            height: 42,
            child: TextField(
              controller: _searchController,
              style: AbmType.body,
              onChanged: (q) => ref.read(bookControllerProvider.notifier).setSearchQuery(q),
              decoration: InputDecoration(
                hintText: 'Search title, code, author...',
                hintStyle: AbmType.secondary,
                prefixIcon: const Icon(LucideIcons.search, size: 18, color: AbmTokens.muted),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x, size: 16, color: AbmTokens.muted),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(bookControllerProvider.notifier).setSearchQuery('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AbmTokens.fill,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: 0),
                border: OutlineInputBorder(
                    borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.hairline)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: AbmTokens.br8, borderSide: const BorderSide(color: AbmTokens.brand)),
              ),
            ),
          ),

          // Dropdowns and View Toggle
          Wrap(
            spacing: AbmTokens.s8,
            runSpacing: AbmTokens.s8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Dynamic Grade / Class Filter
              _dropdownShell(
                child: DropdownButton<String>(
                  value: sortedGrades.contains(state.selectedGrade) ? state.selectedGrade : 'All',
                  icon: const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
                  onChanged: (v) {
                    if (v != null) ref.read(bookControllerProvider.notifier).setSelectedGrade(v);
                  },
                  items: sortedGrades
                      .map((g) => DropdownMenuItem(
                            value: g,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  g == 'All' ? LucideIcons.layoutGrid : LucideIcons.graduationCap,
                                  size: 14,
                                  color: AbmTokens.brand,
                                ),
                                const SizedBox(width: AbmTokens.s4),
                                Text(g == 'All' ? 'All Classes' : 'Class $g', style: AbmType.body),
                              ],
                            ),
                          ))
                      .toList(),
                ),
              ),

              // Subject Filter
              _dropdownShell(
                child: DropdownButton<String>(
                  value: state.selectedSubject,
                  icon: const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
                  onChanged: (v) {
                    if (v != null) ref.read(bookControllerProvider.notifier).setSelectedSubject(v);
                  },
                  items: state.availableSubjects
                      .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s == 'All' ? 'All Subjects' : s, style: AbmType.body),
                          ))
                      .toList(),
                ),
              ),

              // Status Filter
              _dropdownShell(
                child: DropdownButton<String>(
                  value: state.selectedStatus,
                  icon: const Icon(LucideIcons.chevronDown, size: 16, color: AbmTokens.muted),
                  onChanged: (v) {
                    if (v != null) ref.read(bookControllerProvider.notifier).setSelectedStatus(v);
                  },
                  items: [
                    DropdownMenuItem(value: 'All', child: Text('All Stock', style: AbmType.body)),
                    DropdownMenuItem(value: 'In Stock', child: Text('In Stock', style: AbmType.body)),
                    DropdownMenuItem(value: 'Low Stock', child: Text('Low Stock', style: AbmType.body)),
                    DropdownMenuItem(value: 'Out of Stock', child: Text('Out of Stock', style: AbmType.body)),
                  ],
                ),
              ),

              // Grid / Table View Switcher
              Container(
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: AbmTokens.br8,
                  border: Border.all(color: AbmTokens.hairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        LucideIcons.layoutGrid,
                        size: 18,
                        color: !_isTableView ? AbmTokens.brand : AbmTokens.muted,
                      ),
                      tooltip: 'Grid View',
                      onPressed: () => setState(() => _isTableView = false),
                    ),
                    const SizedBox(
                      height: 24,
                      child: VerticalDivider(width: 1, color: AbmTokens.hairline),
                    ),
                    IconButton(
                      icon: Icon(
                        LucideIcons.table,
                        size: 18,
                        color: _isTableView ? AbmTokens.brand : AbmTokens.muted,
                      ),
                      tooltip: 'Table View',
                      onPressed: () => setState(() => _isTableView = true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dropdownShell({required Widget child}) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12),
        decoration: BoxDecoration(
          borderRadius: AbmTokens.br8,
          border: Border.all(color: AbmTokens.hairline),
        ),
        child: DropdownButtonHideUnderline(child: child),
      );

  // ── Active filters ────────────────────────────────────────────────────────

  Widget _buildActiveFilters(BookListState state) {
    void resetAll() {
      _searchController.clear();
      final notifier = ref.read(bookControllerProvider.notifier);
      notifier.setSearchQuery('');
      notifier.setSelectedGrade('All');
      notifier.setSelectedSubject('All');
      notifier.setSelectedStatus('All');
    }

    return Wrap(
      spacing: AbmTokens.s8,
      runSpacing: AbmTokens.s8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AbmTokens.s4),
          child: Text('Filters:', style: AbmType.tiny),
        ),
        if (state.selectedGrade != 'All')
          _filterChip(
            icon: LucideIcons.graduationCap,
            label: 'Class: ${state.selectedGrade}',
            onRemove: () => ref.read(bookControllerProvider.notifier).setSelectedGrade('All'),
          ),
        if (state.selectedSubject != 'All')
          _filterChip(
            label: 'Subject: ${state.selectedSubject}',
            onRemove: () => ref.read(bookControllerProvider.notifier).setSelectedSubject('All'),
          ),
        if (state.selectedStatus != 'All')
          _filterChip(
            label: 'Status: ${state.selectedStatus}',
            onRemove: () => ref.read(bookControllerProvider.notifier).setSelectedStatus('All'),
          ),
        if (state.searchQuery.isNotEmpty)
          _filterChip(
            label: 'Search: "${state.searchQuery}"',
            onRemove: () {
              _searchController.clear();
              ref.read(bookControllerProvider.notifier).setSearchQuery('');
            },
          ),
        AbmPressable(
          onTap: resetAll,
          semanticLabel: 'Reset all filters',
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: AbmTokens.s4),
            child: Text('Reset All',
                style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  Widget _filterChip({IconData? icon, required String label, required VoidCallback onRemove}) {
    return AbmPressable(
      onTap: onRemove,
      semanticLabel: 'Remove $label',
      borderRadius: AbmTokens.brFull,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s4),
        decoration: const BoxDecoration(color: AbmTokens.fill, borderRadius: AbmTokens.brFull),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: AbmTokens.muted),
              const SizedBox(width: AbmTokens.s4),
            ],
            Text(label, style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w600)),
            const SizedBox(width: AbmTokens.s4),
            const Icon(LucideIcons.x, size: 13, color: AbmTokens.muted),
          ],
        ),
      ),
    );
  }

  // ── Empty state ───────────────────────────────────────────────────────────

  Widget _buildEmptyState(bool hasFilter) {
    if (hasFilter) {
      return AbmEmpty(
        icon: LucideIcons.bookX,
        title: 'No matching books found',
        message: 'Try clearing the search query or adjusting your class filter.',
        actionLabel: 'Clear Filters',
        onAction: () {
          _searchController.clear();
          final n = ref.read(bookControllerProvider.notifier);
          n.setSearchQuery('');
          n.setSelectedGrade('All');
          n.setSelectedSubject('All');
          n.setSelectedStatus('All');
        },
      );
    }
    return AbmEmpty(
      icon: LucideIcons.bookX,
      title: 'No books in inventory yet',
      message: 'Start by linking books with classes, pricing, or import in bulk using CSV / Excel.',
      actionLabel: 'Add Book to Class',
      onAction: () => _openAddBookDialog(),
    );
  }

  // ── Grid view ─────────────────────────────────────────────────────────────

  Widget _buildGridView(List<BookModel> books) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = 1;
        if (constraints.maxWidth > 1150) {
          crossAxisCount = 3;
        } else if (constraints.maxWidth > 700) {
          crossAxisCount = 2;
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: books.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: AbmTokens.s16,
            mainAxisSpacing: AbmTokens.s16,
            mainAxisExtent: 220,
          ),
          itemBuilder: (context, index) {
            final book = books[index];
            return _BookCard(
              book: book,
              onEdit: () => _openEditBookDialog(book),
              onDelete: () => _confirmDeleteBook(book),
            );
          },
        );
      },
    );
  }

  // ── Table view ────────────────────────────────────────────────────────────

  Widget _buildTableView(List<BookModel> books) {
    return Container(
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(AbmTokens.fill),
          headingTextStyle: AbmType.tiny.copyWith(fontWeight: FontWeight.w700, color: AbmTokens.muted),
          dataTextStyle: AbmType.body,
          dividerThickness: 1,
          columns: const [
            DataColumn(label: Text('#')),
            DataColumn(label: Text('Code')),
            DataColumn(label: Text('Book Title')),
            DataColumn(label: Text('Linked Class')),
            DataColumn(label: Text('Subject')),
            DataColumn(label: Text('Price')),
            DataColumn(label: Text('Stock')),
            DataColumn(label: Text('Total Value')),
            DataColumn(label: Text('Status')),
            DataColumn(label: Text('Actions')),
          ],
          rows: books.asMap().entries.map((entry) {
            final idx = entry.key + 1;
            final b = entry.value;
            return DataRow(
              cells: [
                DataCell(Text('$idx')),
                DataCell(Text(b.bookCode.isNotEmpty ? b.bookCode : '-', style: AbmType.name)),
                DataCell(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(b.title, style: AbmType.name),
                      if (b.author.isNotEmpty) Text('by ${b.author}', style: AbmType.tiny),
                    ],
                  ),
                ),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 3),
                    decoration: const BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: AbmTokens.br8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.graduationCap, size: 12, color: AbmTokens.brand),
                        const SizedBox(width: AbmTokens.s4),
                        Text(b.grade,
                            style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                DataCell(Text(b.subject)),
                DataCell(Text(sar(b.price, decimals: 2), style: AbmType.name.copyWith(color: AbmTokens.brand))),
                DataCell(Text('${b.stockQuantity}')),
                DataCell(Text(sar(b.totalValue, decimals: 2), style: AbmType.name)),
                DataCell(AbmStatusPill(label: b.status, color: _stockColor(b))),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(LucideIcons.edit2, size: 16, color: AbmTokens.ink),
                        tooltip: 'Edit',
                        onPressed: () => _openEditBookDialog(b),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.trash2, size: 16, color: AbmTokens.danger),
                        tooltip: 'Delete',
                        onPressed: () => _confirmDeleteBook(b),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ── Metric Tile ───────────────────────────────────────────────────────────────

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AbmTokens.s16),
      decoration: BoxDecoration(
        color: AbmTokens.canvas,
        borderRadius: AbmTokens.br12,
        border: Border.all(color: AbmTokens.hairline),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AbmTokens.s12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: AbmTokens.br8,
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(value, style: AbmType.section, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle, style: AbmType.tiny, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Book Card ─────────────────────────────────────────────────────────────────

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.onEdit,
    required this.onDelete,
  });

  final BookModel book;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            // Top Row: Code Pill, Linked Class Tag, Status and Menu
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AbmTokens.s4,
                    runSpacing: AbmTokens.s4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (book.bookCode.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AbmTokens.fill,
                            borderRadius: AbmTokens.br8,
                            border: Border.all(color: AbmTokens.hairline),
                          ),
                          child: Text(
                            book.bookCode,
                            style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s8, vertical: 2),
                        decoration: const BoxDecoration(
                          color: AbmTokens.brandSoft,
                          borderRadius: AbmTokens.br8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.graduationCap, size: 12, color: AbmTokens.brand),
                            const SizedBox(width: AbmTokens.s4),
                            Flexible(
                              child: Text(
                                book.grade,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AbmType.tiny.copyWith(color: AbmTokens.brand, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AbmTokens.s4),
                AbmStatusPill(label: book.status, color: _stockColor(book)),
                const SizedBox(width: AbmTokens.s4),
                PopupMenuButton<String>(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r8)),
                  color: AbmTokens.canvas,
                  icon: const Icon(LucideIcons.moreVertical, size: 16, color: AbmTokens.muted),
                  onSelected: (val) {
                    if (val == 'edit') onEdit();
                    if (val == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          const Icon(LucideIcons.edit2, size: 16, color: AbmTokens.ink),
                          const SizedBox(width: AbmTokens.s8),
                          Text('Edit', style: AbmType.body),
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
            const SizedBox(height: AbmTokens.s8),

            // Book Title
            Text(
              book.title,
              style: AbmType.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AbmTokens.s4),

            // Author / Publisher & Subject
            Text(
              '${book.subject}${book.author.isNotEmpty ? " • by ${book.author}" : ""}',
              style: AbmType.secondary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            const AbmHairline(),
            const SizedBox(height: AbmTokens.s8),

            // Bottom: Price and Stock Quantity
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Price', style: AbmType.tiny),
                    Text(
                      sar(book.price, decimals: 2),
                      style: AbmType.name.copyWith(color: AbmTokens.brand),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Stock', style: AbmType.tiny),
                    Text('${book.stockQuantity} pcs', style: AbmType.name),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
