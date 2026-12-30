import 'package:flutter_test/flutter_test.dart';
import 'package:medic_billing/models/models.dart';
import 'package:medic_billing/utils/formatters.dart';

void main() {
  const product =
      Product(id: 1, name: 'Paracetamol 500mg', price: 2.5, stock: 10);

  group('CartLine', () {
    test('defaults to one unit', () {
      final line = CartLine(product: product);
      expect(line.qty, 1);
      expect(line.total, 2.5);
    });

    test('total follows quantity and price', () {
      final line = CartLine(product: product, qty: 4);
      expect(line.total, 10.0);
    });
  });

  group('row parsing', () {
    test('numeric values survive Postgres string results', () {
      final invoice = Invoice.fromRow({
        'id': 3,
        'invoice_no': 'INV-2026-0003',
        'customer_name': 'Walk-in customer',
        'subtotal': '100.50',
        'discount': '10.50',
        'total': '90.00',
      });
      expect(invoice.subtotal, 100.5);
      expect(invoice.discount, 10.5);
      expect(invoice.total, 90.0);
    });

    test('missing numeric columns become zero', () {
      expect(asDouble(null), 0);
      expect(asInt(null), 0);
    });

    test('product reads HSN and GST from API rows', () {
      final product = Product.fromRow({
        'id': 7,
        'name': 'Dolo 650',
        'code': 'D650',
        'batch': 'DL1',
        'hsn': '30049099',
        'gst': '12.00',
        'price': '30.50',
        'stock': '40',
        'expiry': '2028-05',
      });
      expect(product.hsn, '30049099');
      expect(product.gst, 12);
      expect(product.price, 30.5);
      expect(product.stock, 40);
      expect(Product.fromRow(const {'id': 8, 'name': 'Old'}).hsn, isEmpty);
      expect(Product.fromRow(const {'id': 8, 'name': 'Old'}).gst, 0);
    });
  });

  test('money and quantity formatting', () {
    expect(formatMoneyPlain(12.5), '12.50');
    expect(formatMoney(12.5), contains('12.50'));
  });
}
