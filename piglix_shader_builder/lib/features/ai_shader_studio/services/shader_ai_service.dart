import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../vv_config.dart';
import '../models/shader_ai_patch.dart';
import 'ai_auth_service.dart';
import 'ai_credit_service.dart';
import 'shader_patch_service.dart';

class ShaderAiException implements Exception {
  final String code;
  final String message;
  final bool isQuotaOrUnavailable;
  final bool creditRefunded;

  const ShaderAiException(
    this.code,
    this.message, {
    this.isQuotaOrUnavailable = false,
    this.creditRefunded = false,
  });

  @override
  String toString() => 'ShaderAiException($code): $message';
}

class ShaderAiService {
  ShaderAiService._();

  static const int minPromptLength = 5;
  static const int maxPromptLength = 600;
  static const Duration _generateTimeout = Duration(seconds: 45);
  static const String _pendingPrefKey = 'piglix_ai_pending_idempotency_v1';
  static const Uuid _uuid = Uuid();

  static http.Client httpClient = http.Client();
  static String? _inMemoryPendingSig;
  static String? _inMemoryPendingKey;

  static void resetForTests({http.Client? client}) {
    httpClient = client ?? http.Client();
    _inMemoryPendingSig = null;
    _inMemoryPendingKey = null;
  }

  static String _buildRequestSignature(
    String cleanPrompt,
    Map<String, Object> snapshot,
  ) {
    final sortedKeys = snapshot.keys.toList()..sort();
    final canonical = {for (final k in sortedKeys) k: snapshot[k]};
    return '$cleanPrompt::${jsonEncode(canonical)}';
  }

  /// Resolves the same logical idempotency key across retries after timeouts,
  /// disconnects, lost responses, or app restarts, and generates a fresh key
  /// only when the user starts a new logical request.
  static Future<String> resolveOrCreateIdempotencyKey({
    required String prompt,
    required VVShaderConfig currentConfig,
  }) async {
    final cleanPrompt = prompt.trim();
    final snapshot = ShaderPatchService.snapshotForAi(currentConfig);
    final sig = _buildRequestSignature(cleanPrompt, snapshot);

    if (_inMemoryPendingSig == sig && _inMemoryPendingKey != null) {
      return _inMemoryPendingKey!;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingPrefKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> &&
            decoded['sig'] == sig &&
            decoded['key'] is String &&
            (decoded['key'] as String).isNotEmpty) {
          _inMemoryPendingSig = sig;
          _inMemoryPendingKey = decoded['key'] as String;
          return _inMemoryPendingKey!;
        }
      }

