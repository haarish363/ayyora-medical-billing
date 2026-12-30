import 'package:flutter/foundation.dart';

import '../data/app_repository.dart';
import '../data/session_store.dart';
import '../models/models.dart';

class AppState extends ChangeNotifier {
  AppState([AppRepository? repository, SessionStore? sessionStore])
      : _repo = repository ?? AppRepository(),
        _session = sessionStore ?? SessionStore() {
    _repo.onUnauthorized = _handleUnauthorized;
  }

  final AppRepository _repo;
  final SessionStore _session;

  bool loading = true;
  bool busy = false;
  String? error;

  /// The logged-in medical store, or null when the login screen is showing.
  StoreAccount? store;
  bool get isAuthenticated => store != null;

  List<Product> products = [];
  List<Customer> customers = [];
  List<BillTemplate> templates = [];
  List<Invoice> recentInvoices = [];
  List<CategorySale> categorySales = [];
  DashboardStats stats = const DashboardStats();

  /// Checks the API connection and restores a saved "Remember Me" session.
  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    Object? lastError;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await _repo.init();
        await _restoreSession();
        lastError = null;
        error = null;
        break;
      } catch (e) {
        lastError = e;
        if (attempt < 3) {
          await Future<void>.delayed(Duration(seconds: 2 * attempt));
        }
      }
    }
    if (lastError != null) {
      error = _readableError(lastError);
    }
    loading = false;
    notifyListeners();
  }

  Future<void> _restoreSession() async {
    final token = await _session.readToken();
    if (token == null) {
      _repo.setToken(null);
      store = null;
      return;
    }
    _repo.setToken(token);
    try {
      final account = await _repo.me();
      await refreshAll();
      store = account;
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.code == 'UNAUTHORIZED') {
        // Expired or revoked session: silently fall back to the login screen.
        _repo.setToken(null);
        store = null;
        _clearData();
        await _session.clear();
        return;
      }
      rethrow;
    }
  }

  /// Retry after a connection error. Keeps the current session when logged in.
  Future<void> retry() async {
    if (store == null) {
      await load();
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      await refreshAll();
      error = null;
    } catch (e) {
      error = _readableError(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() async {
    products = await _repo.products();
    customers = await _repo.customers();
    templates = await _repo.templates();
    recentInvoices = await _repo.recentInvoices();
    stats = await _repo.stats();
    categorySales = await _repo.categorySales();
    notifyListeners();
  }

  Future<void> refreshProducts() async {
    products = await _repo.products();
    stats = await _repo.stats();
    notifyListeners();
  }

  Future<void> refreshCustomers() async {
    customers = await _repo.customers();
    notifyListeners();
  }

  Future<void> refreshTemplates() async {
    templates = await _repo.templates();
    notifyListeners();
  }

  // ------------------------------------------------------------------- auth

  Future<OtpChallenge> registerAccount({
    required String medicalName,
    required String userName,
    required String phone,
    required String email,
    required String licenseNumber,
    required String password,
  }) {
    return _repo.register(
      medicalName: medicalName,
      userName: userName,
      phone: phone,
      email: email,
      licenseNumber: licenseNumber,
      password: password,
    );
  }

  Future<OtpChallenge> resendOtp({
    required String email,
    String purpose = 'register',
  }) {
    return _repo.resendOtp(email: email, purpose: purpose);
  }

  Future<OtpChallenge> forgotPassword({required String email}) {
    return _repo.forgotPassword(email: email);
  }

  /// Verifies the registration OTP, saves the store as verified and starts a
  /// logged-in session for it.
  Future<void> verifyRegistration({
    required String email,
    required String code,
  }) async {
    final session = await _repo.verifyRegistrationOtp(email: email, code: code);
    await _startSession(session, remember: true);
  }

  Future<String> verifyResetOtp({
    required String email,
    required String code,
  }) {
    return _repo.verifyResetOtp(email: email, code: code);
  }

  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String password,
  }) {
    return _repo.resetPassword(
      email: email,
      resetToken: resetToken,
      password: password,
    );
  }

  /// Logs in with Medical Name + password. Throws [ApiException] with code
  /// `EMAIL_NOT_VERIFIED` when the Gmail OTP is still pending.
  Future<void> login({
    required String medicalName,
    required String password,
    required bool rememberMe,
  }) async {
    final session = await _repo.login(
      medicalName: medicalName,
      password: password,
      rememberMe: rememberMe,
    );
    await _startSession(session, remember: rememberMe);
  }

  Future<void> _startSession(
    AuthSession session, {
    required bool remember,
  }) async {
    _repo.setToken(session.token);
    if (remember) {
      await _session.writeToken(session.token);
    } else {
      await _session.clear();
    }
    store = session.store;
    _clearData();
    loading = true;
    error = null;
    notifyListeners();
    try {
      await refreshAll();
      error = null;
    } catch (e) {
      // A rejected token sends the user back to login; other errors show the
      // retry screen for the logged-in store.
      error = store == null ? null : _readableError(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    try {
      await _repo.logout();
    } catch (_) {
      // Best effort: always clear the local session.
    }
    await _clearSession();
  }

  Future<void> _clearSession() async {
    _repo.setToken(null);
    store = null;
    error = null;
    loading = false;
    busy = false;
    _clearData();
    await _session.clear();
    notifyListeners();
  }

  void _handleUnauthorized() {
    if (store == null) return;
    _repo.setToken(null);
    store = null;
    error = null;
    loading = false;
    _clearData();
    _session.clear();
    notifyListeners();
  }

  void _clearData() {
    products = [];
    customers = [];
    templates = [];
    recentInvoices = [];
    categorySales = [];
    stats = const DashboardStats();
  }

  // ------------------------------------------------------------- data reads

  Future<List<Product>> searchProducts(String query) {
    return _repo.products(search: query);
  }

  BillTemplate templateById(int? id) {
    for (final template in templates) {
      if (template.id == id) return template;
    }
    return templates.isEmpty ? BillTemplate.fallback : templates.first;
  }

  Customer? customerByPhone(String phone) {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return null;
    for (final customer in customers) {
      if (customer.phone == trimmed) return customer;
    }
    return null;
  }

  // ---------------------------------------------------------------- products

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
    final product = await _repo.saveProduct(
      name: name,
      code: code,
      batch: batch,
      hsn: hsn,
      gst: gst,
      price: price,
      stock: stock,
      expiry: expiry,
    );
    await refreshProducts();
    return product;
  }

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
    final product = await _repo.saveProduct(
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
    await refreshProducts();
    return product;
  }

  Future<void> deleteProduct(int id) async {
    await _repo.deleteProduct(id);
    await refreshProducts();
  }

  // --------------------------------------------------------------- customers

  Future<Customer> addCustomer({
    required String name,
    required String phone,
    required String address,
    int? templateId,
  }) async {
    final customer = await _repo.addCustomer(
      name: name,
      phone: phone,
      address: address,
      templateId: templateId,
    );
    await refreshCustomers();
    return customer;
  }

  Future<void> updateCustomer({
    required int id,
    required String name,
    required String phone,
    required String address,
    int? templateId,
  }) async {
    await _repo.updateCustomer(
      id: id,
      name: name,
      phone: phone,
      address: address,
      templateId: templateId,
    );
    await refreshCustomers();
  }

  Future<void> deleteCustomer(int id) async {
    await _repo.deleteCustomer(id);
    await refreshCustomers();
  }

  // --------------------------------------------------------------- templates

  Future<void> saveTemplate({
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
    await _repo.saveTemplate(
      id: id,
      name: name,
      shopName: shopName,
      address: address,
      phone: phone,
      gstin: gstin,
      footerNote: footerNote,
      terms: terms,
      thankYou: thankYou,
    );
    await refreshTemplates();
  }

  Future<void> deleteTemplate(int id) async {
    await _repo.deleteTemplate(id);
    await refreshTemplates();
    await refreshCustomers();
  }

  // ---------------------------------------------------------------- invoices

  Future<SavedInvoice> createInvoice({
    required Customer? customer,
    required String customerName,
    required String customerPhone,
    required List<CartLine> lines,
    required double discount,
    int? templateId,
  }) async {
    busy = true;
    notifyListeners();
    try {
      final saved = await _repo.createInvoice(
        customer: customer,
        customerName: customerName,
        customerPhone: customerPhone,
        lines: lines,
        discount: discount,
        templateId: templateId,
      );
      products = await _repo.products();
      recentInvoices = await _repo.recentInvoices();
      stats = await _repo.stats();
      categorySales = await _repo.categorySales();
      return saved;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<SavedInvoice> invoiceById(int id) => _repo.invoiceById(id);

  Future<SavedInvoice> updateInvoice({
    required int invoiceId,
    required Customer? customer,
    required String customerName,
    required String customerPhone,
    required List<CartLine> lines,
    required double discount,
    int? templateId,
  }) async {
    busy = true;
    notifyListeners();
    try {
      final saved = await _repo.updateInvoice(
        invoiceId: invoiceId,
        customer: customer,
        customerName: customerName,
        customerPhone: customerPhone,
        lines: lines,
        discount: discount,
        templateId: templateId,
      );
      products = await _repo.products();
      recentInvoices = await _repo.recentInvoices();
      stats = await _repo.stats();
      categorySales = await _repo.categorySales();
      return saved;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  // ----------------------------------------------------------------- inward

  Future<ImportResult> importInward(List<InwardRow> rows) async {
    busy = true;
    notifyListeners();
    try {
      final result = await _repo.importInward(rows);
      await refreshAll();
      return result;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _readableError(Object e) {
    final text = e.toString();
    if (text.contains('password authentication failed')) {
      return 'The billing API could not log in to the database. Check the '
          'DATABASE_URL environment variable in Netlify.';
    }
    return text;
  }
}
