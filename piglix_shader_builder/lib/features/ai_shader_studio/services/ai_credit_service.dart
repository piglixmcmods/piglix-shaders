import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:http/http.dart' as http;

import '../models/ai_credit_state.dart';
import 'ai_auth_service.dart';

class AiBackendConfig {
  AiBackendConfig._();

  /// Override at build time using:
  ///   flutter build ... --dart-define=AI_BACKEND_URL=https://your-worker.workers.dev
  static const String baseUrl = String.fromEnvironment(
    'AI_BACKEND_URL',
    defaultValue: 'https://piglix-ai-shader-studio.sopanxp.workers.dev',
  );

  static bool get isConfigured =>
      baseUrl.trim().isNotEmpty && Uri.tryParse(baseUrl)?.hasScheme == true;

  static Uri endpoint(String path) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$cleanBase$path');
  }
}

class AiCreditServiceException implements Exception {
  final String code;
  final String message;

  const AiCreditServiceException(this.code, this.message);

  @override
  String toString() => 'AiCreditServiceException($code): $message';
}

class AiCreditService {
  AiCreditService._();

  static final ValueNotifier<AiCreditState> creditState =
      ValueNotifier<AiCreditState>(const AiCreditState());

  static http.Client httpClient = http.Client();
  static const Duration _timeout = Duration(seconds: 12);

  static void resetForTests({http.Client? client, AiCreditState? initial}) {
    httpClient = client ?? http.Client();
    creditState.value = initial ?? const AiCreditState();
  }

  /// Syncs authoritative credit & interest status from D1 backend.
  static Future<AiCreditState> refreshCredits({
    bool forceRefreshToken = false,
  }) async {
    if (!AiBackendConfig.isConfigured) {
      final unconf = creditState.value.copyWith(isBackendConfigured: false);
      creditState.value = unconf;
      return unconf;
    }

    try {
      final token = await AiAuthService.requireIdToken(
        forceRefresh: forceRefreshToken,
      );
      final res = await httpClient
          .get(
            AiBackendConfig.endpoint('/v1/ai/credits'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(_timeout);

      if (res.statusCode == 401 && !forceRefreshToken) {
        return await refreshCredits(forceRefreshToken: true);
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCreditServiceException(
          'CREDITS_HTTP_${res.statusCode}',
          _extractSafeMessage(res.body) ??
              'Unable to load AI credits right now.',
        );
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        throw const AiCreditServiceException(
          'INVALID_CREDITS_RESPONSE',
          'Unexpected response from AI service.',
        );
      }

      final parsed = AiCreditState.fromJson(decoded);
      creditState.value = parsed;
      return parsed;
    } on AiAuthException catch (e) {
      throw AiCreditServiceException(e.code, e.message);
    } on AiCreditServiceException {
      rethrow;
    } on TimeoutException {
      throw const AiCreditServiceException(
        'TIMEOUT',
        'Connection timed out while checking AI credits.',
      );
    } catch (_) {
      throw const AiCreditServiceException(
        'NETWORK_ERROR',
        'No internet connection or AI service unreachable.',
      );
    }
  }

  static void updateFromGeneration({int? remainingCredits, int? totalUsed}) {
    final cur = creditState.value;
    creditState.value = cur.copyWith(
      remainingCredits: remainingCredits ?? cur.remainingCredits,
      totalUsed: totalUsed ?? cur.totalUsed,
      isLoaded: true,
    );
  }

  /// Submits the one-time non-personal credit interest form to Cloudflare D1.
  static Future<String> submitInterest({required bool interested}) async {
    try {
      final token = await AiAuthService.requireIdToken();
      final res = await httpClient
          .post(
            AiBackendConfig.endpoint('/v1/ai/interest'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'interested': interested}),
          )
          .timeout(_timeout);

      final decoded = _tryDecodeMap(res.body);
      if (res.statusCode == 409 &&
          decoded?['error']?.toString() == 'INTEREST_ALREADY_SUBMITTED') {
        creditState.value = creditState.value.copyWith(
          interestSubmitted: true,
          submittedInterested: decoded?['previousInterested'] as bool?,
          isLoaded: true,
        );
        throw AiCreditServiceException(
          'INTEREST_ALREADY_SUBMITTED',
          decoded?['message']?.toString() ??
              'Your feedback has already been submitted.',
        );
      }

      if (res.statusCode < 200 || res.statusCode >= 300 || decoded == null) {
        throw AiCreditServiceException(
          decoded?['error']?.toString() ?? 'INTEREST_FAILED_${res.statusCode}',
          decoded?['message']?.toString() ??
              'Could not submit your response right now. Please try again.',
        );
      }

      creditState.value = creditState.value.copyWith(
        interestSubmitted: true,
        submittedInterested: (decoded['interested'] as bool?) ?? interested,
        isLoaded: true,
      );

      return decoded['message']?.toString() ??
          (interested
              ? "Thank you for your interest! We're evaluating additional AI credits for our community, without a confirmed timeline or guarantee."
              : 'Thanks for your feedback! Your response helps us improve Piglix.');
    } on AiAuthException catch (e) {
      throw AiCreditServiceException(e.code, e.message);
    } on AiCreditServiceException {
      rethrow;
    } on TimeoutException {
      throw const AiCreditServiceException(
        'TIMEOUT',
        'Request timed out. Please try again.',
      );
    } catch (_) {
      throw const AiCreditServiceException(
        'NETWORK_ERROR',
        'Unable to submit feedback right now. Please check your connection.',
      );
    }
  }

  static Map<String, dynamic>? _tryDecodeMap(String body) {
    try {
      final d = jsonDecode(body);
      return d is Map<String, dynamic> ? d : null;
    } catch (_) {
      return null;
    }
  }

  static String? _extractSafeMessage(String body) =>
      _tryDecodeMap(body)?['message']?.toString();
}
