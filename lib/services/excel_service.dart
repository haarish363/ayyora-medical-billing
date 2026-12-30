import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../models/models.dart';

/// Builds and reads the inward (bulk stock) Excel file.
class ExcelService {
  static const List<String> headers = [
    'Tablet Name',
    'Tablet Code',
    'Batch',
    'Price',
    'Quantity',
    'Expiry (YYYY-MM-DD)',
  ];

  /// Creates the downloadable inward template.
  static Uint8List buildInwardTemplate() {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];

    sheet.appendRow(headers.map<CellValue?>((h) => TextCellValue(h)).toList());
    sheet.setColumnWidth(0, 34);
    sheet.setColumnWidth(1, 16);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 12);
    sheet.setColumnWidth(4, 12);
    sheet.setColumnWidth(5, 22);

    final help = excel['Instructions'];
    help.setColumnWidth(0, 90);
    const notes = [
      'INWARD BULK UPLOAD - HOW TO USE',
      '',
      '1. Fill the "Sheet1" tab. Do not change the header row.',
      '2. Tablet Name is required. Give the full tablet name exactly as you bill it.',
      '3. Tablet Code is optional but recommended. It is shown on the bill search '
          'and lets you find tablets by code.',
      '4. Price is the selling price per tablet. Leave 0 to keep the existing price.',
      '5. Quantity is the number of tablets received. It is ADDED to current stock.',
      '6. Expiry is optional. Use YYYY-MM-DD (example: 2027-08-31).',
      '7. Save the file as .xlsx and upload it from the Inward screen.',
      '',
      'If a tablet code or name already exists, its stock is increased and its',
      'code/price/batch are updated. If it is new, a new tablet row is created.',
      '',
      'Only the first sheet is read when uploading.',
    ];
    for (final note in notes) {
      help.appendRow([TextCellValue(note)]);
    }

    final bytes = excel.encode();
    if (bytes == null) {
      throw Exception('Could not generate the Excel template');
    }
    return Uint8List.fromList(bytes);
  }

  /// Reads the filled template. Invalid rows are returned with an error so the
  /// UI can show them and still import the valid rows.
  static List<InwardRow> parseInward(List<int> bytes) {
    final Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (_) {
      throw Exception('This is not a valid .xlsx file. Use the downloaded '
          'template and save it as Excel Workbook (.xlsx).');
    }
    if (excel.tables.isEmpty) {
      throw Exception('The Excel file has no sheets');
    }

    final sheet = excel.tables.values.first;
    final rows = sheet.rows;
    if (rows.isEmpty) {
      throw Exception('The Excel file is empty');
    }

    final header = rows.first
        .map((cell) => _cellText(cell?.value).toLowerCase().trim())
        .toList();

    int findColumn(List<String> candidates) {
      for (var i = 0; i < header.length; i++) {
        if (candidates.contains(header[i])) return i;
      }
      for (var i = 0; i < header.length; i++) {
        for (final candidate in candidates) {
          if (header[i].contains(candidate)) return i;
        }
      }
      return -1;
    }

    final nameCol = findColumn(
      ['tablet name', 'product name', 'medicine name', 'name'],
    );
    final codeCol = findColumn(
      ['tablet code', 'product code', 'item code', 'code'],
    );
    final batchCol = findColumn(['batch', 'batch no']);
    final priceCol = findColumn(['price', 'mrp', 'rate']);
    final qtyCol = findColumn(['quantity', 'qty', 'stock']);
    final expiryCol = findColumn(['expiry', 'exp date', 'expdt', 'exp']);

    if (nameCol < 0 || qtyCol < 0) {
      throw Exception('The columns "Tablet Name" and "Quantity" are required. '
          'Download the template and keep its header row unchanged.');
    }

    final parsed = <InwardRow>[];
    for (var i = 1; i < rows.length; i++) {
      final cells = rows[i];
      String at(int column) {
        if (column < 0 || column >= cells.length) return '';
        return _cellText(cells[column]?.value);
      }

      final name = at(nameCol);
      final code = at(codeCol);
      final batch = at(batchCol);
      final priceText = at(priceCol);
      final qtyText = at(qtyCol);
      final expiryText = at(expiryCol);

      if (name.isEmpty &&
          code.isEmpty &&
          batch.isEmpty &&
          priceText.isEmpty &&
          qtyText.isEmpty &&
          expiryText.isEmpty) {
        continue;
      }

      String? error;
      if (name.isEmpty) {
        error = 'Tablet Name is empty';
      }

      final price = _parseNumber(priceText);
      if (error == null && price < 0) {
        error = 'Price cannot be negative';
      }

      final qty = _parseQty(qtyText);
      if (error == null && qty == null) {
        error = 'Quantity must be a whole number';
      }
      if (error == null && qty! < 0) {
        error = 'Quantity cannot be negative';
      }

      final expiry = _parseDate(expiryText);
      if (error == null && expiryText.isNotEmpty && expiry == null) {
        error = 'Expiry must be YYYY-MM-DD (or a real Excel date)';
      }

      parsed.add(InwardRow(
        rowNumber: i + 1,
        name: name,
        code: code,
        batch: batch,
        price: price,
        qty: qty ?? 0,
        expiry: expiry == null ? null : _isoDate(expiry),
        error: error,
      ));
    }

    if (parsed.isEmpty) {
      throw Exception('No tablet rows found. Fill the template below the '
          'header row and upload again.');
    }
    return parsed;
  }

  /// Creates an Excel export of the current stock list.
  static Uint8List buildStockExport(List<Product> products) {
    final excel = Excel.createExcel();
    final sheet = excel['Stock'];

    final header = [
      'Tablet Name',
      'Tablet Code',
      'Batch',
      'Price',
      'Stock',
      'Expiry',
    ];
    sheet.appendRow(header.map<CellValue?>((h) => TextCellValue(h)).toList());
    sheet.setColumnWidth(0, 34);
    sheet.setColumnWidth(1, 16);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 12);
    sheet.setColumnWidth(4, 12);
    sheet.setColumnWidth(5, 16);

    for (final product in products) {
      sheet.appendRow([
        TextCellValue(product.name),
        TextCellValue(product.code),
        TextCellValue(product.batch),
        DoubleCellValue(product.price),
        IntCellValue(product.stock),
        TextCellValue(product.expiry ?? ''),
      ]);
    }

    final bytes = excel.encode();
    if (bytes == null) {
      throw Exception('Could not export the stock list');
    }
    return Uint8List.fromList(bytes);
  }

  static String _cellText(CellValue? value) {
    if (value == null) return '';
    if (value is TextCellValue) return (value.value.text ?? '').trim();
    if (value is DateCellValue) {
      return '${value.year.toString().padLeft(4, '0')}-'
          '${value.month.toString().padLeft(2, '0')}-'
          '${value.day.toString().padLeft(2, '0')}';
    }
    return value.toString().trim();
  }

  static double _parseNumber(String raw) {
    if (raw.trim().isEmpty) return 0;
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  static int? _parseQty(String raw) {
    if (raw.trim().isEmpty) return 0;
    final cleaned = raw.replaceAll(RegExp(r'[^0-9\-]'), '');
    return int.tryParse(cleaned);
  }

  static DateTime? _parseDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;

    final match =
        RegExp(r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})$').firstMatch(text);
    if (match == null) return null;

    var day = int.parse(match.group(1)!);
    var month = int.parse(match.group(2)!);
    var year = int.parse(match.group(3)!);
    if (year < 100) year += 2000;
    if (day > 12 && month <= 12) {
      // dd/MM/yyyy already
    }
    if (month > 12) return null;
    return DateTime(year, month, day);
  }

  static String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
