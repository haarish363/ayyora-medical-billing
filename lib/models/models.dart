double asDouble(Object? value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

int asInt(Object? value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

String asString(Object? value) => value == null ? '' : value.toString();

DateTime? asDateTime(Object? value) {
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// A registered medical shop (store). Every store gets its own indexing code
/// (`storeCode`, e.g. `AYY-7K2M9Q`) and only sees its own tablets, customers
/// and bills.
class StoreAccount {
  const StoreAccount({
    required this.id,
    required this.storeCode,
    required this.medicalName,
    this.userName = '',
    this.phone = '',
    this.email = '',
    this.licenseNumber = '',
    this.emailVerified = false,
    this.createdAt,
  });

  final int id;
  final String storeCode;
  final String medicalName;
  final String userName;
  final String phone;
  final String email;
  final String licenseNumber;
  final bool emailVerified;
  final DateTime? createdAt;

  factory StoreAccount.fromRow(Map<String, dynamic> row) => StoreAccount(
        id: asInt(row['id']),
        storeCode: asString(row['store_code']),
        medicalName: asString(row['medical_name']),
        userName: asString(row['user_name']),
        phone: asString(row['phone']),
        email: asString(row['email']),
        licenseNumber: asString(row['license_number']),
        emailVerified: row['email_verified'] == true ||
            row['email_verified'] == 1 ||
            row['email_verified'] == 't',
        createdAt: asDateTime(row['created_at']),
      );
}

/// A logged-in session returned by login / registration OTP verification.
class AuthSession {
  const AuthSession({required this.token, required this.store, this.expiresAt});

  final String token;
  final StoreAccount store;
  final DateTime? expiresAt;
}

/// Result of asking the server to send (or resend) a 6-digit OTP email.
class OtpChallenge {
  const OtpChallenge({
    required this.email,
    this.expiresInSeconds = 300,
    this.resendAfterSeconds = 30,
    this.devCode,
  });

  final String email;
  final int expiresInSeconds;
  final int resendAfterSeconds;

  /// Only present when the server runs with OTP_DEV_MODE=true (local testing).
  final String? devCode;

  factory OtpChallenge.fromRow(
    Map<String, dynamic> row, {
    String fallbackEmail = '',
  }) {
    final email = asString(row['email']);
    final expires = asInt(row['expires_in_seconds']);
    final resend = asInt(row['resend_after_seconds']);
    return OtpChallenge(
      email: email.isEmpty ? fallbackEmail : email,
      expiresInSeconds: expires > 0 ? expires : 300,
      resendAfterSeconds: resend > 0 ? resend : 30,
      devCode: row['dev_code'] == null ? null : asString(row['dev_code']),
    );
  }
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.templateId,
    this.createdAt,
  });

  final int id;
  final String name;
  final String phone;
  final String address;
  final int? templateId;
  final DateTime? createdAt;

  factory Customer.fromRow(Map<String, dynamic> row) => Customer(
        id: asInt(row['id']),
        name: asString(row['name']),
        phone: asString(row['phone']),
        address: asString(row['address']),
        templateId:
            row['template_id'] == null ? null : asInt(row['template_id']),
        createdAt: asDateTime(row['created_at']),
      );
}

class Product {
  const Product({
    required this.id,
    required this.name,
    this.code = '',
    this.batch = '',
    this.hsn = '',
    this.gst = 0,
    this.price = 0,
    this.stock = 0,
    this.expiry,
  });

  final int id;
  final String name;
  final String code;
  final String batch;
  final String hsn;
  final double gst;
  final double price;
  final int stock;
  final String? expiry;

  factory Product.fromRow(Map<String, dynamic> row) => Product(
        id: asInt(row['id']),
        name: asString(row['name']),
        code: asString(row['code']),
        batch: asString(row['batch']),
        hsn: asString(row['hsn']),
        gst: asDouble(row['gst']),
        price: asDouble(row['price']),
        stock: asInt(row['stock']),
        expiry: row['expiry'] == null ? null : asString(row['expiry']),
      );
}

class CartLine {
  CartLine({
    required this.product,
    this.qty = 1,
    this.morning = 0,
    this.evening = 0,
    this.night = 0,
  });

  final Product product;
  int qty;
  int morning;
  int evening;
  int night;

  double get price => product.price;
  double get total => price * qty;

  bool get hasDosage => morning > 0 || evening > 0 || night > 0;
}

class BillTemplate {
  const BillTemplate({
    required this.id,
    required this.name,
    this.shopName = '',
    this.address = '',
    this.phone = '',
    this.gstin = '',
    this.footerNote = '',
    this.terms = '',
    this.thankYou = '',
  });

  final int id;
  final String name;
  final String shopName;
  final String address;
  final String phone;
  final String gstin;
  final String footerNote;
  final String terms;
  final String thankYou;

  factory BillTemplate.fromRow(Map<String, dynamic> row) => BillTemplate(
        id: asInt(row['id']),
        name: asString(row['name']),
        shopName: asString(row['shop_name']),
        address: asString(row['address']),
        phone: asString(row['phone']),
        gstin: asString(row['gstin']),
        footerNote: asString(row['footer_note']),
        terms: asString(row['terms']),
        thankYou: asString(row['thank_you']),
      );

  static const fallback = BillTemplate(id: 0, name: 'Default');
}

class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNo,
    required this.customerName,
    this.customerId,
    this.customerPhone = '',
    this.subtotal = 0,
    this.discount = 0,
    this.total = 0,
    this.templateId,
    this.note = '',
    this.createdAt,
  });

  final int id;
  final String invoiceNo;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final double subtotal;
  final double discount;
  final double total;
  final int? templateId;
  final String note;
  final DateTime? createdAt;

  factory Invoice.fromRow(Map<String, dynamic> row) => Invoice(
        id: asInt(row['id']),
        invoiceNo: asString(row['invoice_no']),
        customerId:
            row['customer_id'] == null ? null : asInt(row['customer_id']),
        customerName: asString(row['customer_name']),
        customerPhone: asString(row['customer_phone']),
        subtotal: asDouble(row['subtotal']),
        discount: asDouble(row['discount']),
        total: asDouble(row['total']),
        templateId:
            row['template_id'] == null ? null : asInt(row['template_id']),
        note: asString(row['note']),
        createdAt: asDateTime(row['created_at']),
      );
}

