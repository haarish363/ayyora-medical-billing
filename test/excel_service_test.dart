import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medic_billing/models/models.dart';
import 'package:medic_billing/services/excel_service.dart';

Uint8List _xlsx(List<List<CellValue?>> rows) {
  final excel = Excel.createExcel();
  final sheet = excel['Sheet1'];
  for (final row in rows) {
    sheet.appendRow(row);
  }
  final bytes = excel.encode();
  if (bytes == null) throw StateError('Could not encode test workbook');
  return Uint8List.fromList(bytes);
}

List<CellValue?> _textRow(List<Object> values) => values
    .map<CellValue?>(
        (value) => value is CellValue ? value : TextCellValue(value.toString()))
    .toList();

List<CellValue?> _row(List<Object> values) => _textRow(values);

void main() {
  group('inward template', () {
    test('has the stored columns and keeps expiry as text', () {
      final bytes = ExcelService.buildInwardTemplate();
      final excel = Excel.decodeBytes(bytes);
      final sheet = excel.tables.values.first;
      final header = [
        for (final cell in sheet.rows.first)
          if (cell?.value is TextCellValue)
            (cell!.value as TextCellValue).value.text
          else
            cell?.value?.toString(),
      ];

      expect(header, ExcelService.headers);
      expect(ExcelService.headers, [
        'Medicine Name',
        'Tablet Code',
        'Batch No',
        'HSN',
        'Expiry (MM/YY)',
        'Qty',
        'Free',
        'GST %',
        'Price (MRP)',
      ]);
      expect(excel.tables.containsKey('Instructions'), isTrue);
      // Empty template still reports that rows are needed.
      expect(
        () => ExcelService.parseInward(bytes),
        throwsA(predicate((e) => '$e'.contains('No medicine rows found'))),
      );
    });
  });

  group('inward parsing', () {
    test('old template columns still work', () {
      final bytes = _xlsx([
        _row([
          'Tablet Name',
          'Tablet Code',
          'Batch',
          'Price',
          'Quantity',
          'Expiry (YYYY-MM-DD)',
        ]),
        _row(['Paracetamol 650mg', 'P650', 'B1', '2.5', '10', '2027-08-31']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.isValid, isTrue);
      expect(row.name, 'Paracetamol 650mg');
      expect(row.code, 'P650');
      expect(row.batch, 'B1');
      expect(row.price, 2.5);
      expect(row.qty, 10);
      expect(row.freeQty, 0);
      expect(row.expiry, '2027-08-31');
      expect(row.hsn, isEmpty);
      expect(row.gst, isNull);
    });

    test('supplier invoice layout uses MRP, adds Free and parses MM/YY', () {
      final bytes = _xlsx([
        _row([
          'S.No',
          'Description & Packing',
          'HSN/SAC',
          'Batch No',
          'Exp',
          'Qty',
          'Free',
          'Rate',
          'PD %',
          'MRP',
          'GST %',
          'Total',
        ]),
        _row([
          '1',
          'PARACIP SUSPENSION 60ml 250mg',
          '30043900',
          '1CHL6154',
          '05/28',
          '10',
          '2',
          '20.21',
          '0',
          '43.10',
          '5',
          '431.00',
        ]),
        // MRP blank: falls back to Rate. Numeric cells, not text.
        _row([
          2,
          'DOLO 650',
          '30042000',
          'DL27',
          '12/2027',
          const IntCellValue(5),
          const IntCellValue(0),
          const DoubleCellValue(30.5),
          '0',
          '',
          '5',
          const DoubleCellValue(152.5),
        ]),
        // Numeric MRP and free units.
        _row([
          3,
          'AZITHRAL 500',
          '30042010',
          'AZ01',
          '06/28',
          const IntCellValue(3),
          const IntCellValue(1),
          const DoubleCellValue(60.0),
          '0',
          const DoubleCellValue(98.5),
          '5',
          const DoubleCellValue(394.0),
        ]),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows, hasLength(3));

      final first = rows[0];
      expect(first.isValid, isTrue, reason: first.error);
      expect(first.name, 'PARACIP SUSPENSION 60ml 250mg');
      expect(first.batch, '1CHL6154');
      expect(first.hsn, '30043900');
      expect(first.gst, 5);
      expect(first.expiry, '2028-05');
      expect(first.qty, 12);
      expect(first.freeQty, 2);
      expect(first.price, 43.10);

      final second = rows[1];
      expect(second.isValid, isTrue, reason: second.error);
      expect(second.name, 'DOLO 650');
      expect(second.hsn, '30042000');
      expect(second.gst, 5);
      expect(second.expiry, '2027-12');
      expect(second.qty, 5);
      expect(second.freeQty, 0);
      expect(second.price, 30.5);

      final third = rows[2];
      expect(third.isValid, isTrue, reason: third.error);
      expect(third.hsn, '30042010');
      expect(third.gst, 5);
      expect(third.expiry, '2028-06');
      expect(third.qty, 4);
      expect(third.freeQty, 1);
      expect(third.price, 98.5);
    });

    test('S.No / Medicine Name / HSN / Rate / GST % / Amount register works',
        () {
      final bytes = _xlsx([
        _row([
          'S.No',
          'Medicine Name',
          'HSN',
          'Batch No',
          'Expiry',
          'Qty',
          'Rate',
          'GST %',
          'Amount',
        ]),
        _row([
          '1',
          'Azithral 500',
          '30042010',
          'AZ01',
          '06/28',
          '10',
          '12.50',
          '5',
          '125.00',
        ]),
      ]);

      final rows = ExcelService.parseInward(bytes);
      final row = rows.single;
      expect(row.isValid, isTrue, reason: row.error);
      expect(row.name, 'Azithral 500');
      expect(row.batch, 'AZ01');
      expect(row.hsn, '30042010');
      expect(row.gst, 5);
      expect(row.expiry, '2028-06');
      expect(row.qty, 10);
      expect(row.price, 12.5);
    });

    test('reads HSN and GST % from the new template headers', () {
      final bytes = _xlsx([
        _row([
          'Medicine Name',
          'Tablet Code',
          'Batch No',
          'HSN',
          'Expiry (MM/YY)',
          'Qty',
          'Free',
          'GST %',
          'Price (MRP)',
        ]),
        _row([
          'Dolo 650',
          'D650',
          'DL1',
          const DoubleCellValue(30043900.0),
          '05/28',
          '10',
          '1',
          '5%',
          '43.10',
        ]),
        _row([
          'Azithral 500',
          'AZ500',
          'AZ1',
          const IntCellValue(30042010),
          '06/28',
          const IntCellValue(2),
          const IntCellValue(0),
          const IntCellValue(12),
          const DoubleCellValue(98.5),
        ]),
        _row(['No GST', '', '', '', '', '3', '', '', '10']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows, hasLength(3));

      expect(rows[0].isValid, isTrue, reason: rows[0].error);
      expect(rows[0].hsn, '30043900');
      expect(rows[0].gst, 5);
      expect(rows[0].qty, 11);

      expect(rows[1].isValid, isTrue, reason: rows[1].error);
      expect(rows[1].hsn, '30042010');
      expect(rows[1].gst, 12);

      expect(rows[2].isValid, isTrue, reason: rows[2].error);
      expect(rows[2].hsn, isEmpty);
      expect(rows[2].gst, isNull);
    });

    test('validates GST % and does not confuse GSTIN with GST %', () {
      final bytes = _xlsx([
        _row(['Medicine Name', 'Qty', 'GST %', 'GSTIN']),
        _row(['Valid zero', '1', '0', '33ABCDE1234F1Z5']),
        _row(['Too high', '1', '101', '']),
        _row(['Negative', '1', '-1', '']),
        _row(['Not a number', '1', 'abc', '']),
        _row(['Only GSTIN', '1', '', '33ABCDE1234F1Z5']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows[0].isValid, isTrue, reason: rows[0].error);
      expect(rows[0].gst, 0);
      for (final index in [1, 2, 3]) {
        expect(rows[index].isValid, isFalse, reason: 'row $index');
        expect(rows[index].gst, isNull);
        expect(rows[index].error, 'GST % must be a number between 0 and 100');
      }
      expect(rows[4].isValid, isTrue, reason: rows[4].error);
      expect(rows[4].gst, isNull);
    });

    test('MRP wins over Price and Rate regardless of column order', () {
      final bytes = _xlsx([
        _row(['Medicine Name', 'Qty', 'Rate', 'Price', 'MRP']),
        _row(['A', '1', '5', '10', '20']),
        _row(['B', '1', '', '10', '']),
        _row(['C', '1', '7', '', '']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows[0].price, 20);
      expect(rows[1].price, 10);
      expect(rows[2].price, 7);
    });

    test('accepts several expiry formats and rejects impossible dates', () {
      final bytes = _xlsx([
        _row(['Medicine Name', 'Qty', 'Expiry']),
        _row(['ISO date', '1', '2028-05-31']),
        _row(['Month year', '1', '05/2028']),
        _row(['Month name short', '1', 'May-28']),
        _row(['Month name long', '1', 'May 2028']),
        _row(['Day first', '1', '31/08/2027']),
        _row(
          [
            'Excel date',
            '1',
            const DateCellValue(year: 2029, month: 1, day: 15),
          ],
        ),
        _row(['Bad month', '1', '13/28']),
        _row(['Impossible day', '1', '2028-02-30']),
        _row(['Garbage', '1', 'soon']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      expect(rows[0].expiry, '2028-05-31');
      expect(rows[1].expiry, '2028-05');
      expect(rows[2].expiry, '2028-05');
      expect(rows[3].expiry, '2028-05');
      expect(rows[4].expiry, '2027-08-31');
      expect(rows[5].expiry, '2029-01-15');
      for (final index in [6, 7, 8]) {
        expect(rows[index].isValid, isFalse, reason: 'row $index');
        expect(rows[index].expiry, isNull);
        expect(rows[index].error, contains('Expiry must be MM/YY'));
      }
    });

    test('validates quantity, free, price and name', () {
      final bytes = _xlsx([
        _row(['Medicine Name', 'Qty', 'Free', 'Price', 'Batch']),
        _row(['Decimal qty', '5.0', '', '2', '']),
        _row(['Fraction qty', '5.5', '', '2', '']),
        _row(['Negative qty', '-1', '', '2', '']),
        _row(['Bad free', '5', '1.5', '2', '']),
        _row(['Negative free', '5', '-1', '2', '']),
        _row(['Negative price', '5', '', '-2', '']),
        _row(['', '5', '', '2', 'B9']),
        _row(['', '', '', '', '']),
        _row(['', '', '', '', 'Only batch']),
      ]);

      // The fully empty row is skipped; the other eight produce rows.
      final rows = ExcelService.parseInward(bytes);
      expect(rows, hasLength(8));

      expect(rows[0].isValid, isTrue, reason: rows[0].error);
      expect(rows[0].qty, 5);

      expect(rows[1].error, 'Quantity must be a whole number');
      expect(rows[2].error, 'Quantity cannot be negative');
      expect(rows[3].error, 'Free quantity must be a whole number');
      expect(rows[4].error, 'Free quantity cannot be negative');
      expect(rows[5].error, 'Price cannot be negative');
      expect(rows[6].error, 'Medicine Name is empty');
      expect(rows[6].name, isEmpty);
      expect(rows[7].error, 'Medicine Name is empty');
      expect(rows[7].batch, 'Only batch');
    });

    test('only Medicine Name and Qty are strictly required', () {
      final bytes = _xlsx([
        _row(['Medicine Name', 'Qty']),
        _row(['Simple Tablet', '7']),
      ]);

      final rows = ExcelService.parseInward(bytes);
      final row = rows.single;
      expect(row.isValid, isTrue);
      expect(row.name, 'Simple Tablet');
      expect(row.qty, 7);
      expect(row.price, 0);
      expect(row.expiry, isNull);
      expect(row.batch, isEmpty);
      expect(row.code, isEmpty);
      expect(row.hsn, isEmpty);
      expect(row.gst, isNull);
    });

    test('missing name or quantity column throws a clear error', () {
      final noQty = _xlsx([
        _row(['S.No', 'Medicine Name', 'HSN']),
        _row(['1', 'A', '3004']),
      ]);
      expect(
        () => ExcelService.parseInward(noQty),
        throwsA(predicate(
          (e) => '$e'.contains('"Medicine Name" and "Qty" are required'),
        )),
      );

      // "Free Qty" alone must not be mistaken for the billed quantity.
      final onlyFreeQty = _xlsx([
        _row(['Medicine Name', 'Free Qty']),
        _row(['A', '2']),
      ]);
      expect(
        () => ExcelService.parseInward(onlyFreeQty),
        throwsA(predicate(
          (e) => '$e'.contains('"Medicine Name" and "Qty" are required'),
        )),
      );
    });

    test('reports empty sheets and invalid files', () {
      final empty = _xlsx([
        _row(['Medicine Name', 'Qty', 'Batch']),
      ]);
      expect(
        () => ExcelService.parseInward(empty),
        throwsA(predicate((e) => '$e'.contains('No medicine rows found'))),
      );
      expect(
        () => ExcelService.parseInward([1, 2, 3, 4]),
        throwsA(predicate((e) => '$e'.contains('not a valid .xlsx file'))),
      );
    });
  });

  group('stock export', () {
    test('includes HSN and GST % columns', () {
      final bytes = ExcelService.buildStockExport(const [
        Product(
          id: 1,
          name: 'Dolo 650',
          code: 'D650',
          batch: 'DL1',
          hsn: '30049099',
          gst: 12,
          price: 30.5,
          stock: 40,
          expiry: '2028-05',
        ),
      ]);
      final excel = Excel.decodeBytes(bytes);
      expect(excel.tables.keys, ['Stock']);
      final sheet = excel.tables['Stock']!;
      final header = [
        for (final cell in sheet.rows.first)
          (cell!.value as TextCellValue).value.text,
      ];
      expect(header, [
        'Tablet Name',
        'Tablet Code',
        'Batch',
        'HSN',
        'Price',
        'GST %',
        'Stock',
        'Expiry',
      ]);
      final row = sheet.rows[1];
      expect((row[0]!.value as TextCellValue).value.text, 'Dolo 650');
      expect((row[3]!.value as TextCellValue).value.text, '30049099');
      expect((row[4]!.value as DoubleCellValue).value, 30.5);
      final gstCell = row[5]!.value;
      expect(
        gstCell is IntCellValue
            ? gstCell.value
            : (gstCell as DoubleCellValue).value,
        12,
      );
      expect((row[6]!.value as IntCellValue).value, 40);
      expect((row[7]!.value as TextCellValue).value.text, '2028-05');
    });
  });
}
