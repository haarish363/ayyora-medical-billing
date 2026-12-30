import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medic_billing/app.dart';
import 'package:medic_billing/models/models.dart';
import 'package:medic_billing/screens/customers_screen.dart';
import 'package:medic_billing/screens/dashboard_screen.dart';
import 'package:medic_billing/screens/inward_screen.dart';
import 'package:medic_billing/screens/invoices_screen.dart';
import 'package:medic_billing/screens/new_bill_screen.dart';
import 'package:medic_billing/screens/stock_screen.dart';
import 'package:medic_billing/state/app_state.dart';
import 'package:provider/provider.dart';

String _isoDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class FakeAppState extends AppState {
  FakeAppState({List<Product>? products}) {
    loading = false;
    error = null;
    store = const StoreAccount(
      id: 1,
      storeCode: 'AYY-TEST01',
      medicalName: 'Sri Balaji Medicals',
      userName: 'Harish',
      phone: '9876543210',
      email: 'harish@example.com',
      licenseNumber: 'LIC-2026-001',
      emailVerified: true,
    );
    final now = DateTime.now();
    final farFuture = _isoDate(now.add(const Duration(days: 400)));
    final nearFuture = _isoDate(now.add(const Duration(days: 30)));
    final initialProducts = products ??
        [
          Product(
            id: 1,
            name: 'Paracetamol 650mg',
            code: 'PARA650',
            batch: 'BATCH-2026-A',
            price: 2.5,
            stock: 120,
            expiry: farFuture,
          ),
          Product(
            id: 2,
            name: 'Azithromycin 500mg Tablets (long name to test wrapping)',
            code: 'AZI500',
            batch: 'AZ-9910',
            price: 12345.5,
            stock: 3,
            expiry: nearFuture,
          ),
          Product(
            id: 3,
            name: 'Pantoprazole 40mg',
            code: 'PAN40',
            batch: 'PN-2201',
            price: 120,
            stock: 8,
            expiry: farFuture,
          ),
          Product(
            id: 4,
            name: 'Cetirizine 10mg',
            code: 'CET10',
            batch: 'CT-1102',
            price: 35,
            stock: 60,
            expiry: farFuture,
          ),
          Product(
            id: 5,
            name: 'Vitamin D3 60000IU',
            code: 'VITD3',
            batch: 'VD-5501',
            price: 180,
            stock: 25,
            expiry: farFuture,
          ),
          Product(
            id: 6,
            name: 'Amlodipine 5mg',
            code: 'AML5',
            batch: 'AM-7810',
            price: 45,
            stock: 0,
            expiry: farFuture,
          ),
        ];
    this.products = initialProducts;
    _nextProductId =
        initialProducts.fold<int>(0, (max, p) => p.id > max ? p.id : max) + 1;
    customers = const [
      Customer(
        id: 1,
        name: 'Harish Gurunathan',
        phone: '9876543210',
        address: '12, Long Street Name, Near Some Landmark, City - 600001',
        templateId: 1,
      ),
      Customer(id: 2, name: 'Walk-in', templateId: null),
    ];
    templates = const [
      BillTemplate(
        id: 1,
        name: 'Clinic bill layout with a very long name',
        shopName: 'Sri Balaji Medicals & General Stores',
        address: '123 Bazaar Road, Chennai',
        phone: '9876543210',
        gstin: '33ABCDE1234F1Z5',
        terms:
            'Goods once sold will not be taken back. Keep medicines in a cool dry place.',
        thankYou: 'Get well soon',
      ),
      BillTemplate(id: 2, name: 'Default'),
    ];
    recentInvoices = [
      Invoice(
        id: 1,
        invoiceNo: 'INV-2026-0001',
        customerName: 'Harish Gurunathan',
        customerPhone: '9876543210',
        subtotal: 100,
        discount: 5,
        total: 95,
        templateId: 1,
        createdAt: DateTime(2026, 12, 17, 10, 30),
      ),
      Invoice(
        id: 2,
        invoiceNo: 'INV-2026-0002',
        customerName: 'Walk-in customer',
        total: 123456.75,
        templateId: 1,
        createdAt: DateTime(2026, 12, 16, 9, 15),
      ),
    ];
    stats = const DashboardStats(
      totalTablets: 123456,
      todaySales: 1234567.5,
      todayBills: 12,
      totalEarnings: 9876543.25,
      totalBills: 345,
    );
    categorySales = const [
      CategorySale(category: 'Antibiotics', total: 3000),
      CategorySale(category: 'Pain Relief', total: 1500),
    ];
  }

  late int _nextProductId;

  @override
  Future<void> refreshProducts() async {}

  @override
  Future<void> refreshAll() async {}

  @override
  Future<SavedInvoice> invoiceById(int id) async {
    final invoice = recentInvoices.firstWhere((item) => item.id == id);
    return SavedInvoice(
      invoice: invoice,
      items: const [
        InvoiceLine(
          productId: 1,
          productName: 'Paracetamol 650mg',
          qty: 2,
          price: 2.5,
          total: 5,
          morning: 1,
          evening: 0,
          night: 1,
        ),
      ],
    );
  }

  @override
  Future<Product> addProduct({
    required String name,
    required String code,
    required String batch,
    required double price,
    required int stock,
    String hsn = '',
    double gst = 0,
    String? expiry,
  }) async {
    final product = Product(
      id: _nextProductId++,
      name: name,
      code: code,
      batch: batch,
      hsn: hsn,
      gst: gst,
      price: price,
      stock: stock,
      expiry: expiry,
    );
    products = [...products, product];
    notifyListeners();
    return product;
  }

  @override
  Future<Product> updateProduct({
    required int id,
    required String name,
    required String code,
    required String batch,
    required double price,
    required int stock,
    String hsn = '',
    double gst = 0,
    String? expiry,
  }) async {
    final updated = Product(
      id: id,
      name: name,
      code: code,
      batch: batch,
      hsn: hsn,
      gst: gst,
      price: price,
      stock: stock,
      expiry: expiry,
    );
    products = [
      for (final product in products) product.id == id ? updated : product,
    ];
    notifyListeners();
    return updated;
  }

  @override
  Future<void> deleteProduct(int id) async {
    products = products.where((product) => product.id != id).toList();
    notifyListeners();
  }
}

