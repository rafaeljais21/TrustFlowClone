import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps the Supabase sign-in session in the phone's encrypted keystore
/// (Android Keystore / iOS Keychain) instead of plain app preferences, so a
/// copied or rooted app folder does not hand over a working login.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage();

  static const _key = 'trustflow_session';
  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(key: _key, value: persistSessionString);
}