class InvoiceLine {
  const InvoiceLine({
    required this.productName,
    required this.qty,
    required this.price,
    required this.total,
    this.productId,
    this.morning = 0,
    this.evening = 0,
    this.night = 0,
  });

  final int? productId;
  final String productName;
  final int qty;
  final double price;
  final double total;
  final int morning;
  final int evening;
  final int night;

  factory InvoiceLine.fromRow(Map<String, dynamic> row) => InvoiceLine(
        productId: row['product_id'] == null ? null : asInt(row['product_id']),
        productName: asString(row['product_name']),
        qty: asInt(row['qty']),
        price: asDouble(row['price']),
        total: asDouble(row['total']),
        morning: asInt(row['morning']),
        evening: asInt(row['evening']),
        night: asInt(row['night']),
      );
}

class SavedInvoice {
  const SavedInvoice({required this.invoice, required this.items});

  final Invoice invoice;
  final List<InvoiceLine> items;
}

class DashboardStats {
  const DashboardStats({
    this.totalTablets = 0,
    this.todaySales = 0,
    this.todayBills = 0,
    this.totalEarnings = 0,
    this.totalBills = 0,
  });

  final int totalTablets;
  final double todaySales;
  final int todayBills;
  final double totalEarnings;
  final int totalBills;

  factory DashboardStats.fromRow(Map<String, dynamic> row) => DashboardStats(
        totalTablets: asInt(row['tablets']),
        todaySales: asDouble(row['today_sales']),
        todayBills: asInt(row['today_bills']),
        totalEarnings: asDouble(row['total_earnings']),
        totalBills: asInt(row['total_bills']),
      );
}

class CategorySale {
  const CategorySale({required this.category, required this.total});

  final String category;
  final double total;

  factory CategorySale.fromRow(Map<String, dynamic> row) => CategorySale(
        category: asString(row['category']),
        total: asDouble(row['total']),
      );
}

/// One tablet row read from the inward Excel sheet.
class InwardRow {
  const InwardRow({
    required this.rowNumber,
    required this.name,
    this.code = '',
    this.batch = '',
    this.hsn = '',
    this.gst,
    this.price = 0,
    this.qty = 0,
    this.freeQty = 0,
    this.expiry,
    this.error,
  });

  final int rowNumber;
  final String name;
  final String code;
  final String batch;
  final String hsn;

  /// GST percentage from the sheet, or null when the cell is blank (existing
  /// tablets keep their stored GST %).
  final double? gst;
  final double price;

  /// Total units added to stock: billed quantity plus [freeQty].
  final int qty;

  /// Free units included in [qty] (0 when the sheet has no Free column).
  final int freeQty;
  final String? expiry;
  final String? error;

  bool get isValid => error == null;
}

class ImportResult {
  const ImportResult({
    this.added = 0,
    this.updated = 0,
    this.errors = const [],
  });

  final int added;
  final int updated;
  final List<String> errors;

  int get total => added + updated;
}
