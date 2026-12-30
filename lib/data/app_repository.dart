import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/models.dart';

/// A readable error returned by the billing API (or by the network layer).
class ApiException implements Exception {
  ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.data = const {},
  });

  final String message;
  final int? statusCode;

  /// Machine readable code from the API, e.g. `EMAIL_NOT_VERIFIED`,
  /// `OTP_INVALID`, `OTP_COOLDOWN`, `UNAUTHORIZED`.
  final String? code;

  /// Extra fields returned with the error (for example `email` or
  /// `retry_after_seconds`).
  final Map<String, dynamic> data;

  @override
  String toString() => message;
}

/// Talks to the Netlify-hosted billing API, which owns the Postgres
/// connection. The app never sees the database password.
class AppRepository {
  AppRepository({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl;

  final http.Client _client;
  final String? _baseUrl;

  String? _token;

  /// Called when an authenticated request is rejected with HTTP 401, so the
  /// app can send the user back to the login screen.
  void Function()? onUnauthorized;

  static const Duration _timeout = Duration(seconds: 30);

  void setToken(String? token) {
    _token = (token == null || token.isEmpty) ? null : token;
  }

  String? get token => _token;

  Map<String, String> get _headers {
    final headers = <String, String>{
      'content-type': 'application/json; charset=utf-8',
      'accept': 'application/json',
    };
    final token = _token;
    if (token != null) headers['authorization'] = 'Bearer $token';
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    var base = (_baseUrl ?? ApiConfig.baseUrl).trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    final uri = Uri.parse('$base$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool authenticated = true,
  }) async {
    final uri = _uri(path, query);
    final encoded = body == null ? null : jsonEncode(body);
    final headers = _headers;
    http.Response response;
    try {
      final future = switch (method) {
        'GET' => _client.get(uri, headers: headers),
        'POST' => _client.post(uri, headers: headers, body: encoded),
        'PUT' => _client.put(uri, headers: headers, body: encoded),
        'DELETE' => _client.delete(uri, headers: headers, body: encoded),
        _ => throw ArgumentError('Unsupported method $method'),
      };
      response = await future.timeout(_timeout);
    } on TimeoutException {
      throw ApiException(
        'The billing API did not respond in time. Check your internet '
        'connection and try again.',
      );
    } catch (e) {
      throw ApiException(
        'Could not reach the billing API at ${ApiConfig.baseUrl}.\n\n'
        'Check the internet connection and the API URL in '
        'lib/config/api_config.dart.\n\n$e',
      );
    }

    final text = utf8.decode(response.bodyBytes);
    dynamic decoded;
    if (text.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(text);
      } catch (_) {
        decoded = null;
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final data = decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : const <String, dynamic>{};
      var message = 'API error ${response.statusCode}';
      if (data['error'] != null) {
        message = data['error'].toString();
      } else if (text.trim().isNotEmpty && text.length < 500) {
        message = text.trim();
      }
      final code = data['code']?.toString();
      if (response.statusCode == 401 &&
          authenticated &&
          _token != null &&
          code == 'UNAUTHORIZED') {
        onUnauthorized?.call();
      }
      throw ApiException(
        message,
        statusCode: response.statusCode,
        code: code,
        data: data,
      );
    }
    return decoded;
  }

  List<Map<String, dynamic>> _list(dynamic json) {
    if (json is! List) return const [];
    return json
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, dynamic> _map(dynamic json) {
    if (json is Map) return Map<String, dynamic>.from(json);
    throw ApiException('Unexpected response from the billing API');
  }

  SavedInvoice _savedInvoice(dynamic json) {
    final map = _map(json);
    final itemsJson = map['items'];
    final items = itemsJson is List
        ? itemsJson
            .whereType<Map>()
            .map((item) => InvoiceLine.fromRow(Map<String, dynamic>.from(item)))
            .toList()
        : <InvoiceLine>[];
    return SavedInvoice(
      invoice: Invoice.fromRow(_map(map['invoice'])),
      items: items,
    );
  }

  Future<void> init() async {
    await _request('GET', '/health', authenticated: false);
  }

  // ------------------------------------------------------------------- auth

  AuthSession _authSession(dynamic json) {
    final map = _map(json);
    final token = asString(map['token']);
    if (token.isEmpty) {
      throw ApiException('Unexpected response from the billing API');
    }
    return AuthSession(
      token: token,
      store: StoreAccount.fromRow(_map(map['store'])),
      expiresAt: asDateTime(map['expires_at']),
    );
  }

  /// Creates a new store account and asks the server to email a 6-digit OTP
  /// to the Gmail ID automatically.
  Future<OtpChallenge> register({
    required String medicalName,
    required String userName,
    required String phone,
    required String email,
    required String licenseNumber,
    required String password,
  }) async {
    final json = await _request(
      'POST',
      '/auth/register',
      authenticated: false,
      body: {
        'medical_name': medicalName.trim(),
        'user_name': userName.trim(),
        'phone': phone.trim(),
        'email': email.trim(),
        'license_number': licenseNumber.trim(),
        'password': password,
      },
    );
    return OtpChallenge.fromRow(_map(json), fallbackEmail: email.trim());
  }

  Future<OtpChallenge> resendOtp({
    required String email,
    String purpose = 'register',
  }) async {
    final json = await _request(
      'POST',
      '/auth/resend-otp',
      authenticated: false,
      body: {'email': email.trim(), 'purpose': purpose},
    );
    return OtpChallenge.fromRow(_map(json), fallbackEmail: email.trim());
  }

  Future<OtpChallenge> forgotPassword({required String email}) async {
    final json = await _request(
      'POST',
      '/auth/forgot-password',
      authenticated: false,
      body: {'email': email.trim()},
    );
    return OtpChallenge.fromRow(_map(json), fallbackEmail: email.trim());
  }

  /// Verifies the registration OTP. On success the server marks the Gmail ID
  /// as verified and returns a logged-in session for the new store.
  Future<AuthSession> verifyRegistrationOtp({
    required String email,
    required String code,
  }) async {
    final json = await _request(
      'POST',
      '/auth/verify-otp',
      authenticated: false,
      body: {'email': email.trim(), 'code': code.trim(), 'purpose': 'register'},
    );
    return _authSession(json);
  }

  /// Verifies a password-reset OTP and returns the short-lived reset token.
  Future<String> verifyResetOtp({
    required String email,
    required String code,
  }) async {
    final json = await _request(
      'POST',
      '/auth/verify-otp',
      authenticated: false,
      body: {'email': email.trim(), 'code': code.trim(), 'purpose': 'reset'},
    );
    final map = _map(json);
    final token = asString(map['reset_token']);
    if (token.isEmpty) {
      throw ApiException('Unexpected response from the billing API');
    }
    return token;
  }

  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String password,
  }) async {
    await _request(
      'POST',
      '/auth/reset-password',
      authenticated: false,
      body: {
        'email': email.trim(),
        'reset_token': resetToken,
        'password': password,
      },
    );
  }

  Future<AuthSession> login({
    required String medicalName,
    required String password,
    required bool rememberMe,
  }) async {
    final json = await _request(
      'POST',
      '/auth/login',
      authenticated: false,
      body: {
        'medical_name': medicalName.trim(),
        'password': password,
        'remember_me': rememberMe,
      },
    );
    return _authSession(json);
  }

  Future<StoreAccount> me() async {
    final json = await _request('GET', '/auth/me');
    return StoreAccount.fromRow(_map(json));
  }

  Future<void> logout() async {
    try {
      await _request('POST', '/auth/logout', authenticated: false);
    } finally {
      // The server call is best effort; the local token is always dropped.
    }
  }

  // ---------------------------------------------------------------- products

  Future<List<Product>> products({String search = ''}) async {
    final json = await _request(
      'GET',
      '/products',
      query: search.trim().isEmpty ? null : {'search': search.trim()},
    );
    return _list(json).map(Product.fromRow).toList();
  }

  Map<String, dynamic> _productPayload({
    required String name,
    required String code,
    required String batch,
    required double price,
    required int stock,
    String hsn = '',
    double gst = 0,
    String? expiry,
  }) {
    return {
      'name': name.trim(),
      'code': code.trim(),
      'batch': batch.trim(),
      'hsn': hsn.trim(),
      'gst': gst,
      'price': price,
      'stock': stock,
      'expiry': (expiry ?? '').trim(),
    };
  }

  Future<Product> saveProduct({
    int? id,
    required String name,
    required String code,
    required String batch,
    required double price,
    required int stock,
    String hsn = '',
    double gst = 0,
    String? expiry,
  }) async {
    final body = _productPayload(
      name: name,
      code: code,
      batch: batch,
      hsn: hsn,
      gst: gst,
      price: price,
      stock: stock,
      expiry: expiry,
    );
    final json = id == null
        ? await _request('POST', '/products', body: body)
        : await _request('PUT', '/products/$id', body: body);
    return Product.fromRow(_map(json));
  }

  Future<void> deleteProduct(int id) async {
    await _request('DELETE', '/products/$id');
  }

  // --------------------------------------------------------------- customers

  Future<List<Customer>> customers() async {
    final json = await _request('GET', '/customers');
    return _list(json).map(Customer.fromRow).toList();
  }

  Future<Customer?> customerByPhone(String phone) async {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return null;
    final json = await _request(
      'GET',
      '/customers/by-phone',
      query: {'phone': trimmed},
    );
    if (json == null) return null;
    return Customer.fromRow(_map(json));
  }

  Future<Customer> addCustomer({
    required String name,
    required String phone,
    required String address,
    int? templateId,
  }) async {
    final json = await _request('POST', '/customers', body: {
      'name': name.trim(),
      'phone': phone.trim(),
      'address': address.trim(),
      'template_id': templateId,
    });
    return Customer.fromRow(_map(json));
  }

  Future<void> updateCustomer({
    required int id,
    required String name,
    required String phone,
    required String address,
    int? templateId,
  }) async {
    await _request('PUT', '/customers/$id', body: {
      'name': name.trim(),
      'phone': phone.trim(),
      'address': address.trim(),
      'template_id': templateId,
    });
  }

  Future<void> deleteCustomer(int id) async {
    await _request('DELETE', '/customers/$id');
  }

  // --------------------------------------------------------------- templates

  Future<List<BillTemplate>> templates() async {
    final json = await _request('GET', '/templates');
    return _list(json).map(BillTemplate.fromRow).toList();
  }

  Future<BillTemplate> saveTemplate({
    int? id,
    required String name,
    required String shopName,
    required String address,
    required String phone,
    required String gstin,
    required String footerNote,
    required String terms,
    required String thankYou,
  }) async {
    final body = {
      'name': name.trim(),
      'shop_name': shopName.trim(),
      'address': address.trim(),
      'phone': phone.trim(),
      'gstin': gstin.trim(),
      'footer_note': footerNote.trim(),
      'terms': terms.trim(),
      'thank_you': thankYou.trim(),
    };
    final json = id == null
        ? await _request('POST', '/templates', body: body)
        : await _request('PUT', '/templates/$id', body: body);
    return BillTemplate.fromRow(_map(json));
  }

  Future<void> deleteTemplate(int id) async {
    await _request('DELETE', '/templates/$id');
  }

  // ---------------------------------------------------------------- invoices

  Future<List<Invoice>> recentInvoices({int limit = 25}) async {
    final json = await _request(
      'GET',
      '/invoices/recent',
      query: {'limit': '$limit'},
    );
    return _list(json).map(Invoice.fromRow).toList();
  }

  Future<SavedInvoice> invoiceById(int id) async {
    final json = await _request('GET', '/invoices/$id');
    return _savedInvoice(json);
  }

  Map<String, dynamic> _invoicePayload({
    required Customer? customer,
    required String customerName,
    required String customerPhone,
    required List<CartLine> lines,
    required double discount,
    int? templateId,
  }) {
    return {
      'customer_id': customer?.id,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'discount': discount,
      'template_id': templateId,
      'lines': [
        for (final line in lines)
          {
            'product_id': line.product.id,
            'name': line.product.name,
            'qty': line.qty,
            'morning': line.morning,
            'evening': line.evening,
            'night': line.night,
          },
      ],
    };
  }

  Future<SavedInvoice> createInvoice({
    required Customer? customer,
    required String customerName,
    required String customerPhone,
    required List<CartLine> lines,
    required double discount,
    int? templateId,
  }) async {
    if (lines.isEmpty) {
      throw ApiException('Add at least one tablet to the bill');
    }
    final json = await _request(
      'POST',
      '/invoices',
      body: _invoicePayload(
        customer: customer,
        customerName: customerName,
        customerPhone: customerPhone,
        lines: lines,
        discount: discount,
        templateId: templateId,
      ),
    );
    return _savedInvoice(json);
  }

  Future<SavedInvoice> updateInvoice({
    required int invoiceId,
    required Customer? customer,
    required String customerName,
    required String customerPhone,
    required List<CartLine> lines,
    required double discount,
    int? templateId,
  }) async {
    if (lines.isEmpty) {
      throw ApiException('Add at least one tablet to the bill');
    }
    final json = await _request(
      'PUT',
      '/invoices/$invoiceId',
      body: _invoicePayload(
        customer: customer,
        customerName: customerName,
        customerPhone: customerPhone,
        lines: lines,
        discount: discount,
        templateId: templateId,
      ),
    );
    return _savedInvoice(json);
  }

  // -------------------------------------------------------------- dashboard

  Future<DashboardStats> stats() async {
    final json = await _request('GET', '/stats');
    return DashboardStats.fromRow(_map(json));
  }

  Future<List<CategorySale>> categorySales() async {
    final json = await _request('GET', '/stats/categories');
    return _list(json).map(CategorySale.fromRow).toList();
  }

  // ----------------------------------------------------------------- inward

  Future<ImportResult> importInward(List<InwardRow> rows) async {
    final json = await _request('POST', '/inward/import', body: {
      'rows': [
        for (final row in rows)
          {
            'row_number': row.rowNumber,
            'name': row.name,
            'code': row.code,
            'batch': row.batch,
            'hsn': row.hsn,
            'gst': row.gst,
            'price': row.price,
            'qty': row.qty,
            'expiry': row.expiry,
            'error': row.error,
          },
      ],
    });
    final map = _map(json);
    final errors = map['errors'];
    return ImportResult(
      added: asInt(map['added']),
      updated: asInt(map['updated']),
      errors: errors is List
          ? errors.map((error) => error.toString()).toList()
          : const [],
    );
  }
}
