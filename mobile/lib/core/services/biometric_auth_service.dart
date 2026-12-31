import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricCredentials {
  final String email;
  final String password;
  final String serverUrl;

  const BiometricCredentials({
    required this.email,
    required this.password,
    required this.serverUrl,
  });
}

/// Optional on-device Biometric (Fingerprint / Face ID) login helper.
/// Biometric verification stays strictly on the device OS — never sent to the server.
class BiometricAuthService {
  BiometricAuthService._();
  static final BiometricAuthService instance = BiometricAuthService._();

  static const _storage = FlutterSecureStorage();
  static const _kEnabled = 'masar_bio_enabled';
  static const _kEmail = 'masar_bio_email';
  static const _kPass = 'masar_bio_pass';
  static const _kServer = 'masar_bio_server';

  final LocalAuthentication _auth = LocalAuthentication();

  Future<bool> isSupported() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasSavedCredentials() async {
    try {
      final enabled = await _storage.read(key: _kEnabled);
      final email = await _storage.read(key: _kEmail);
      final pass = await _storage.read(key: _kPass);
      return enabled == '1' && (email?.isNotEmpty ?? false) && (pass?.isNotEmpty ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<void> saveCredentials({
    required String email,
    required String password,
    required String serverUrl,
  }) async {
    try {
      await _storage.write(key: _kEnabled, value: '1');
      await _storage.write(key: _kEmail, value: email);
      await _storage.write(key: _kPass, value: password);
      await _storage.write(key: _kServer, value: serverUrl);
    } catch (_) {}
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _kEnabled);
      await _storage.delete(key: _kEmail);
      await _storage.delete(key: _kPass);
      await _storage.delete(key: _kServer);
    } catch (_) {}
  }

  Future<BiometricCredentials?> authenticateAndLoad() async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: 'استخدم البصمة أو بصمة الوجه لتسجيل الدخول إلى مسار',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (!ok) return null;
      final email = await _storage.read(key: _kEmail);
      final pass = await _storage.read(key: _kPass);
      final server = await _storage.read(key: _kServer) ?? '';
      if (email == null || email.isEmpty || pass == null || pass.isEmpty) {
        return null;
      }
      return BiometricCredentials(email: email, password: pass, serverUrl: server);
    } catch (_) {
      return null;
    }
  }
}