      final freshKey = _uuid.v4();
      _inMemoryPendingSig = sig;
      _inMemoryPendingKey = freshKey;
      await prefs.setString(
        _pendingPrefKey,
        jsonEncode({'sig': sig, 'key': freshKey}),
      );
      return freshKey;
    } catch (_) {
      final freshKey = _uuid.v4();
      _inMemoryPendingSig = sig;
      _inMemoryPendingKey = freshKey;
      return freshKey;
    }
  }

  static Future<void> clearPendingIdempotencyKey() async {
    _inMemoryPendingSig = null;
    _inMemoryPendingKey = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingPrefKey);
    } catch (_) {}
  }

  /// Sends a shader request to the Cloudflare Worker, validates the returned patch
  /// against the exact [VVShaderConfig] schema, and updates [AiCreditService].
  static Future<ShaderAiPatch> generateShaderPatch({
    required String prompt,
    required VVShaderConfig currentConfig,
    String? idempotencyKey,
    bool forceRefreshToken = false,
  }) async {
    final cleanPrompt = prompt.trim();
    if (cleanPrompt.length < minPromptLength) {
      throw const ShaderAiException(
        'PROMPT_TOO_SHORT',
        'Please describe your shader with at least 5 characters.',
      );
    }
    if (cleanPrompt.length > maxPromptLength) {
      throw const ShaderAiException(
        'PROMPT_TOO_LONG',
        'Please keep your shader description under 600 characters.',
      );
    }

    if (!AiBackendConfig.isConfigured) {
      throw const ShaderAiException(
        'BACKEND_UNCONFIGURED',
        'Current AI model is unavailable right now. Your credit has not been used. Please try again after some time.',
        isQuotaOrUnavailable: true,
      );
    }

    final snapshot = ShaderPatchService.snapshotForAi(currentConfig);
    final reqKey =
        idempotencyKey ??
        await resolveOrCreateIdempotencyKey(
          prompt: cleanPrompt,
          currentConfig: currentConfig,
        );

    try {
      final token = await AiAuthService.requireIdToken(
        forceRefresh: forceRefreshToken,
      );

      final response = await httpClient
          .post(
            AiBackendConfig.endpoint('/v1/ai/generate'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'X-Idempotency-Key': reqKey,
            },
            body: jsonEncode({
              'prompt': cleanPrompt,
              'idempotencyKey': reqKey,
              'currentConfig': snapshot,
            }),
          )
          .timeout(_generateTimeout);

      if (response.statusCode == 401 && !forceRefreshToken) {
        return await generateShaderPatch(
          prompt: cleanPrompt,
          currentConfig: currentConfig,
          idempotencyKey: reqKey,
          forceRefreshToken: true,
        );
      }

      final Map<String, dynamic>? body = _tryDecodeMap(response.body);
      final errCode =
          body?['error']?.toString() ?? 'HTTP_${response.statusCode}';
      final refunded = body?['creditRefunded'] == true;

      if (response.statusCode == 402) {
        await clearPendingIdempotencyKey();
        AiCreditService.updateFromGeneration(remainingCredits: 0);
        throw ShaderAiException(
          'INSUFFICIENT_CREDITS',
          body?['message']?.toString() ??
              "You've used all your free AI credits!",
        );
      }

      if (response.statusCode == 409) {
        // If server confirmed prior attempt with this key was already refunded or conflicted on hash,
        // rotate away from this stale key so the user's next tap uses a fresh attempt.
        if (refunded ||
            errCode == 'PRIOR_ATTEMPT_REFUNDED' ||
            errCode == 'IDEMPOTENCY_KEY_MISMATCH' ||
            errCode == 'RESERVATION_EXPIRED_OR_SUPERSEDED') {
          await clearPendingIdempotencyKey();
        }
        throw ShaderAiException(
          errCode,
          body?['message']?.toString() ??
              'This request is still processing. Please wait a moment and try again.',
          creditRefunded: refunded,
        );
      }

      if (response.statusCode == 429) {
        throw ShaderAiException(
          errCode,
          body?['message']?.toString() ??
              'Too many requests. Please wait a moment and try again.',
        );
      }

      if (response.statusCode == 503 || response.statusCode == 502) {
        if (refunded) {
          await clearPendingIdempotencyKey();
        }
        if (errCode == 'QUOTA_EXHAUSTED') {
          AiCreditService.creditState.value = AiCreditService.creditState.value
              .copyWith(quotaAvailable: false);
        }
        throw ShaderAiException(
          errCode,
          body?['message']?.toString() ??
              'Current AI model is unavailable right now. Your credit has not been used. Please try again after some time.',
          isQuotaOrUnavailable: true,
          creditRefunded: refunded,
        );
      }

      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          body == null) {
        if (refunded ||
            response.statusCode == 422 ||
            response.statusCode == 400) {
          await clearPendingIdempotencyKey();
        }
        throw ShaderAiException(
          errCode,
          body?['message']?.toString() ??
              'AI could not generate shader settings for this request. Your credit has not been used.',
          creditRefunded: refunded,
        );
      }

      final validatedPatch = ShaderPatchService.parseAndValidateResponse(
        body,
        currentConfig,
      );

      // Generation succeeded cleanly -> clear pending logical key for future distinct generations
      await clearPendingIdempotencyKey();

      AiCreditService.updateFromGeneration(
        remainingCredits: validatedPatch.remainingCredits,
        totalUsed: validatedPatch.totalUsed,
      );

      return validatedPatch;
    } on AiAuthException catch (e) {
      throw ShaderAiException(e.code, e.message);
    } on ShaderPatchValidationException catch (e) {
      await clearPendingIdempotencyKey();
      throw ShaderAiException(
        'INVALID_PATCH',
        'AI response did not pass shader validation (${e.message}). Your credit has not been used.',
        creditRefunded: true,
      );
    } on ShaderAiException {
      rethrow;
    } on TimeoutException {
      // Keep the same pending idempotencyKey intact so retrying recovers cached result or avoids double debit!
      throw const ShaderAiException(
        'TIMEOUT',
        'AI generation timed out. Retrying will safely reuse the same request without double-charging.',
        isQuotaOrUnavailable: true,
      );
    } catch (_) {
      // Keep pending idempotencyKey intact across dropped connections / lost HTTP responses
      throw const ShaderAiException(
        'NETWORK_ERROR',
        'Connection interrupted. Retrying will safely check your previous request without double-charging.',
        isQuotaOrUnavailable: true,
      );
    }
  }

  static Map<String, dynamic>? _tryDecodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}