Future<FakeAppState> pumpApp(
  WidgetTester tester,
  Size size, {
  FakeAppState? state,
}) async {
  final fake = state ?? FakeAppState();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: fake,
      child: const MedicalBillingApp(),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

int currentIndex(WidgetTester tester) {
  final stack = tester.widget<IndexedStack>(find.byType(IndexedStack).first);
  return stack.index ?? 0;
}

Finder within(Type screenType, Finder matching) =>
    find.descendant(of: find.byType(screenType), matching: matching);

double viewportWidth(WidgetTester tester) =>
    tester.view.physicalSize.width / tester.view.devicePixelRatio;

Future<void> navigateTo(WidgetTester tester, int section) async {
  if (currentIndex(tester) == section) return;
  final width = viewportWidth(tester);
  if (width >= 1100) {
    final target = find.byKey(ValueKey('sidebar-nav-$section')).hitTestable();
    expect(target, findsOneWidget, reason: 'sidebar item for section $section');
    await tester.tap(target);
  } else if (width >= 720) {
    final target = find.byKey(ValueKey('rail-nav-$section')).hitTestable();
    expect(target, findsOneWidget, reason: 'rail item for section $section');
    await tester.tap(target);
  } else {
    // Every phone screen exposes the drawer menu button.
    await tester.tap(find.byTooltip('Open menu').hitTestable().first);
    await tester.pumpAndSettle();
    final target = find.byKey(ValueKey('drawer-nav-$section'));
    expect(target, findsOneWidget, reason: 'drawer item for section $section');
    await tester.tap(target);
  }
  await tester.pumpAndSettle();
  expect(currentIndex(tester), section);
  expect(tester.takeException(), isNull);
}

Future<void> openFirstBillActions(WidgetTester tester) async {
  final bill = within(
    DashboardScreen,
    find.text('INV-2026-0001'),
  );
  expect(bill, findsOneWidget);
  await tester.ensureVisible(bill);
  await tester.pumpAndSettle();
  await tester.tap(bill.hitTestable());
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.text('Edit bill'), findsOneWidget);
  expect(find.text('Print receipt'), findsOneWidget);
}

