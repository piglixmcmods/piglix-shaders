import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, debugPrint;

class AiAuthException implements Exception {
  final String code;
  final String message;

  const AiAuthException(this.code, this.message);

  @override
  String toString() => 'AiAuthException($code): $message';
}

/// Abstract gateway so widget & service tests can verify anonymous auth flows cleanly.
abstract class AiAuthGateway {
  Future<String?> getCurrentUid();
  Future<String> signInAnonymouslyAndGetUid();
  Future<String?> getIdToken({bool forceRefresh = false});
}

class FirebaseAiAuthGateway implements AiAuthGateway {
  FirebaseAuth? _resolvedAuth() {
    if (kIsWeb && Firebase.apps.isEmpty) {
      return null;
    }
    if (Firebase.apps.isEmpty) {
      return null;
    }
    return FirebaseAuth.instance;
  }

  @override
  Future<String?> getCurrentUid() async {
    final auth = _resolvedAuth();
    return auth?.currentUser?.uid;
  }

  @override
  Future<String> signInAnonymouslyAndGetUid() async {
    if (Firebase.apps.isEmpty) {
      if (kIsWeb) {
        throw const AiAuthException(
          'AUTH_WEB_UNCONFIGURED',
          'AI Shader Studio is unavailable on Web until Firebase Web config is enabled. Try the Android app!',
        );
      }
      await Firebase.initializeApp();
    }

    final auth = FirebaseAuth.instance;
    final existing = auth.currentUser;
    if (existing != null) {
      return existing.uid;
    }

    final cred = await auth.signInAnonymously();
    final uid = cred.user?.uid;
    if (uid == null || uid.isEmpty) {
      throw const AiAuthException(
        'ANON_SIGNIN_EMPTY',
        'Could not establish an anonymous session. Please try again.',
      );
    }
    return uid;
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    final auth = _resolvedAuth();
    final user = auth?.currentUser;
    if (user == null) return null;
    return user.getIdToken(forceRefresh);
  }
}

/// Invisible Firebase Anonymous Authentication coordinator.
///
/// Limitations documented by design:
/// Anonymous UIDs are persisted by Firebase Auth on the device, NOT as permanent
/// hardware identity; clearing app data or reinstalling creates a new anonymous UID.
class AiAuthService {
  AiAuthService._();

  static AiAuthGateway gateway = FirebaseAiAuthGateway();
  static Future<String>? _inFlightInit;
  static String? _cachedUid;

  static String? get currentUid => _cachedUid;

  static void resetForTests([AiAuthGateway? customGateway]) {
    gateway = customGateway ?? FirebaseAiAuthGateway();
    _inFlightInit = null;
    _cachedUid = null;
  }

  /// Ensures an anonymous identity exists without showing any login screen.
  /// Restores an existing signed-in user whenever present.
  static Future<String> ensureAnonymousUser() async {
    final existing = await gateway.getCurrentUid().catchError((_) => null);
    if (existing != null && existing.isNotEmpty) {
      _cachedUid = existing;
      return existing;
    }

    final active = _inFlightInit;
    if (active != null) return active;

    final future = () async {
      try {
        final uid = await gateway.signInAnonymouslyAndGetUid();
        _cachedUid = uid;
        return uid;
      } on AiAuthException {
        rethrow;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[AiAuthService] Anonymous auth failed: $e');
        }
        throw const AiAuthException(
          'AUTH_FAILED',
          'Could not connect anonymous session. Please check your connection and try again.',
        );
      } finally {
        _inFlightInit = null;
      }
    }();

    _inFlightInit = future;
    return future;
  }

  /// Non-blocking startup warm-up called at app launch. Never crashes startup.
  static Future<void> warmUpSilently() async {
    try {
      await ensureAnonymousUser();
    } catch (_) {
      // Silently ignored on startup; AI Studio handles unavailable state cleanly.
    }
  }

  /// Returns a valid Firebase ID token, establishing an anonymous session first if needed.
  static Future<String> requireIdToken({bool forceRefresh = false}) async {
    await ensureAnonymousUser();
    final token = await gateway.getIdToken(forceRefresh: forceRefresh);
    if (token == null || token.isEmpty) {
      throw const AiAuthException(
        'MISSING_ID_TOKEN',
        'Session expired. Please retry.',
      );
    }
    return token;
  }
}
