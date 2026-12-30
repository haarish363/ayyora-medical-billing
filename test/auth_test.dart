import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medic_billing/app.dart';
import 'package:medic_billing/data/app_repository.dart';
import 'package:medic_billing/data/session_store.dart';
import 'package:medic_billing/screens/auth/forgot_password_screen.dart';
import 'package:medic_billing/screens/auth/register_screen.dart';
import 'package:medic_billing/screens/auth/reset_password_screen.dart';
import 'package:medic_billing/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory copy of the Ayyora auth + store API used by the widget tests.
class FakeApi {
  final List<Map<String, dynamic>> stores = [];
  final Map<String, String> tokens = {}; // token -> email
  final Map<String, String> otps = {}; // 'email|purpose' -> code
  final Map<String, String> resetTokens = {}; // reset token -> email
  final Map<String, List<Map<String, dynamic>>> products = {};
  final Map<String, List<Map<String, dynamic>>> customers = {};
  final Map<String, List<Map<String, dynamic>>> templates = {};

  int requests = 0;
  bool expiredOtpOnLogin = false;
  int _nextId = 1;
  int _otpSeq = 0;

  Map<String, dynamic> seedStore({
    required String medicalName,
    required String email,
    required String password,
    bool verified = true,
    String? storeCode,
    String phone = '9876543210',
    String userName = 'Haris',
    String licenseNumber = 'LIC-001',
  }) {
    final id = _nextId++;
    final code = storeCode ?? 'AYY-T${(100000 + id).toString()}';
    final store = <String, dynamic>{
      'id': id,
      'store_code': code,
      'medical_name': medicalName,
      'user_name': userName,
      'phone': phone,
      'email': email.toLowerCase(),
      'license_number': licenseNumber,
      'password': password,
      'email_verified': verified,
      'created_at': '2026-12-30T10:00:00.000Z',
    };
    stores.add(store);
    products[code] = [
      {
        'id': _nextId++,
        'name': 'Paracetamol 650mg',
        'code': 'PARA650',
        'batch': 'B1',
        'price': 25.5,
        'stock': 12,
        'expiry': '2027-12-31',
      },
    ];
    customers[code] = [];
    templates[code] = [
      {
        'id': _nextId++,
        'name': 'Default Bill',
        'shop_name': medicalName.toUpperCase(),
        'address': '',
        'phone': phone,
        'gstin': '',
        'footer_note': 'Goods once sold will not be taken back.',
        'terms': '',
        'thank_you': 'Thank you! Visit again.',
      },
    ];
    return store;
  }

  Map<String, dynamic> _profile(Map<String, dynamic> store) {
    return {
      'id': store['id'],
      'store_code': store['store_code'],
      'medical_name': store['medical_name'],
      'user_name': store['user_name'],
      'phone': store['phone'],
      'email': store['email'],
      'license_number': store['license_number'],
      'email_verified': store['email_verified'],
      'created_at': store['created_at'],
    };
  }

  String _newOtp(String email, String purpose) {
    _otpSeq++;
    final code = (100000 + _otpSeq).toString();
    otps['$email|$purpose'] = code;
    return code;
  }

  void setOtp(String email, String purpose, String code) {
    otps['${email.toLowerCase()}|$purpose'] = code;
  }

  String? _otpFor(String email, String purpose) =>
      otps['${email.toLowerCase()}|$purpose'];

  Map<String, dynamic>? _storeByEmail(String email) {
    for (final store in stores) {
      if (store['email'] == email.toLowerCase()) return store;
    }
    return null;
  }

  String _issueToken(Map<String, dynamic> store) {
    final token = 'tok_${_nextId++}';
    tokens[token] = store['email'] as String;
    return token;
  }

  void revokeAllTokens() => tokens.clear();

  Map<String, dynamic>? _authorized(http.Request request) {
    final raw =
        request.headers['authorization'] ?? request.headers['Authorization'] ?? '';
    final token = raw.startsWith('Bearer ') ? raw.substring(7) : '';
    final email = tokens[token];
    if (email == null) return null;
    return _storeByEmail(email);
  }

