import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medic_billing/models/models.dart';
import 'package:medic_billing/utils/categories.dart';
import 'package:medic_billing/utils/formatters.dart';
import 'package:medic_billing/utils/stock_utils.dart';
import 'package:medic_billing/widgets/charts.dart';

Product _product({
  int id = 1,
  String name = 'Paracetamol 650mg',
  double price = 0,
  int stock = 0,
  String? expiry,
}) =>
    Product(
      id: id,
      name: name,
      price: price,
      stock: stock,
      expiry: expiry,
    );

Invoice _invoice({
  int id = 1,
  double total = 0,
  DateTime? createdAt,
}) =>
    Invoice(
      id: id,
      invoiceNo: 'INV-2026-${id.toString().padLeft(4, '0')}',
      customerName: 'Walk-in customer',
      total: total,
      createdAt: createdAt,
    );

void main() {
  group('stock utilities', () {
    test('low stock includes the threshold', () {
      expect(isLowStock(_product(stock: 0)), isTrue);
      expect(isLowStock(_product(stock: 10)), isTrue);
      expect(isLowStock(_product(stock: 11)), isFalse);
    });

    test('expiry parsing handles full, month-only and invalid values', () {
      expect(parseExpiryDate(null), isNull);
      expect(parseExpiryDate(''), isNull);
      expect(parseExpiryDate('2028-12-31'), DateTime(2028, 12, 31));
      expect(parseExpiryDate('2028-02'), DateTime(2028, 2, 29));
      expect(parseExpiryDate('2027-02'), DateTime(2027, 2, 28));
      expect(parseExpiryDate('2028-13'), isNull);
      expect(parseExpiryDate('2028-02-30'), isNull);
      expect(parseExpiryDate('not-a-date'), isNull);
    });

    test('near expiry checks the 90-day boundary against today', () {
      final now = DateTime(2026, 12, 25, 15, 30);
      expect(isNearExpiry(_product(expiry: '2026-12-24'), now: now), isTrue);
      expect(isNearExpiry(_product(expiry: '2026-12-25'), now: now), isTrue);
      expect(isNearExpiry(_product(expiry: '2027-03-25'), now: now), isTrue);
      expect(isNearExpiry(_product(expiry: '2027-03-26'), now: now), isFalse);
      expect(isNearExpiry(_product(expiry: '2027-02'), now: now), isTrue);
      expect(isNearExpiry(_product(expiry: '2027-04'), now: now), isFalse);
      expect(isNearExpiry(_product(expiry: null), now: now), isFalse);
      expect(isNearExpiry(_product(expiry: 'bad'), now: now), isFalse);
    });

    test('display formatting keeps readable fallbacks', () {
      expect(formatExpiryDisplay('2028-12-31'), '31 Dec 2028');
      expect(formatExpiryDisplay('2028-12'), 'Dec 2028');
      expect(formatExpiryDisplay(''), '—');
      expect(formatExpiryDisplay(null), '—');
      expect(formatExpiryDisplay('2028-13'), '2028-13');
      expect(formatExpiryDisplay('soon'), 'soon');
      expect(formatPercent(0), '0%');
      expect(formatPercent(5), '5%');
      expect(formatPercent(5.5), '5.5%');
      expect(formatPercent(12.25), '12.25%');
    });
  });

  group('categories', () {
    test('maps known tablet names case-insensitively', () {
      expect(categoryForProduct('Azithromycin 500mg'), 'Antibiotics');
      expect(categoryForProduct('AMOXICILLIN 250mg'), 'Antibiotics');
      expect(categoryForProduct('Atorvastatin 10mg'), 'Cardiac');
      expect(categoryForProduct('Cetirizine 10mg'), 'Allergy');
      expect(categoryForProduct('Vitamin D3'), 'Vitamins');
      expect(categoryForProduct('Paracetamol 650mg'), 'Pain Relief');
      expect(categoryForProduct('Pantoprazole 40mg'), 'Gastro');
      expect(categoryForProduct('Herbal tonic'), 'Others');
    });

    test('assigns a distinct color to each category', () {
      const categories = [
        'Antibiotics',
        'Cardiac',
        'Allergy',
        'Vitamins',
        'Pain Relief',
        'Gastro',
        'Others',
      ];
      final colors = categories.map(categoryColor).toSet();
      expect(colors.length, categories.length);
      expect(categoryColor('Unknown'), categoryColor('Others'));
    });
  });

  group('sales points', () {
    test('7-day range groups one day per bar and ignores outside dates', () {
      final now = DateTime(2026, 12, 25, 11, 45);
      final points = buildSalesPoints(
        [
          _invoice(id: 1, total: 100, createdAt: DateTime(2026, 12, 25, 9)),
          _invoice(id: 2, total: 25, createdAt: DateTime(2026, 12, 25, 20)),
          _invoice(id: 3, total: 60, createdAt: DateTime(2026, 12, 22)),
          _invoice(id: 4, total: 40, createdAt: DateTime(2026, 12, 19)),
          _invoice(id: 5, total: 999, createdAt: DateTime(2026, 12, 18)),
          _invoice(id: 6, total: 500, createdAt: DateTime(2026, 12, 26)),
          _invoice(id: 7, total: 700),
        ],
        SalesRange.sevenDays,
        now: now,
      );

      expect(points, hasLength(7));
      expect(points.first.label, '19 Dec');
      expect(points.last.label, '25 Dec');
      expect(points.map((point) => point.value), [40, 0, 0, 60, 0, 0, 125]);
    });

    test('30-day range groups three days per bar', () {
      final now = DateTime(2026, 12, 25);
      final points = buildSalesPoints(
        [
          _invoice(id: 1, total: 10, createdAt: DateTime(2026, 12, 25)),
          _invoice(id: 2, total: 20, createdAt: DateTime(2026, 12, 23)),
          _invoice(id: 3, total: 40, createdAt: DateTime(2026, 12, 22)),
          _invoice(id: 4, total: 50, createdAt: DateTime(2026, 11, 26)),
          _invoice(id: 5, total: 999, createdAt: DateTime(2026, 11, 25)),
        ],
        SalesRange.thirtyDays,
        now: now,
      );

      expect(points, hasLength(10));
      expect(points.first.value, 50);
      expect(points[8].value, 40);
      expect(points.last.value, 30);
    });

    test('3-month range groups weekly buckets', () {
      final now = DateTime(2026, 12, 25);
      final points = buildSalesPoints(
        [
          _invoice(id: 1, total: 70, createdAt: DateTime(2026, 12, 25)),
          _invoice(id: 2, total: 30, createdAt: DateTime(2026, 12, 18)),
          _invoice(id: 3, total: 999, createdAt: DateTime(2026, 9, 24)),
        ],
        SalesRange.threeMonths,
        now: now,
      );

      expect(points, hasLength(13));
      expect(points.last.value, 70);
      expect(points[11].value, 30);
      expect(points.fold<double>(0, (sum, point) => sum + point.value), 100);
    });

    test('empty range still returns zero-filled buckets', () {
      final points = buildSalesPoints(
        const [],
        SalesRange.sevenDays,
        now: DateTime(2026, 12, 25),
      );
      expect(points, hasLength(7));
      expect(points.every((point) => point.value == 0), isTrue);
    });
  });

  group('category breakdown', () {
    test('prefers invoice category sales and sorts by value', () {
      final breakdown = buildCategoryBreakdown(
        sales: const [
          CategorySale(category: 'Pain Relief', total: 100),
          CategorySale(category: 'Antibiotics', total: 300),
          CategorySale(category: 'Pain Relief', total: 50),
          CategorySale(category: '  ', total: 25),
        ],
        products: const [],
      );

      expect(breakdown.isSales, isTrue);
      expect(breakdown.isCountFallback, isFalse);
      expect(breakdown.total, 475);
      expect(breakdown.slices.map((slice) => slice.label),
          ['Antibiotics', 'Pain Relief', 'Others']);
      expect(breakdown.slices.map((slice) => slice.value), [300, 150, 25]);
      expect(breakdown.slices.first.color, categoryColor('Antibiotics'));
      expect(breakdown.slices.last.color, categoryColor('Others'));
    });

    test('falls back to stock value when sales are empty', () {
      final breakdown = buildCategoryBreakdown(
        sales: const [],
        products: [
          _product(name: 'Azithromycin 500mg', stock: 2, price: 50),
          _product(name: 'Paracetamol 650mg', stock: 10, price: 2.5),
          _product(name: 'Atorvastatin 10mg', stock: 3, price: 10),
          _product(name: 'Cetirizine 10mg', stock: 0, price: 100),
          _product(name: 'Pantoprazole 40mg', stock: 5, price: 0),
        ],
      );

      expect(breakdown.isSales, isFalse);
      expect(breakdown.isCountFallback, isFalse);
      expect(breakdown.total, 155);
      expect(breakdown.slices.map((slice) => slice.label),
          ['Antibiotics', 'Cardiac', 'Pain Relief']);
      expect(breakdown.slices.map((slice) => slice.value), [100, 30, 25]);
    });

    test('falls back to product counts when stock has no value', () {
      final breakdown = buildCategoryBreakdown(
        sales: const [],
        products: [
          _product(id: 1, name: 'Azithromycin 500mg', stock: 0, price: 50),
          _product(id: 2, name: 'Paracetamol 650mg', stock: 5, price: 0),
          _product(id: 3, name: 'Herbal tonic', stock: 0, price: 0),
          _product(id: 4, name: 'Herbal syrup', stock: 0, price: 0),
        ],
      );

      expect(breakdown.isSales, isFalse);
      expect(breakdown.isCountFallback, isTrue);
      expect(breakdown.total, 4);
      expect(breakdown.slices.first.label, 'Others');
      expect(breakdown.slices.first.value, 2);
      expect(
        {for (final slice in breakdown.slices) slice.label: slice.value},
        {'Others': 2, 'Antibiotics': 1, 'Pain Relief': 1},
      );
    });

    test('empty products produce an empty count fallback', () {
      final breakdown =
          buildCategoryBreakdown(sales: const [], products: const []);
      expect(breakdown.isEmpty, isTrue);
      expect(breakdown.total, 0);
      expect(breakdown.isCountFallback, isTrue);
    });
  });

  group('chart widgets', () {
    testWidgets('bar and line charts show empty states', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SizedBox(width: 360, child: SalesBarChart(points: [])),
                SizedBox(
                  width: 360,
                  child: SalesLineChart(
                    points: [],
                    emptyMessage: 'Nothing in this period',
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('No sales in this period'), findsOneWidget);
      expect(find.text('Nothing in this period'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('donut, legend and charts render data', (tester) async {
      const breakdown = CategoryBreakdown(
        slices: [
          CategorySlice(
            label: 'Antibiotics',
            value: 300,
            color: Color(0xFF3B82F6),
          ),
          CategorySlice(
            label: 'Pain Relief',
            value: 100,
            color: Color(0xFFEC4899),
          ),
        ],
        total: 400,
        isSales: true,
        isCountFallback: false,
      );
      final points = [
        const ChartPoint(label: '20 Dec', value: 80),
        const ChartPoint(label: '21 Dec', value: 120),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const CategoryDonut(breakdown: breakdown),
                  SizedBox(
                    width: 260,
                    child: CategoryLegend(
                      slices: breakdown.slices,
                      total: breakdown.total,
                    ),
                  ),
                  SizedBox(
                    width: 400,
                    child: SalesBarChart(points: points),
                  ),
                  SizedBox(
                    width: 400,
                    child: SalesLineChart(points: points),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Total Sales'), findsOneWidget);
      expect(find.text(formatMoney(400)), findsOneWidget);
      expect(find.text('Antibiotics'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('No sales in this period'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
