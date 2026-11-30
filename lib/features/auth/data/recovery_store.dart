import 'package:shared_preferences/shared_preferences.dart';

abstract interface class RecoveryStore {
  Future<String?> read();
  Future<void> write(String? userId);
}

/// Only a user-id navigation marker. Passwords/tokens are never stored here;
/// Supabase SDK owns session and PKCE verifier persistence.
class PreferencesRecoveryStore implements RecoveryStore {
  SharedPreferencesAsync? _instance;
  SharedPreferencesAsync get _preferences =>
      _instance ??= SharedPreferencesAsync();
  static const _key = 'guitar_learning.recovery_user.v1';
  @override
  Future<String?> read() => _preferences.getString(_key);
  @override
  Future<void> write(String? userId) async {
    if (userId == null) {
      await _preferences.remove(_key);
    } else {
      await _preferences.setString(_key, userId);
    }
  }
}