  Future<http.Response> handle(http.Request request) async {
    requests++;
    final path = request.url.path.startsWith('/api')
        ? request.url.path.substring(4)
        : request.url.path;
    final method = request.method;
    final body = request.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;

    http.Response ok(Object? data, [int status = 200]) => http.Response.bytes(
          utf8.encode(jsonEncode(data)),
          status,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
    http.Response err(
      int status,
      String message, {
      String? code,
      Map<String, dynamic> extra = const {},
    }) =>
        ok({
          'error': message,
          if (code != null) 'code': code,
          ...extra,
        }, status);

    if (method == 'GET' && path == '/health') {
      return ok({'ok': true, 'database': 'midapp', 'mail': 'dev'});
    }

    if (path == '/auth/register' && method == 'POST') {
      final medicalName = (body['medical_name'] as String).trim();
      final email = (body['email'] as String).trim().toLowerCase();
      if (stores.any((s) =>
          s['email_verified'] == true &&
          s['medical_name'].toString().toLowerCase() ==
              medicalName.toLowerCase())) {
        return err(
          409,
          'This Medical Name is already registered. Please login instead.',
          code: 'MEDICAL_NAME_TAKEN',
        );
      }
      if (stores.any(
          (s) => s['email_verified'] == true && s['email'] == email)) {
        return err(
          409,
          'This Gmail ID is already registered. Please login instead.',
          code: 'EMAIL_TAKEN',
        );
      }
      stores.removeWhere((s) =>
          s['email_verified'] != true &&
          (s['email'] == email ||
              s['medical_name'].toString().toLowerCase() ==
                  medicalName.toLowerCase()));
      seedStore(
        medicalName: medicalName,
        email: email,
        password: body['password'] as String,
        phone: body['phone'] as String,
        userName: body['user_name'] as String,
        licenseNumber: body['license_number'] as String,
        verified: false,
      );
      final code = _newOtp(email, 'register');
      return ok({
        'ok': true,
        'email': email,
        'expires_in_seconds': 300,
        'resend_after_seconds': 30,
        'dev_code': code,
      }, 201);
    }

    if (path == '/auth/login' && method == 'POST') {
      final name = (body['medical_name'] as String).trim().toLowerCase();
      final password = body['password'] as String;
      Map<String, dynamic>? store;
      for (final item in stores) {
        if (item['medical_name'].toString().toLowerCase() == name) {
          store = item;
          break;
        }
      }
      if (store == null || store['password'] != password) {
        return err(401, 'Invalid Medical Name or password.',
            code: 'INVALID_CREDENTIALS');
      }
      if (store['email_verified'] != true) {
        return err(
          403,
          'Your Gmail ID is not verified yet. Please verify it with the OTP.',
          code: 'EMAIL_NOT_VERIFIED',
          extra: {
            'email': store['email'],
            'otp_expires_in_seconds': expiredOtpOnLogin ? 0 : 292,
          },
        );
      }
      final token = _issueToken(store);
      return ok({
        'token': token,
        'expires_at': '2027-06-01T00:00:00.000Z',
        'store': _profile(store),
      });
    }

    if (path == '/auth/verify-otp' && method == 'POST') {
      final email = (body['email'] as String).trim().toLowerCase();
      final purpose = (body['purpose'] as String?) ?? 'register';
      final code = (body['code'] as String).trim();
      final store = _storeByEmail(email);
      if (store == null) {
        return err(404, 'No registration found for this Gmail ID. Please register again.',
            code: 'STORE_NOT_FOUND');
      }
      if (_otpFor(email, purpose) != code) {
        return err(400, 'Incorrect OTP. 4 attempts left.',
            code: 'OTP_INVALID', extra: {'attempts_left': 4});
      }
      otps.remove('$email|$purpose');
      if (purpose == 'reset') {
        final resetToken = 'reset_${_nextId++}';
        resetTokens[resetToken] = email;
        return ok({
          'ok': true,
          'purpose': 'reset',
          'email': email,
          'reset_token': resetToken,
          'expires_in_seconds': 900,
        });
      }
      store['email_verified'] = true;
      final token = _issueToken(store);
      return ok({
        'token': token,
        'expires_at': '2027-06-01T00:00:00.000Z',
        'store': _profile(store),
      });
    }

    if (path == '/auth/resend-otp' && method == 'POST') {
      final email = (body['email'] as String).trim().toLowerCase();
      final purpose = (body['purpose'] as String?) ?? 'register';
      final store = _storeByEmail(email);
      if (store == null) {
        return err(404, 'No registration found for this Gmail ID. Please register first.',
            code: 'STORE_NOT_FOUND');
      }
      final code = _newOtp(email, purpose);
      return ok({
        'ok': true,
        'email': email,
        'expires_in_seconds': 300,
        'resend_after_seconds': 30,
        'dev_code': code,
      });
    }

    if (path == '/auth/forgot-password' && method == 'POST') {
      final email = (body['email'] as String).trim().toLowerCase();
      final store = _storeByEmail(email);
      if (store == null || store['email_verified'] != true) {
        return err(404, 'No account found with this Gmail ID.',
            code: 'STORE_NOT_FOUND');
      }
      final code = _newOtp(email, 'reset');
      return ok({
        'ok': true,
        'email': email,
        'expires_in_seconds': 300,
        'resend_after_seconds': 30,
        'dev_code': code,
      });
    }

    if (path == '/auth/reset-password' && method == 'POST') {
      final email = (body['email'] as String).trim().toLowerCase();
      final token = (body['reset_token'] as String?) ?? '';
      final password = body['password'] as String;
      if (resetTokens[token] != email) {
        return err(400, 'This password reset has expired. Please request a new OTP.',
            code: 'RESET_EXPIRED');
      }
      resetTokens.remove(token);
      final store = _storeByEmail(email)!;
      store['password'] = password;
      tokens.removeWhere((_, value) => value == email);
      return ok({'ok': true});
    }

    if (path == '/auth/me' && method == 'GET') {
      final store = _authorized(request);
      if (store == null) {
        return err(401, 'Your session has expired. Please login again.',
            code: 'UNAUTHORIZED');
      }
      return ok(_profile(store));
    }

    if (path == '/auth/logout' && method == 'POST') {
      final raw =
          request.headers['authorization'] ?? request.headers['Authorization'] ?? '';
      final token = raw.startsWith('Bearer ') ? raw.substring(7) : '';
      tokens.remove(token);
      return ok({'ok': true});
    }

    // Everything below needs a valid store session.
    final store = _authorized(request);
    if (store == null) {
      return err(401, 'Your session has expired. Please login again.',
          code: 'UNAUTHORIZED');
    }
    final code = store['store_code'] as String;

    if (method == 'GET' && path == '/products') {
      return ok(products[code] ?? []);
    }
    if (method == 'GET' && path == '/customers') {
      return ok(customers[code] ?? []);
    }
    if (method == 'GET' && path == '/templates') {
      return ok(templates[code] ?? []);
    }
    if (method == 'GET' && path == '/invoices/recent') {
      return ok(<Map<String, dynamic>>[]);
    }
    if (method == 'GET' && path == '/stats') {
      final stock = (products[code] ?? [])
          .fold<int>(0, (sum, p) => sum + (p['stock'] as int));
      return ok({
        'tablets': stock,
        'today_bills': 0,
        'today_sales': 0,
        'total_bills': 0,
        'total_earnings': 0,
      });
    }
    if (method == 'GET' && path == '/stats/categories') {
      return ok(<Map<String, dynamic>>[]);
    }
    return err(404, 'No API route for $method $path');
  }
}

class AuthHarness {
  AuthHarness(this.state, this.api);
  final AppState state;
  final FakeApi api;
}

Future<AuthHarness> pumpApp(
  WidgetTester tester, {
  Size size = const Size(1280, 900),
  FakeApi? api,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final fake = api ?? FakeApi();
  final state = AppState(
    AppRepository(
      client: MockClient(fake.handle),
      baseUrl: 'http://test.local/api',
    ),
    SessionStore(),
  );
  await state.load();
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: const MedicalBillingApp(),
    ),
  );
  await tester.pumpAndSettle();
  return AuthHarness(state, fake);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  expect(target, findsOneWidget, reason: 'key $key');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> enterKey(WidgetTester tester, String key, String text) async {
  final target = find.byKey(ValueKey(key));
  expect(target, findsOneWidget, reason: 'key $key');
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.enterText(target, text);
  await tester.pump();
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

Future<void> letSnackBarsExpire(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<String?> savedToken() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(SessionStore.tokenKey);
}

EditableText editableOf(WidgetTester tester, String key) {
  return tester.widget<EditableText>(
    find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(EditableText),
    ),
  );
}

Future<void> loginViaForm(
  WidgetTester tester, {
  required String medicalName,
  required String password,
}) async {
  await enterKey(tester, 'login-medical-name', medicalName);
  await enterKey(tester, 'login-password', password);
  await tapKey(tester, 'login-submit');
}

void main() {
  testWidgets('login screen shows Ayyora branding, validates and toggles password',
      (tester) async {
    final h = await pumpApp(tester, api: FakeApi()..seedStore(
      medicalName: 'Sri Balaji Medicals',
      email: 'clinic@gmail.com',
      password: 'Secret123',
    ));

    expect(find.text('Ayyora'), findsWidgets);
    expect(find.text('Medical Billing Application'), findsOneWidget);
    expect(find.text('Medical Name'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Remember Me'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('New to Ayyora?'), findsOneWidget);
    expect(find.text('New User / Register'), findsOneWidget);
    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);

    final before = h.api.requests;
    await tapKey(tester, 'login-submit');
    expect(find.text('Enter your medical name'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(h.api.requests, before, reason: 'validation must not call the API');

    await enterKey(tester, 'login-medical-name', 'Sri Balaji Medicals');
    await enterKey(tester, 'login-password', 'Secret123');
    expect(editableOf(tester, 'login-password').obscureText, isTrue);
    await tapKey(tester, 'login-password-toggle');
    expect(editableOf(tester, 'login-password').obscureText, isFalse);
    await tapKey(tester, 'login-password-toggle');
    expect(editableOf(tester, 'login-password').obscureText, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login with Remember Me opens dashboard with store code and logout works',
      (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Sri Balaji Medicals',
        email: 'clinic@gmail.com',
        password: 'Secret123',
        storeCode: 'AYY-ABC234',
      );
    final h = await pumpApp(tester, api: api);

    await loginViaForm(
      tester,
      medicalName: 'Sri Balaji Medicals',
      password: 'Secret123',
    );

    expect(h.state.isAuthenticated, isTrue);
    expect(h.state.store!.storeCode, 'AYY-ABC234');
    expect(find.text('Login to Your Account'), findsNothing);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Sri Balaji Medicals'), findsWidgets);
    expect(find.text('Store Code: AYY-ABC234'), findsOneWidget);

    final token = await savedToken();
    expect(token, isNotNull);
    expect(api.tokens.containsKey(token), isTrue,
        reason: 'token saved when Remember Me is checked');

    await tapKey(tester, 'sidebar-logout');
    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(await savedToken(), isNull);
    expect(api.tokens, isEmpty, reason: 'server session revoked on logout');
    expect(tester.takeException(), isNull);
  });

  testWidgets('login without Remember Me keeps the session in memory only',
      (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Sri Balaji Medicals',
        email: 'clinic@gmail.com',
        password: 'Secret123',
      );
    final h = await pumpApp(tester, api: api);

    await tapKey(tester, 'login-remember');
    await loginViaForm(
      tester,
      medicalName: 'Sri Balaji Medicals',
      password: 'Secret123',
    );

    expect(h.state.isAuthenticated, isTrue);
    expect(await savedToken(), isNull);
    expect(api.tokens, isNotEmpty);
  });

  testWidgets('unverified login opens OTP screen with countdown and verifies account',
      (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Pending Clinic',
        email: 'pending@gmail.com',
        password: 'Secret123',
        verified: false,
        storeCode: 'AYY-PEND01',
      )
      ..setOtp('pending@gmail.com', 'register', '654321');
    final h = await pumpApp(
      tester,
      api: api,
      size: const Size(360, 740),
    );

    await loginViaForm(
      tester,
      medicalName: 'Pending Clinic',
      password: 'Secret123',
    );

    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Verify Email OTP'), findsOneWidget);
    expect(find.text('Verify Your Email'), findsOneWidget);
    expect(find.text('pending@gmail.com'), findsOneWidget);
    expect(find.text('OTP expires in 04:52'), findsOneWidget);
    expect(find.text('Verify & Save'), findsOneWidget);
    expect(find.text('Resend OTP'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('OTP expires in 04:51'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await enterKey(tester, 'otp-field', '654321');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('otp-box-0')),
        matching: find.text('6'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('otp-box-5')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    await tapKey(tester, 'otp-verify');
    expect(h.state.isAuthenticated, isTrue);
    expect(h.state.store!.storeCode, 'AYY-PEND01');
    expect(find.text('Verify Email OTP'), findsNothing);
    expect(find.text('Ayyora'), findsWidgets);
    final token = await savedToken();
    expect(token, isNotNull);
    expect(api.tokens.containsKey(token), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration validates, emails OTP, resends and verifies into dashboard',
      (tester) async {
    final h = await pumpApp(tester);

    await tapKey(tester, 'login-register');
    expect(find.text('New User Registration'), findsOneWidget);
    expect(find.text('Create Your Ayyora Account'), findsOneWidget);
    expect(find.text('Send OTP to Gmail'), findsOneWidget);

    final before = h.api.requests;
    await tapKey(tester, 'register-submit');
    expect(find.text('Enter your medical name'), findsOneWidget);
    expect(find.text('Enter your user name'), findsOneWidget);
    expect(find.text('Enter your phone number'), findsOneWidget);
    expect(find.text('Enter your Gmail ID'), findsOneWidget);
    expect(find.text('Enter your shop license number'), findsOneWidget);
    expect(find.text('Enter a password'), findsOneWidget);
    expect(find.text('Re-enter your password'), findsOneWidget);
    expect(h.api.requests, before, reason: 'validation must not call the API');

    await enterKey(tester, 'register-medical-name', 'Ayyora Test Medicals');
    await enterKey(tester, 'register-user-name', 'Harish');
    await enterKey(tester, 'register-phone', '9876543210');
    await enterKey(tester, 'register-email', 'newclinic@gmail.com');
    await enterKey(tester, 'register-license', 'TN-LIC-2026');
    await enterKey(tester, 'register-password', 'Secret123');
    await enterKey(tester, 'register-confirm-password', 'Secret1234');
    await tapKey(tester, 'register-submit');
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(find.text('New User Registration'), findsOneWidget);

    await enterKey(tester, 'register-confirm-password', 'Secret123');
    await tapKey(tester, 'register-submit');

    // Store was created unverified and the OTP screen opened.
    expect(find.text('Verify Email OTP'), findsOneWidget);
    expect(find.text('newclinic@gmail.com'), findsOneWidget);
    expect(find.text('OTP expires in 05:00'), findsOneWidget);
    expect(h.api.stores.single['email_verified'], isFalse);
    final firstCode = h.api.otps['newclinic@gmail.com|register']!;
    expect(find.textContaining('your OTP is $firstCode'), findsOneWidget);
    expect(find.textContaining('Local dev mode'), findsOneWidget);

    // Wrong OTP shows the attempt error.
    await enterKey(tester, 'otp-field', '000000');
    await tapKey(tester, 'otp-verify');
    expect(find.text('Incorrect OTP. 4 attempts left.'), findsOneWidget);
    expect(h.state.isAuthenticated, isFalse);

    // Resend produces a fresh code and clears the boxes.
    await tapKey(tester, 'otp-resend');
    final secondCode = h.api.otps['newclinic@gmail.com|register']!;
    expect(secondCode, isNot(firstCode));
    expect(find.text('A new OTP was sent to newclinic@gmail.com'), findsOneWidget);
    expect(find.textContaining('your OTP is $secondCode'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('otp-box-0')),
        matching: find.text('0'),
      ),
      findsNothing,
    );

    await enterKey(tester, 'otp-field', secondCode);
    await tapKey(tester, 'otp-verify');

    expect(h.state.isAuthenticated, isTrue);
    expect(h.state.store!.email, 'newclinic@gmail.com');
    expect(h.state.store!.emailVerified, isTrue);
    expect(h.state.store!.storeCode, startsWith('AYY-'));
    expect(h.api.stores.single['email_verified'], isTrue);
    expect(find.text('Verify Email OTP'), findsNothing);
    expect(find.text('New User Registration'), findsNothing);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Store Code: ${h.state.store!.storeCode}'), findsOneWidget);
    final token = await savedToken();
    expect(token, isNotNull);
    expect(h.api.tokens.containsKey(token), isTrue);
    expect(tester.takeException(), isNull);

    await letSnackBarsExpire(tester);
  });

  testWidgets('expired OTP on login auto-resends a new code', (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Pending Clinic',
        email: 'pending@gmail.com',
        password: 'Secret123',
        verified: false,
      )
      ..setOtp('pending@gmail.com', 'register', '111111')
      ..expiredOtpOnLogin = true;
    final h = await pumpApp(tester, api: api, size: const Size(390, 844));

    await loginViaForm(
      tester,
      medicalName: 'Pending Clinic',
      password: 'Secret123',
    );

    // OTP screen opened with 0 seconds and automatically requested a new code.
    expect(find.text('Verify Email OTP'), findsOneWidget);
    expect(find.text('OTP expires in 05:00'), findsOneWidget);
    final freshCode = api.otps['pending@gmail.com|register']!;
    expect(freshCode, isNot('111111'));
    expect(find.textContaining('your OTP is $freshCode'), findsOneWidget);

    await enterKey(tester, 'otp-field', freshCode);
    await tapKey(tester, 'otp-verify');
    expect(h.state.isAuthenticated, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved Remember Me session restores the store on startup',
      (tester) async {
    final api = FakeApi();
    api.seedStore(
      medicalName: 'Saved Medicals',
      email: 'saved@gmail.com',
      password: 'Secret123',
      storeCode: 'AYY-SAVE99',
    );
    api.tokens['saved-token'] = 'saved@gmail.com';

    final h = await pumpApp(
      tester,
      api: api,
      prefs: {'ayyora.session_token': 'saved-token'},
    );

    expect(h.state.isAuthenticated, isTrue);
    expect(h.state.store!.medicalName, 'Saved Medicals');
    expect(find.text('Login to Your Account'), findsNothing);
    expect(find.text('Store Code: AYY-SAVE99'), findsOneWidget);
    expect(find.text('Sri Balaji'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired saved session falls back to login and clears the token',
      (tester) async {
    final api = FakeApi();
    api.seedStore(
      medicalName: 'Saved Medicals',
      email: 'saved@gmail.com',
      password: 'Secret123',
    );

    final h = await pumpApp(
      tester,
      api: api,
      prefs: {'ayyora.session_token': 'dead-token'},
    );

    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(await savedToken(), isNull);
    expect(api.tokens, isEmpty);
  });

  testWidgets('401 during a refresh logs out to the login screen', (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Sri Balaji Medicals',
        email: 'clinic@gmail.com',
        password: 'Secret123',
        storeCode: 'AYY-EXP123',
      );
    final h = await pumpApp(tester, api: api);
    await loginViaForm(
      tester,
      medicalName: 'Sri Balaji Medicals',
      password: 'Secret123',
    );
    expect(h.state.isAuthenticated, isTrue);
    expect(await savedToken(), isNotNull);

    api.revokeAllTokens();
    await expectLater(
      h.state.refreshAll(),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'UNAUTHORIZED'),
      ),
    );
    await tester.pumpAndSettle();

    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(await savedToken(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('forgot password sends OTP, resets password and allows login with new password',
      (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Sri Balaji Medicals',
        email: 'clinic@gmail.com',
        password: 'OldPass123',
        storeCode: 'AYY-RST456',
      );
    final h = await pumpApp(tester, api: api);

    await tapKey(tester, 'login-forgot');
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Forgot Your Password?'), findsOneWidget);

    await enterKey(tester, 'forgot-email', 'not-an-email');
    await tapKey(tester, 'forgot-submit');
    expect(find.text('Enter a valid Gmail ID'), findsOneWidget);

    await enterKey(tester, 'forgot-email', 'clinic@gmail.com');
    await tapKey(tester, 'forgot-submit');
    expect(find.text('Verify Email OTP'), findsOneWidget);
    expect(find.text('Verify OTP'), findsOneWidget);
    final code = api.otps['clinic@gmail.com|reset']!;
    expect(find.textContaining('your OTP is $code'), findsOneWidget);

    await enterKey(tester, 'otp-field', code);
    await tapKey(tester, 'otp-verify');
    expect(find.text('Reset Password'), findsOneWidget);
    expect(find.text('Create New Password'), findsOneWidget);
    expect(find.text('clinic@gmail.com'), findsOneWidget);

    await enterKey(tester, 'reset-password', 'NewPass456');
    await enterKey(tester, 'reset-confirm-password', 'Mismatch99');
    await tapKey(tester, 'reset-submit');
    expect(find.text('Passwords do not match'), findsOneWidget);

    await enterKey(tester, 'reset-confirm-password', 'NewPass456');
    await tapKey(tester, 'reset-submit');

    expect(
      find.text('Password updated. Please login with your new password.'),
      findsOneWidget,
    );
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(h.state.isAuthenticated, isFalse);

    // Old password no longer works.
    await loginViaForm(
      tester,
      medicalName: 'Sri Balaji Medicals',
      password: 'OldPass123',
    );
    expect(find.text('Invalid Medical Name or password.'), findsOneWidget);

    // New password logs in.
    await enterKey(tester, 'login-password', 'NewPass456');
    await tapKey(tester, 'login-submit');
    expect(h.state.isAuthenticated, isTrue);
    expect(h.state.store!.storeCode, 'AYY-RST456');
    expect(find.text('Store Code: AYY-RST456'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await letSnackBarsExpire(tester);
  });

  testWidgets('phone drawer shows store name, indexing code and logout', (tester) async {
    final api = FakeApi();
    api.seedStore(
      medicalName: 'Phone Medicals',
      email: 'phone@gmail.com',
      password: 'Secret123',
      storeCode: 'AYY-PH7890',
    );
    api.tokens['phone-token'] = 'phone@gmail.com';
    final h = await pumpApp(
      tester,
      api: api,
      size: const Size(360, 740),
      prefs: {'ayyora.session_token': 'phone-token'},
    );
    expect(h.state.isAuthenticated, isTrue);

    await tester.tap(find.byTooltip('Open menu').hitTestable().first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Phone Medicals'),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byKey(const ValueKey('store-code-label')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Store Code: AYY-PH7890'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tapKey(tester, 'sidebar-logout');
    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(await savedToken(), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet icon rail shows the store code and logout', (tester) async {
    final api = FakeApi();
    api.seedStore(
      medicalName: 'Tablet Medicals',
      email: 'tablet@gmail.com',
      password: 'Secret123',
      storeCode: 'AYY-TAB123',
    );
    api.tokens['tablet-token'] = 'tablet@gmail.com';
    final h = await pumpApp(
      tester,
      api: api,
      size: const Size(820, 900),
      prefs: {'ayyora.session_token': 'tablet-token'},
    );
    expect(h.state.isAuthenticated, isTrue);
    expect(find.text('AYY-TAB123'), findsOneWidget);
    expect(find.byKey(const ValueKey('rail-logout')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapKey(tester, 'rail-logout');
    expect(h.state.isAuthenticated, isFalse);
    expect(find.text('Login to Your Account'), findsOneWidget);
    expect(await savedToken(), isNull);
  });

  testWidgets('auth pages render without overflow on a 360px phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = FakeApi()
      ..seedStore(
        medicalName: 'Small Phone Medicals',
        email: 'small@gmail.com',
        password: 'Secret123',
      );
    final state = AppState(
      AppRepository(
        client: MockClient(api.handle),
        baseUrl: 'http://test.local/api',
      ),
      SessionStore(),
    );
    await state.load();

    Widget wrap(Widget child) {
      return ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(home: child),
      );
    }

    // Registration screen.
    await tester.pumpWidget(wrap(const RegisterScreen()));
    await tester.pumpAndSettle();
    expect(find.text('New User Registration'), findsOneWidget);
    expect(find.text('Send OTP to Gmail'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Forgot password screen.
    await tester.pumpWidget(wrap(const ForgotPasswordScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Reset password screen.
    await tester.pumpWidget(
      wrap(
        const ResetPasswordScreen(
          email: 'someone.with.a.long.email.address@gmail.com',
          resetToken: 'reset-token',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reset Password'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('login and registration are laid out as a split panel on desktop',
      (tester) async {
    final api = FakeApi()
      ..seedStore(
        medicalName: 'Desktop Medicals',
        email: 'desktop@gmail.com',
        password: 'Secret123',
      );
    await pumpApp(tester, api: api, size: const Size(1440, 900));
    expect(find.text('Login to Your Account'), findsOneWidget);
    // Wide layout hero shows the feature highlights next to the form.
    expect(find.text('One account for every medical store'), findsOneWidget);
    expect(find.text('Gmail OTP protected registration'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tapKey(tester, 'login-register');
    expect(find.text('New User Registration'), findsOneWidget);
    expect(find.text('Create Your Ayyora Account'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The form sits inside a white AuthCard on wide screens.
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('register-submit')),
        matching: find.byType(Container),
      ),
      findsWidgets,
    );
  });
}
