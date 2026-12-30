import 'package:shared_preferences/shared_preferences.dart';

/// Stores the "Remember Me" session token on the device.
///
/// Only the opaque session token is kept on the device; the password is never
/// stored. When Remember Me is unchecked the token is kept in memory only.
class SessionStore {
  static const String tokenKey = 'ayyora.session_token';

  Future<String?> readToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(tokenKey);
      return (token == null || token.isEmpty) ? null : token;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(tokenKey, token);
    } catch (_) {
      // Storage is best effort (e.g. unsupported test platform).
    }
  }

  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(tokenKey);
    } catch (_) {
      // Ignore storage errors on logout.
    }
  }
}
