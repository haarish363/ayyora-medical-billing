import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../models/models.dart';

/// Builds and reads the inward (bulk stock) Excel file.
///
/// The template keeps the columns the app stores: medicine, code, batch, HSN,
/// expiry, quantity, free units, GST % and selling price. Sheets in supplier
/// invoice layout (with extra columns such as S.No, Rate or Amount) can still
/// be uploaded; HSN and GST % are saved, while invoice-only columns are ignored.
class ExcelService {
  static const List<String> headers = [
    'Medicine Name',
    'Tablet Code',
    'Batch No',
    'HSN',
    'Expiry (MM/YY)',
    'Qty',
    'Free',
    'GST %',
    'Price (MRP)',
  ];

  /// Column indexes in [headers] that are pre-formatted as Text.
  static const int _hsnColumn = 3;
  static const int _expiryColumn = 4;

  /// Rows below the header whose HSN and Expiry cells are pre-formatted as
  /// Text, so Excel keeps `05/28` as typed instead of turning it into a date
  /// with the current year and keeps HSN codes like `0401` intact.
  static const int _textFormattedRows = 500;

  /// Creates the downloadable inward template.
  static Uint8List buildInwardTemplate() {
    final excel = Excel.createExcel();
    final sheet = excel['Sheet1'];

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.white,
      backgroundColorHex: ExcelColor.fromHexString('FF0F766E'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    for (var col = 0; col < headers.length; col++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
        TextCellValue(headers[col]),
        cellStyle: headerStyle,
      );
    }
    const widths = <double>[36, 16, 16, 14, 18, 8, 8, 10, 14];
    for (var col = 0; col < widths.length; col++) {
      sheet.setColumnWidth(col, widths[col]);
    }

    // Text format keeps "05/28" as typed and HSN codes like "0401" intact.
    final textStyle = CellStyle(numberFormat: NumFormat.standard_49);
    for (var row = 1; row <= _textFormattedRows; row++) {
      for (final column in const [_hsnColumn, _expiryColumn]) {
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row),
          null,
          cellStyle: textStyle,
        );
      }
    }

    final help = excel['Instructions'];
    help.setColumnWidth(0, 110);
    const notes = [
      'INWARD BULK UPLOAD - HOW TO USE',
      '',
      '1. Fill the "Sheet1" tab. Do not change the header row.',
      '2. Medicine Name is required. Give the full medicine name exactly as you bill it.',
      '3. Tablet Code is optional but recommended. It is shown on the bill search '
          'and lets you find tablets by code.',
      '4. Batch No is optional. It is saved on the tablet and shown in stock.',
      '5. HSN is optional. Enter the HSN/SAC code like 30049099. '
          'The column is text-formatted so leading zeros are kept.',
      '6. Expiry is optional. Type MM/YY like 05/28 (May 2028). '
          'YYYY-MM-DD like 2028-05-31 also works. The column is text-formatted.',
      '7. Qty is the number of units received. It is ADDED to current stock.',
      '8. Free is optional. Free units on the invoice are added to stock too '
          '(Qty + Free).',
      '9. GST % is optional (0 to 100, like 5 or 12). It is saved on the tablet '
          'for reference; bill totals are not changed by GST.',
      '10. Price (MRP) is the selling price per unit. Leave 0 to keep the existing price.',
      '11. Save the file as .xlsx and upload it from the Inward screen.',
      '',
      'SUPPLIER INVOICE SHEETS',
      'A sheet in supplier invoice layout also works. These headers are recognised: '
          'Description & Packing / Medicine Name, HSN/SAC, Batch No, Exp / Expiry, '
          'Qty, Free, Rate, MRP, GST %.',
      'MRP is used as the selling price. If there is no MRP column, Price is used, '
          'then Rate. HSN and GST % are saved on the tablet. S.No, Amount and other '
          'invoice-only columns are ignored.',
      '',
      'If a tablet code or name already exists, its stock is increased and its',
      'code, price, batch, HSN, GST % and expiry are updated when the sheet has a value.',
      'If it is new, a new tablet row is created.',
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
        .map((cell) => _normalizeHeader(_cellText(cell?.value)))
        .toList();

    final nameCol = _findColumn(
      header,
      exact: const [
        'tablet name',
        'product name',
        'medicine name',
        'item name',
        'name',
        'description',
        'description packing',
        'description and packing',
        'particulars',
        'particular',
        'product',
        'medicine',
        'tablet',
      ],
      contains: const ['name', 'description', 'particular', 'medicine'],
    );
    final codeCol = _findColumn(
      header,
      exact: const [
        'tablet code',
        'product code',
        'item code',
        'code',
        'sku',
        'barcode',
      ],
      contains: const ['code'],
    );
    final batchCol = _findColumn(
      header,
      exact: const [
        'batch',
        'batch no',
        'batch number',
        'batchno',
        'b no',
        'bno',
      ],
      contains: const ['batch'],
    );
    final hsnCol = _findColumn(
      header,
      exact: const [
        'hsn',
        'hsn sac',
        'hsn code',
        'hsn no',
        'hsn number',
        'hsn sac code',
      ],
      contains: const ['hsn'],
      exclude: const ['amount', 'amt'],
    );
    final gstCol = _findColumn(
      header,
      exact: const [
        'gst',
        'gst rate',
        'gst percent',
        'gst percentage',
        'gst pct',
        'tax',
        'tax rate',
        'tax percent',
        'tax percentage',
        'tax pct',
        'igst',
        'igst rate',
        'igst percent',
        'igst percentage',
        'igst pct',
      ],
      contains: const ['gst', 'tax rate', 'tax percent', 'tax pct', 'igst'],
      exclude: const [
        'gstin',
        'gst no',
        'gst number',
        'gst amount',
        'gst amt',
        'total gst',
        'taxable',
        'amount',
        'amt',
      ],
    );
    final expiryCol = _findColumn(
      header,
      exact: const [
        'expiry',
        'exp',
        'exp date',
        'expiry date',
        'exp dt',
        'expdt',
        'expiration',
        'expiration date',
        'expiry mm yy',
        'expiry yyyy mm dd',
      ],
      contains: const ['expiry', 'exp date', 'exp dt', 'expiration', 'exp '],
    );
    final qtyCol = _findColumn(
      header,
      exact: const [
        'qty',
        'quantity',
        'qty received',
        'received qty',
        'stock',
        'inward qty',
        'qty in',
        'quantity received',
      ],
      contains: const ['qty', 'quantity'],
      exclude: const ['free'],
    );
    final freeCol = _findColumn(
      header,
      exact: const [
        'free',
        'free qty',
        'free quantity',
        'fqty',
        'free of cost',
        'foc',
      ],
      contains: const ['free'],
    );

    // Selling price columns in priority order. Supplier invoices have both
    // Rate (purchase rate) and MRP (selling price); MRP must win.
    final mrpCol = _findColumn(
      header,
      exact: const [
        'mrp',
        'price mrp',
        'mrp price',
        'mrp rs',
        'mrp inr',
        'm r p',
        'maximum retail price',
        'mrp per unit',
      ],
      contains: const ['mrp', 'maximum retail'],
    );
    final priceCol = _findColumn(
      header,
      exact: const [
        'price',
        'selling price',
        'sale price',
        'unit price',
        'price per unit',
        'unit selling price',
        'selling price per unit',
        'retail price',
      ],
      contains: const ['price'],
      exclude: const ['mrp', 'purchase', 'cost', 'gst', 'tax'],
    );
    final rateCol = _findColumn(
      header,
      exact: const [
        'rate',
        'unit rate',
        'sale rate',
        'selling rate',
        'rate per unit',
        'p rate',
        'purchase rate',
        'ptr',
      ],
      contains: const ['rate'],
      exclude: const ['gst', 'tax'],
    );
    final priceCols = <int>{
      if (mrpCol >= 0) mrpCol,
      if (priceCol >= 0) priceCol,
      if (rateCol >= 0) rateCol,
    }.toList();

    if (nameCol < 0 || qtyCol < 0) {
      throw Exception('The columns "Medicine Name" and "Qty" are required. '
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
      final hsn = _normalizeHsn(at(hsnCol));
      final gstText = at(gstCol);
      var priceText = '';
      for (final column in priceCols) {
        final candidate = at(column);
        if (candidate.trim().isNotEmpty) {
          priceText = candidate;
          break;
        }
      }
      final qtyText = at(qtyCol);
      final freeText = at(freeCol);
      final expiryText = at(expiryCol);

      if (name.isEmpty &&
          code.isEmpty &&
          batch.isEmpty &&
          hsn.isEmpty &&
          gstText.isEmpty &&
          priceText.isEmpty &&
          qtyText.isEmpty &&
          freeText.isEmpty &&
          expiryText.isEmpty) {
        continue;
      }

      String? error;
      if (name.isEmpty) {
        error = 'Medicine Name is empty';
      }

      final gst = _parseGst(gstText);
      if (error == null && gstText.trim().isNotEmpty && gst == null) {
        error = 'GST % must be a number between 0 and 100';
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

      final free = _parseQty(freeText);
      if (error == null && free == null) {
        error = 'Free quantity must be a whole number';
      }
      if (error == null && free! < 0) {
        error = 'Free quantity cannot be negative';
      }

      final expiry = _parseExpiry(expiryText);
      if (error == null && expiryText.isNotEmpty && expiry == null) {
        error = 'Expiry must be MM/YY (like 05/28) or YYYY-MM-DD';
      }

      parsed.add(InwardRow(
        rowNumber: i + 1,
        name: name,
        code: code,
        batch: batch,
        hsn: hsn,
        gst: gst,
        price: price,
        qty: (qty ?? 0) + (free ?? 0),
        freeQty: free ?? 0,
        expiry: expiry,
        error: error,
      ));
    }

    if (parsed.isEmpty) {
      throw Exception('No medicine rows found. Fill the template below the '
          'header row and upload again.');
    }
    return parsed;
  }

  /// Creates an Excel export of the current stock list.
  static Uint8List buildStockExport(List<Product> products) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet()!;
    excel.rename(defaultSheet, 'Stock');
    final sheet = excel['Stock'];

    const header = [
      'Tablet Name',
      'Tablet Code',
      'Batch',
      'HSN',
      'Price',
      'GST %',
      'Stock',
      'Expiry',
    ];
    sheet.appendRow(header.map<CellValue?>((h) => TextCellValue(h)).toList());
    sheet.setColumnWidth(0, 34);
    sheet.setColumnWidth(1, 16);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 14);
    sheet.setColumnWidth(4, 12);
    sheet.setColumnWidth(5, 10);
    sheet.setColumnWidth(6, 12);
    sheet.setColumnWidth(7, 16);

    for (final product in products) {
      sheet.appendRow([
        TextCellValue(product.name),
        TextCellValue(product.code),
        TextCellValue(product.batch),
        TextCellValue(product.hsn),
        DoubleCellValue(product.price),
        DoubleCellValue(product.gst),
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

  static String _normalizeHeader(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  static int _findColumn(
    List<String> header, {
    required List<String> exact,
    List<String> contains = const [],
    List<String> exclude = const [],
  }) {
    bool excluded(String value) => exclude.any((word) => value.contains(word));

    for (var i = 0; i < header.length; i++) {
      if (!excluded(header[i]) && exact.contains(header[i])) return i;
    }
    for (var i = 0; i < header.length; i++) {
      final value = header[i];
      if (value.isEmpty || excluded(value)) continue;
      if (contains.any((word) => value.contains(word))) return i;
    }
    return -1;
  }

  static String _cellText(CellValue? value) {
    if (value == null) return '';
    if (value is TextCellValue) return (value.value.text ?? '').trim();
    if (value is DateCellValue) {
      return _isoDate(value.year, value.month, value.day);
    }
    if (value is DateTimeCellValue) {
      return _isoDate(value.year, value.month, value.day);
    }
    return value.toString().trim();
  }

  static double _parseNumber(String raw) {
    if (raw.trim().isEmpty) return 0;
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
    return double.tryParse(cleaned) ?? 0;
  }

  /// HSN cells are stored as text. Excel may hand back numeric cells as
  /// `30043900.0`, so drop a trailing `.0` while keeping text codes as typed.
  static String _normalizeHsn(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return '';
    final numeric = RegExp(r'^(\d+)\.0+$').firstMatch(text);
    return numeric == null ? text : numeric.group(1)!;
  }

  /// Returns null for a blank GST cell (keep any stored GST %) or a number
  /// from 0 to 100. Invalid input also returns null; callers check whether
  /// the cell was non-empty to report the validation error.
  static double? _parseGst(String raw) {
    final text = raw.trim().replaceAll('%', '').trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    if (value == null || !value.isFinite || value < 0 || value > 100) {
      return null;
    }
    return value;
  }

  static int? _parseQty(String raw) {
    if (raw.trim().isEmpty) return 0;
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.\-]'), '');
    final value = double.tryParse(cleaned);
    if (value == null || value != value.roundToDouble()) return null;
    return value.toInt();
  }

  /// Normalises expiry input to `YYYY-MM-DD` or `YYYY-MM`.
  ///
  /// Accepts real Excel dates, `YYYY-MM-DD`, `DD/MM/YYYY`, `MM/YY`
  /// (supplier invoice style, e.g. `05/28` = May 2028), `MM/YYYY` and
  /// `May-28` / `May 2028`.
  static String? _parseExpiry(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final ymd = RegExp(r'^(\d{4})[\-/.](\d{1,2})(?:[\-/.](\d{1,2}))?$')
        .firstMatch(text);
    if (ymd != null) {
      final year = int.parse(ymd.group(1)!);
      final month = int.parse(ymd.group(2)!);
      final dayRaw = ymd.group(3);
      if (month < 1 || month > 12) return null;
      if (dayRaw == null) {
        return '${year.toString().padLeft(4, '0')}-'
            '${month.toString().padLeft(2, '0')}';
      }
      return _isoDateOrNull(year, month, int.parse(dayRaw));
    }

    final dmy =
        RegExp(r'^(\d{1,2})[\-/.](\d{1,2})[\-/.](\d{2,4})$').firstMatch(text);
    if (dmy != null) {
      final day = int.parse(dmy.group(1)!);
      final month = int.parse(dmy.group(2)!);
      final year = _expandYear(int.parse(dmy.group(3)!));
      return _isoDateOrNull(year, month, day);
    }

    final my = RegExp(r'^(\d{1,2})[\-/.](\d{2}|\d{4})$').firstMatch(text);
    if (my != null) {
      final month = int.parse(my.group(1)!);
      final year = _expandYear(int.parse(my.group(2)!));
      if (month < 1 || month > 12 || year < 1000 || year > 9999) return null;
      return '${year.toString().padLeft(4, '0')}-'
          '${month.toString().padLeft(2, '0')}';
    }

    final named =
        RegExp(r'^([A-Za-z]{3,9})[\s\-/.,]*(\d{2}|\d{4})$').firstMatch(text);
    if (named != null) {
      final month = _months[named.group(1)!.toLowerCase()];
      if (month == null) return null;
      final year = _expandYear(int.parse(named.group(2)!));
      if (year < 1000 || year > 9999) return null;
      return '${year.toString().padLeft(4, '0')}-'
          '${month.toString().padLeft(2, '0')}';
    }
    return null;
  }

  static int _expandYear(int year) => year < 100 ? 2000 + year : year;

  static String? _isoDateOrNull(int year, int month, int day) {
    if (year < 1000 || year > 9999) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return _isoDate(year, month, day);
  }

  static String _isoDate(int year, int month, int day) =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  static const Map<String, int> _months = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };
}
