import 'dart:convert';
import 'package:abm_madrasa/core/utils/money.dart';
import 'package:abm_madrasa/features/books/presentation/book_controller.dart';
import 'package:abm_madrasa/features/books/presentation/widgets/book_csv_exporter.dart';
import 'package:abm_madrasa/features/students/presentation/classroom_controller.dart';
import 'package:abm_madrasa/shared/ui/abm_components.dart';
import 'package:abm_madrasa/shared/ui/abm_tokens.dart';
import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

class BookImportDialog extends ConsumerStatefulWidget {
  const BookImportDialog({super.key});

  @override
  ConsumerState<BookImportDialog> createState() => _BookImportDialogState();
}

class _BookImportRow {
  _BookImportRow({
    required this.title,
    this.bookCode = '',
    this.isbn = '',
    this.subject = 'General',
    this.grade = 'All',
    this.price = 0.0,
    this.stockQuantity = 0,
    this.author = '',
    this.publisher = '',
    this.description = '',
    this.isValid = true,
    this.validationError = '',
  });

  String title;
  String bookCode;
  String isbn;
  String subject;
  String grade;
  double price;
  int stockQuantity;
  String author;
  String publisher;
  String description;
  bool isValid;
  String validationError;

  Map<String, dynamic> toMap() => {
        'title': title,
        'bookCode': bookCode,
        'isbn': isbn,
        'subject': subject,
        'grade': grade,
        'price': price,
        'stockQuantity': stockQuantity,
        'author': author,
        'publisher': publisher,
        'description': description,
      };
}

class _BookImportDialogState extends ConsumerState<BookImportDialog> {
  String? _pickedFileName;
  List<_BookImportRow> _parsedRows = [];
  bool _isParsing = false;
  bool _isImporting = false;
  String? _parsingError;

  Future<void> _pickFile() async {
    setState(() {
      _isParsing = true;
      _parsingError = null;
    });

    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls', 'csv'],
      );

      if (picked.isEmpty) {
        setState(() => _isParsing = false);
        return;
      }