Future<void> letSnackBarsExpire(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  group('responsive shell', () {
    const sizes = <String, Size>{
      '360px phone': Size(360, 740),
      '390px phone': Size(390, 844),
      '768px tablet': Size(768, 1024),
      'desktop 1280': Size(1280, 800),
      'desktop 1440': Size(1440, 900),
    };

    for (final entry in sizes.entries) {
      testWidgets('all pages render without overflow at ${entry.key}',
          (tester) async {
        final size = entry.value;
        await pumpApp(tester, size);
        expect(tester.takeException(), isNull);

        expect(find.text('Total Tablets'), findsOneWidget);
        expect(find.text('Total Earnings'), findsOneWidget);
        expect(find.text('Sales Overview'), findsOneWidget);
        expect(find.byKey(const ValueKey('quick-action-3')), findsOneWidget);
        expect(find.byKey(const ValueKey('quick-action-7')), findsNothing);

        if (size.width >= 1100) {
          expect(find.byKey(const ValueKey('sidebar-nav-0')), findsOneWidget);
          expect(find.byKey(const ValueKey('rail-nav-0')), findsNothing);
          expect(find.byTooltip('Open menu'), findsNothing);
        } else if (size.width >= 720) {
          expect(find.byKey(const ValueKey('rail-nav-0')), findsOneWidget);
          expect(find.byKey(const ValueKey('sidebar-nav-0')), findsNothing);
          expect(find.byTooltip('Open menu'), findsNothing);
        } else {
          expect(find.byKey(const ValueKey('sidebar-nav-0')), findsNothing);
          expect(find.byKey(const ValueKey('rail-nav-0')), findsNothing);
          expect(find.byTooltip('Open menu'), findsOneWidget);
        }

        final expectedDashboardWidth = size.width >= 1100
            ? size.width - 252
            : size.width >= 720
                ? size.width - 82
                : size.width;
        expect(
          tester.getSize(find.byType(DashboardScreen)).width,
          moreOrLessEquals(expectedDashboardWidth, epsilon: 0.01),
        );

        for (final section in const [1, 6, 2, 5, 4, 3, 0]) {
          await navigateTo(tester, section);
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('phone drawer navigates and back returns to dashboard',
        (tester) async {
      await pumpApp(tester, const Size(360, 740));
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('drawer-nav-0')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('drawer-nav-6')));
      await tester.pumpAndSettle();
      expect(currentIndex(tester), 6);
      expect(find.byType(InvoicesScreen), findsOneWidget);
      expect(find.text('Invoices'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // The menu button stays available on non-dashboard screens too.
      expect(find.byTooltip('Open menu').hitTestable(), findsWidgets);
      await tester.tap(find.byTooltip('Open menu').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('drawer-nav-0')));
      await tester.pumpAndSettle();
      expect(currentIndex(tester), 0);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'dashboard quick actions exclude Reports and open Stock on phone',
        (tester) async {
      await pumpApp(tester, const Size(390, 844));
      expect(find.byKey(const ValueKey('quick-action-7')), findsNothing);
      expect(find.text('Reports'), findsNothing);
      final quick = find.byKey(const ValueKey('quick-action-5'));
      expect(quick, findsOneWidget);
      await tester.ensureVisible(quick);
      await tester.pumpAndSettle();
      await tester.tap(quick);
      await tester.pumpAndSettle();
      expect(currentIndex(tester), 5);
      expect(find.byType(StockScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('New Bill', () {
    for (final size in const [
      Size(360, 740),
      Size(390, 844),
      Size(768, 1024),
    ]) {
      testWidgets(
          'New Bill search, cart and dosage row fit at ${size.width.toInt()}px',
          (tester) async {
        await pumpApp(tester, size);
        await navigateTo(tester, 1);

        final newBill = find.byType(NewBillScreen);
        final searchField = find
            .descendant(of: newBill, matching: find.byType(TextField))
            .at(2);

        await tester.enterText(searchField, 'Para');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final paraMatch = find
            .descendant(of: newBill, matching: find.text('Paracetamol 650mg'))
            .first;
        await tester.ensureVisible(paraMatch);
        await tester.pumpAndSettle();
        await tester.tap(paraMatch);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.enterText(searchField, 'Azi');
        await tester.pumpAndSettle();
        final aziMatch = find
            .descendant(
              of: newBill,
              matching: find.textContaining('Azithromycin'),
            )
            .first;
        await tester.ensureVisible(aziMatch);
        await tester.pumpAndSettle();
        await tester.tap(aziMatch);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final doseFields = find.descendant(
          of: newBill,
          matching: find.byType(TextFormField),
        );
        expect(doseFields, findsNWidgets(6));
        await tester.enterText(doseFields.first, '1');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.descendant(of: newBill, matching: find.text('Save & Print')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('dialogs', () {
    testWidgets('dialogs fit and scroll on a 360px phone', (tester) async {
      await pumpApp(tester, const Size(360, 740));

      await navigateTo(tester, 2);
      await tester.tap(find.widgetWithText(FilledButton, 'Add Customer'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('customer-name-field')), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await navigateTo(tester, 3);
      await tester.tap(find.widgetWithText(FilledButton, 'New Layout'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('template-name-field')), findsOneWidget);
      expect(find.text('Save Layout'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await navigateTo(tester, 5);
      await tester.tap(find.widgetWithText(FilledButton, 'Add Tablet'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('product-name-field')), findsOneWidget);
      expect(
          find.byKey(const ValueKey('product-expiry-field')), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await navigateTo(tester, 0);
      await openFirstBillActions(tester);
      await tester.tap(find.text('Edit bill'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Edit Bill'), findsWidgets);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('desktop edit dialog opens at 1440px', (tester) async {
      await pumpApp(tester, const Size(1440, 900));
      await openFirstBillActions(tester);
      await tester.tap(find.text('Edit bill'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Edit Bill'), findsWidgets);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Stock / Tablets', () {
    testWidgets('filters, search and pagination work at 1280px',
        (tester) async {
      await pumpApp(tester, const Size(1280, 800));
      await navigateTo(tester, 5);

      expect(within(StockScreen, find.text('All (6)')), findsOneWidget);
      expect(within(StockScreen, find.text('Low Stock (3)')), findsOneWidget);
      expect(within(StockScreen, find.text('Near Expiry (1)')), findsOneWidget);
      expect(within(StockScreen, find.textContaining('Showing 1 – 5 of 6')),
          findsOneWidget);
      expect(
        within(StockScreen, find.text('Amlodipine 5mg')),
        findsNothing,
        reason: 'sixth tablet belongs to page 2',
      );

      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(within(StockScreen, find.textContaining('Showing 6 – 6 of 6')),
          findsOneWidget);
      expect(within(StockScreen, find.text('Amlodipine 5mg')), findsOneWidget);

      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();
      expect(
          within(StockScreen, find.text('Paracetamol 650mg')), findsOneWidget);

      await tester.tap(within(StockScreen, find.text('Low Stock (3)')));
      await tester.pumpAndSettle();
      expect(within(StockScreen, find.textContaining('Showing 1 – 3 of 3')),
          findsOneWidget);
      expect(within(StockScreen, find.text('Paracetamol 650mg')), findsNothing);
      expect(
        within(StockScreen, find.textContaining('Azithromycin 500mg')),
        findsOneWidget,
      );
      expect(
          within(StockScreen, find.text('Pantoprazole 40mg')), findsOneWidget);
      expect(within(StockScreen, find.text('Amlodipine 5mg')), findsOneWidget);

      await tester.tap(within(StockScreen, find.text('Near Expiry (1)')));
      await tester.pumpAndSettle();
      expect(within(StockScreen, find.textContaining('Showing 1 – 1 of 1')),
          findsOneWidget);
      expect(
        within(StockScreen, find.textContaining('Azithromycin 500mg')),
        findsOneWidget,
      );
      expect(within(StockScreen, find.text('Pantoprazole 40mg')), findsNothing);

      await tester.tap(within(StockScreen, find.text('All (6)')));
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('stock-search-field'));
      await tester.enterText(search, 'cetir');
      await tester.pumpAndSettle();
      expect(within(StockScreen, find.textContaining('Showing 1 – 1 of 1')),
          findsOneWidget);
      expect(within(StockScreen, find.text('Cetirizine 10mg')), findsOneWidget);
      expect(within(StockScreen, find.text('Paracetamol 650mg')), findsNothing);

      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(
          within(StockScreen, find.text('No tablets found')), findsOneWidget);

      await tester.tap(
        within(StockScreen, find.byTooltip('Clear')),
      );
      await tester.pumpAndSettle();
      expect(within(StockScreen, find.textContaining('Showing 1 – 5 of 6')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('add, edit and delete tablet update the list at 1280px',
        (tester) async {
      final state = await pumpApp(tester, const Size(1280, 800));
      await navigateTo(tester, 5);

      await tester.tap(find.widgetWithText(FilledButton, 'Add Tablet'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byKey(const ValueKey('product-name-field')),
        'Zincovit Tablets',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-code-field')),
        'ZINC',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-batch-field')),
        'ZN-1',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-hsn-field')),
        '30049099',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-gst-field')),
        '150',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-price-field')),
        '95.50',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-stock-field')),
        '20',
      );
      await tester.enterText(
        find.byKey(const ValueKey('product-expiry-field')),
        '2028-12-31',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter GST between 0 and 100'), findsOneWidget);
      expect(state.products.length, 6);
      await tester.enterText(
        find.byKey(const ValueKey('product-gst-field')),
        '5',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final added =
          state.products.firstWhere((p) => p.name == 'Zincovit Tablets');
      expect(added.code, 'ZINC');
      expect(added.batch, 'ZN-1');
      expect(added.hsn, '30049099');
      expect(added.gst, 5);
      expect(added.price, 95.5);
      expect(added.stock, 20);
      expect(added.expiry, '2028-12-31');
      expect(state.products.length, 7);

      final search = find.byKey(const ValueKey('stock-search-field'));
      await tester.enterText(search, 'Zinc');
      await tester.pumpAndSettle();
      expect(
          within(StockScreen, find.text('Zincovit Tablets')), findsOneWidget);
      expect(within(StockScreen, find.text('30049099')), findsOneWidget);
      expect(within(StockScreen, find.text('5%')), findsOneWidget);
      expect(within(StockScreen, find.textContaining('Showing 1 – 1 of 1')),
          findsOneWidget);

      await tester.ensureVisible(
        within(StockScreen, find.byTooltip('Edit tablet')),
      );
      await tester.pumpAndSettle();
      await tester.tap(within(StockScreen, find.byTooltip('Edit tablet')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.enterText(
        find.byKey(const ValueKey('product-stock-field')),
        '31',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      final updated =
          state.products.firstWhere((p) => p.name == 'Zincovit Tablets');
      expect(updated.stock, 31);
      expect(updated.name, 'Zincovit Tablets');
      expect(updated.hsn, '30049099');
      expect(updated.gst, 5);

      await tester.ensureVisible(
        within(StockScreen, find.byTooltip('Delete tablet')),
      );
      await tester.pumpAndSettle();
      await tester.tap(within(StockScreen, find.byTooltip('Delete tablet')));
      await tester.pumpAndSettle();
      expect(find.text('Delete tablet?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(state.products.any((p) => p.name == 'Zincovit Tablets'), isFalse);
      expect(state.products.length, 6);
      expect(
          within(StockScreen, find.text('No tablets found')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await letSnackBarsExpire(tester);
    });
  });

  group('Customers', () {
    testWidgets('search filters rows and add dialog validates', (tester) async {
      await pumpApp(tester, const Size(1280, 800));
      await navigateTo(tester, 2);

      expect(within(CustomersScreen, find.text('Harish Gurunathan')),
          findsOneWidget);
      expect(within(CustomersScreen, find.text('Walk-in')), findsOneWidget);

      final search = find.byKey(const ValueKey('customer-search-field'));
      await tester.enterText(search, 'harish');
      await tester.pumpAndSettle();
      expect(within(CustomersScreen, find.text('Harish Gurunathan')),
          findsOneWidget);
      expect(within(CustomersScreen, find.text('Walk-in')), findsNothing);

      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(within(CustomersScreen, find.text('No customers found')),
          findsOneWidget);

      await tester.tap(within(CustomersScreen, find.byTooltip('Clear')));
      await tester.pumpAndSettle();
      expect(within(CustomersScreen, find.text('Walk-in')), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Add Customer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('customer-name-field')), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter the customer name'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('customer-name-field')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Invoices', () {
    testWidgets('search, clear and row actions work at 1280px', (tester) async {
      await pumpApp(tester, const Size(1280, 800));
      await navigateTo(tester, 6);

      expect(
          within(InvoicesScreen, find.text('INV-2026-0001')), findsOneWidget);
      expect(
          within(InvoicesScreen, find.text('INV-2026-0002')), findsOneWidget);

      final search = find.byKey(const ValueKey('invoices-search-field'));
      await tester.enterText(search, 'walk-in');
      await tester.pumpAndSettle();
      expect(within(InvoicesScreen, find.text('INV-2026-0001')), findsNothing);
      expect(
          within(InvoicesScreen, find.text('INV-2026-0002')), findsOneWidget);

      await tester.enterText(search, 'no-such-bill');
      await tester.pumpAndSettle();
      expect(
          within(InvoicesScreen, find.text('No bills found')), findsOneWidget);

      await tester.tap(within(InvoicesScreen, find.byTooltip('Clear')));
      await tester.pumpAndSettle();
      expect(
          within(InvoicesScreen, find.text('INV-2026-0001')), findsOneWidget);

      await tester.tap(within(InvoicesScreen, find.text('INV-2026-0001')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Edit bill'), findsOneWidget);
      expect(find.text('Print receipt'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('Edit bill'), findsNothing);
    });
  });

  group('Inward', () {
    testWidgets('steps and current stock search render at 1280px',
        (tester) async {
      await pumpApp(tester, const Size(1280, 800));
      await navigateTo(tester, 4);

      for (final label in [
        'Download Template',
        'Upload Filled File',
        'Download Excel template',
        'Upload Excel file',
        'Current Stock',
      ]) {
        expect(within(InwardScreen, find.text(label)), findsOneWidget);
      }

      final search = find.byKey(const ValueKey('inward-stock-search'));
      await tester.enterText(search, 'para');
      await tester.pumpAndSettle();
      expect(
          within(InwardScreen, find.text('Paracetamol 650mg')), findsOneWidget);
      expect(
        within(InwardScreen, find.textContaining('Azithromycin')),
        findsNothing,
      );

      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(
          within(InwardScreen, find.text('No tablets found')), findsOneWidget);

      await tester.tap(within(InwardScreen, find.byTooltip('Clear')));
      await tester.pumpAndSettle();
      expect(
        within(InwardScreen, find.textContaining('Azithromycin')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
