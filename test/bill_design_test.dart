import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medic_billing/models/models.dart';
import 'package:medic_billing/screens/templates_screen.dart';
import 'package:medic_billing/services/print_service.dart';
import 'package:medic_billing/widgets/bill_receipt_view.dart';

import 'responsive_test.dart';

void main() {
  final sampleSaved = SavedInvoice(
    invoice: Invoice(
      id: 10,
      invoiceNo: 'INV-2026-0010',
      customerName: 'Harish',
      customerPhone: '7603972083',
      subtotal: 7.15,
      discount: 0,
      total: 7.15,
      templateId: 1,
      createdAt: DateTime(2026, 12, 27, 6, 52),
    ),
    items: const [
      InvoiceLine(
        productId: 1,
        productName: 'Amlodipine 5mg',
        qty: 1,
        price: 1.01,
        total: 1.01,
      ),
      InvoiceLine(
        productId: 2,
        productName: 'Amoxicillin 500mg',
        qty: 1,
        price: 6.14,
        total: 6.14,
      ),
    ],
  );

  const sampleTemplate = BillTemplate(
    id: 1,
    name: 'Default Bill',
    shopName: 'MEDICAL STORE',
    address: 'Main Road, Ariyalur – 621704',
    terms: 'Goods once sold will not be taken back.',
    thankYou: 'Thank you! Visit again.',
  );

  group('PrintService', () {
    test('dosageText formats zero and non-zero doses', () {
      expect(PrintService.dosageText(0, 0, 0), '-');
      expect(PrintService.dosageText(1, 0, 1), '1-0-1');
    });

    test('splitThankYou avoids duplicating Visit again', () {
      final combined = PrintService.splitThankYou('Thank you! Visit again.');
      expect(combined.headline, 'Thank you!');
      expect(combined.subtitle, 'Visit again.');

      final custom = PrintService.splitThankYou('Get well soon');
      expect(custom.headline, 'Get well soon');
      expect(custom.subtitle, 'Visit again.');

      final empty = PrintService.splitThankYou('   ');
      expect(empty.headline, 'Thank you!');
      expect(empty.subtitle, 'Visit again.');
    });

    test('buildPdf produces valid PDF bytes for standard and discounted bills',
        () async {
      final bytes = await PrintService.buildPdf(sampleSaved, sampleTemplate);
      expect(bytes, isNotEmpty);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

      final discounted = SavedInvoice(
        invoice: Invoice(
          id: 11,
          invoiceNo: 'INV-2026-0011',
          customerName: 'Walk-in customer',
          subtotal: 100,
          discount: 10,
          total: 90,
          createdAt: DateTime(2026, 12, 27, 9, 30),
        ),
        items: const [
          InvoiceLine(
            productName: 'Azithromycin 500mg Tablets Extra Long Name',
            qty: 2,
            price: 50,
            total: 100,
            morning: 1,
            evening: 0,
            night: 1,
          ),
        ],
      );
      final discountedBytes =
          await PrintService.buildPdf(discounted, sampleTemplate);
      expect(discountedBytes, isNotEmpty);
      expect(String.fromCharCodes(discountedBytes.take(5)), '%PDF-');
    });
  });

  group('BillReceiptView', () {
    testWidgets('renders all receipt sections cleanly at 360px mobile width',
        (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: BillReceiptView(
                saved: sampleSaved,
                template: sampleTemplate,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('MEDICAL STORE'), findsOneWidget);
      expect(find.text('Main Road, Ariyalur – 621704'), findsOneWidget);
      expect(find.text('INV-2026-0010'), findsOneWidget);
      expect(find.text('Harish'), findsOneWidget);
      expect(find.text('7603972083'), findsOneWidget);
      expect(find.text('Amlodipine 5mg'), findsOneWidget);
      expect(find.text('Amoxicillin 500mg'), findsOneWidget);
      expect(find.text('Subtotal'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('Rs 7.15'), findsNWidgets(2));
      expect(find.text('Thank you!'), findsOneWidget);
      expect(find.text('Visit again.'), findsOneWidget);
    });

    testWidgets('View bill opens preview modal from Recent Bills on mobile',
        (tester) async {
      await pumpApp(tester, const Size(390, 844));
      await openFirstBillActions(tester);
      expect(find.text('View bill'), findsOneWidget);

      await tester.tap(find.text('View bill'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BillReceiptView), findsOneWidget);
      expect(find.text('Bill INV-2026-0001'), findsOneWidget);
      expect(find.text('Paracetamol 650mg'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(BillReceiptView), findsNothing);
    });

    testWidgets('Preview opens receipt modal from Customised Bill',
        (tester) async {
      await pumpApp(tester, const Size(390, 844));
      await navigateTo(tester, 3);

      final previewBtn = find
          .descendant(
            of: find.byType(TemplatesScreen),
            matching: find.text('Preview'),
          )
          .first;
      await tester.ensureVisible(previewBtn);
      await tester.pumpAndSettle();
      await tester.tap(previewBtn);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(BillReceiptView), findsOneWidget);
      expect(find.text('Amlodipine 5mg'), findsOneWidget);
    });
  });
}