      final file = picked.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        setState(() {
          _isParsing = false;
          _parsingError = 'Failed to read file content.';
        });
        return;
      }

      _pickedFileName = file.name;
      final isXlsx = (file.extension ?? '').toLowerCase().contains('xls') ||
          file.name.toLowerCase().endsWith('.xlsx') ||
          file.name.toLowerCase().endsWith('.xls');

      final List<List<String>> table = isXlsx
          ? _readExcel(bytes)
          : Csv(dynamicTyping: false, skipEmptyLines: true)
              .decode(
                utf8
                    .decode(bytes, allowMalformed: true)
                    .replaceAll('\r\n', '\n')
                    .replaceAll('\r', '\n'),
              )
              .map((row) => row.map((cell) => cell?.toString().trim() ?? '').toList())
              .toList();

      _processTable(table);
    } catch (e) {
      setState(() {
        _isParsing = false;
        _parsingError = 'Could not parse file: $e';
      });
    }
  }

  List<List<String>> _readExcel(List<int> bytes) {
    final excel = xls.Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) return const [];
    final sheet = excel.tables[excel.tables.keys.first]!;
    return sheet.rows
        .map((row) => row.map((cell) => cell?.value?.toString().trim() ?? '').toList())
        .toList();
  }

  void _processTable(List<List<String>> table) {
    if (table.length < 2) {
      setState(() {
        _isParsing = false;
        _parsingError = 'The file must contain a header row and at least one data row.';
      });
      return;
    }

    final headerRow = table.first.map(_normalizeHeader).toList();
    final headerIndex = <String, int>{};
    for (var i = 0; i < headerRow.length; i++) {
      final key = _headerToKey(headerRow[i]);
      if (key != null && !headerIndex.containsKey(key)) {
        headerIndex[key] = i;
      }
    }

    if (!headerIndex.containsKey('title')) {
      setState(() {
        _isParsing = false;
        _parsingError = 'Could not find a "Title" or "Book Name" column in the header.';
      });
      return;
    }

    final rows = <_BookImportRow>[];

    for (var r = 1; r < table.length; r++) {
      final cells = table[r];
      if (cells.every((c) => c.trim().isEmpty)) continue;

      String getVal(String key) {
        final idx = headerIndex[key];
        if (idx == null || idx >= cells.length) return '';
        return cells[idx].trim();
      }

      final title = getVal('title');
      if (title.isEmpty) continue;

      final rawPrice = getVal('price').replaceAll(RegExp(r'[^0-9.]'), '');
      final price = double.tryParse(rawPrice) ?? 0.0;

      final rawStock = getVal('stockQuantity').replaceAll(RegExp(r'[^0-9]'), '');
      final stock = int.tryParse(rawStock) ?? 0;

      rows.add(
        _BookImportRow(
          title: title,
          bookCode: getVal('bookCode'),
          isbn: getVal('isbn'),
          subject: getVal('subject').isNotEmpty ? getVal('subject') : 'General',
          grade: getVal('grade').isNotEmpty ? getVal('grade') : 'All',
          price: price,
          stockQuantity: stock,
          author: getVal('author'),
          publisher: getVal('publisher'),
          description: getVal('description'),
          isValid: title.isNotEmpty,
          validationError: title.isEmpty ? 'Title is missing' : '',
        ),
      );
    }

    setState(() {
      _isParsing = false;
      _parsedRows = rows;
      if (rows.isEmpty) {
        _parsingError = 'No valid book records could be found in the file.';
      }
    });
  }

  static String _normalizeHeader(String h) =>
      h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String? _headerToKey(String h) {
    const map = {
      'title': 'title',
      'booktitle': 'title',
      'bookname': 'title',
      'name': 'title',
      'book': 'title',
      'bookcode': 'bookCode',
      'code': 'bookCode',
      'itemcode': 'bookCode',
      'sku': 'bookCode',
      'id': 'bookCode',
      'isbn': 'isbn',
      'subject': 'subject',
      'category': 'subject',
      'grade': 'grade',
      'class': 'grade',
      'classroom': 'grade',
      'standard': 'grade',
      'price': 'price',
      'rate': 'price',
      'cost': 'price',
      'amount': 'price',
      'unitprice': 'price',
      'stock': 'stockQuantity',
      'quantity': 'stockQuantity',
      'stockquantity': 'stockQuantity',
      'qty': 'stockQuantity',
      'count': 'stockQuantity',
      'available': 'stockQuantity',
      'author': 'author',
      'writer': 'author',
      'publisher': 'publisher',
      'publication': 'publisher',
      'description': 'description',
      'notes': 'description',
      'remarks': 'description',
    };
    return map[h];
  }

  Future<void> _commitImport() async {
    final validRows = _parsedRows.where((r) => r.isValid).toList();
    if (validRows.isEmpty) return;

    setState(() => _isImporting = true);

    final classrooms = ref.read(classroomControllerProvider).value ?? [];
    final classMap = {for (final c in classrooms) c.name.toLowerCase().trim(): c.id};

    final payload = validRows.map((r) {
      final map = r.toMap();
      final clsId = classMap[r.grade.toLowerCase().trim()];
      if (clsId != null) map['classroomId'] = clsId;
      return map;
    }).toList();

    final count = await ref.read(bookControllerProvider.notifier).bulkImport(payload);

    if (!mounted) return;
    setState(() => _isImporting = false);

    if (count > 0) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Successfully imported $count books into inventory!'),
          backgroundColor: AbmTokens.success,
        ),
      );
    } else {
      final err = ref.read(bookControllerProvider).errorMessage ?? 'Import failed';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AbmTokens.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final validCount = _parsedRows.where((r) => r.isValid).length;
    final totalUnits = _parsedRows.fold<int>(0, (s, r) => s + r.stockQuantity);
    final totalValue = _parsedRows.fold<double>(0.0, (s, r) => s + (r.price * r.stockQuantity));

    return Dialog(
      backgroundColor: AbmTokens.canvas,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AbmTokens.r20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(AbmTokens.s24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AbmTokens.s8),
                    decoration: const BoxDecoration(
                      color: AbmTokens.brandSoft,
                      borderRadius: AbmTokens.br8,
                    ),
                    child: const Icon(LucideIcons.fileSpreadsheet, color: AbmTokens.brand, size: 22),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Import Books from CSV or Excel', style: AbmType.section),
                        const SizedBox(height: 2),
                        Text(
                          'Upload .csv or .xlsx spreadsheet with book titles, pricing, and stock',
                          style: AbmType.secondary,
                        ),
                      ],
                    ),
                  ),
                  AbmButton(
                    label: 'Sample Template',
                    kind: AbmButtonKind.text,
                    icon: LucideIcons.download,
                    onPressed: () => BookCsvExporter.downloadSampleTemplate(context),
                  ),
                  const SizedBox(width: AbmTokens.s8),
                  AbmIconButton(
                    icon: LucideIcons.x,
                    tooltip: 'Close',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AbmTokens.s16),
              const AbmHairline(),
              const SizedBox(height: AbmTokens.s16),

              // Upload Box
              AbmPressable(
                onTap: _isParsing || _isImporting ? null : _pickFile,
                borderRadius: AbmTokens.br12,
                semanticLabel: 'Choose CSV or Excel file',
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: AbmTokens.s24, horizontal: AbmTokens.s16),
                  decoration: BoxDecoration(
                    color: AbmTokens.fill,
                    borderRadius: AbmTokens.br12,
                    border: Border.all(
                      color: AbmTokens.brand.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    children: [
                      if (_isParsing) ...[
                        const SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: AbmTokens.brand),
                        ),
                        const SizedBox(height: AbmTokens.s12),
                        Text('Reading & validating file...', style: AbmType.name),
                      ] else ...[
                        Icon(
                          _pickedFileName != null ? LucideIcons.checkCircle2 : LucideIcons.uploadCloud,
                          size: 36,
                          color: AbmTokens.brand,
                        ),
                        const SizedBox(height: AbmTokens.s8),
                        Text(
                          _pickedFileName ?? 'Click to choose CSV or Excel (.xlsx) file',
                          style: AbmType.name.copyWith(
                            color: _pickedFileName != null ? AbmTokens.brand : AbmTokens.ink,
                          ),
                        ),
                        const SizedBox(height: AbmTokens.s4),
                        Text(
                          'Supported columns: Title, Code, Grade, Subject, Price, Stock, Author, Publisher',
                          style: AbmType.secondary,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              if (_parsingError != null) ...[
                const SizedBox(height: AbmTokens.s12),
                Container(
                  padding: const EdgeInsets.all(AbmTokens.s12),
                  decoration: BoxDecoration(
                    color: AbmTokens.dangerSoft,
                    borderRadius: AbmTokens.br8,
                    border: Border.all(color: AbmTokens.danger.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.alertTriangle, color: AbmTokens.danger, size: 18),
                      const SizedBox(width: AbmTokens.s12),
                      Expanded(
                        child: Text(
                          _parsingError!,
                          style: AbmType.secondary.copyWith(color: AbmTokens.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (_parsedRows.isNotEmpty) ...[
                const SizedBox(height: AbmTokens.s16),
                // Summary preview bar
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
                  decoration: const BoxDecoration(
                    color: AbmTokens.brandSoft,
                    borderRadius: AbmTokens.br8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Detected $validCount valid book(s)',
                          style: AbmType.name.copyWith(color: AbmTokens.brand),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: AbmTokens.s8),
                      Flexible(
                        child: Text(
                          'Total Units: $totalUnits  |  Value: ${sar(totalValue, decimals: 2)}',
                          style: AbmType.tiny.copyWith(color: AbmTokens.ink, fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AbmTokens.s12),

                // Table preview — flat, hairline-separated
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: AbmTokens.hairline),
                      borderRadius: AbmTokens.br8,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      itemCount: _parsedRows.length,
                      separatorBuilder: (context, index) => const AbmHairline(),
                      itemBuilder: (context, index) {
                        final item = _parsedRows[index];
                        return _PreviewRow(item: item, index: index);
                      },
                    ),
                  ),
                ),
              ] else if (_parsingError == null && !_isParsing) ...[
                const Spacer(),
              ],

              const SizedBox(height: AbmTokens.s16),
              const AbmHairline(),
              const SizedBox(height: AbmTokens.s16),

              // Bottom Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AbmButton(
                    label: 'Cancel',
                    kind: AbmButtonKind.secondary,
                    onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: AbmTokens.s12),
                  AbmButton(
                    label: _isImporting ? 'Importing…' : 'Import $validCount Books',
                    icon: _isImporting ? null : LucideIcons.save,
                    onPressed: _parsedRows.isEmpty || validCount == 0 || _isImporting
                        ? null
                        : _commitImport,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A single flat, hairline-separated preview row for a parsed import record.
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.item, required this.index});

  final _BookImportRow item;
  final int index;

  @override
  Widget build(BuildContext context) {
    final accent = item.isValid ? AbmTokens.brand : AbmTokens.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AbmTokens.s12, vertical: AbmTokens.s8),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            child: Text('${index + 1}', style: AbmType.badge),
          ),
          const SizedBox(width: AbmTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(item.title, style: AbmType.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  'Grade: ${item.grade} • Subject: ${item.subject}${item.bookCode.isNotEmpty ? " • Code: ${item.bookCode}" : ""}',
                  style: AbmType.tiny,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AbmTokens.s12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                sar(item.price, decimals: 2),
                style: AbmType.name.copyWith(color: AbmTokens.brand),
              ),
              Text('${item.stockQuantity} in stock', style: AbmType.tiny),
            ],
          ),
        ],
      ),
    );
  }
}
