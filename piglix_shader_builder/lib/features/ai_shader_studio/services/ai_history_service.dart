import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/ai_history_item.dart';
import '../models/shader_ai_patch.dart';
import '../widgets/ai_prompt_suggestions.dart';

/// Local on-device persistence for every successful AI Shader Studio response.
/// Stored cleanly inside SharedPreferences across Android, iOS, Desktop, and Web.
class AiHistoryStore {
  AiHistoryStore._();

  static const String _storageKey = 'piglix_ai_generation_history_v1';
  static const int kMaxHistoryItems = 50;
  static const Uuid _uuid = Uuid();

  static final ValueNotifier<List<AiHistoryItem>> items =
      ValueNotifier<List<AiHistoryItem>>(const []);

  static bool _initialized = false;
  static Future<void>? _inFlightInit;

  @visibleForTesting
  static void resetForTests([List<AiHistoryItem>? initial]) {
    _initialized = false;
    _inFlightInit = null;
    items.value = List<AiHistoryItem>.unmodifiable(initial ?? const []);
  }

  static Future<void> init() async {
    if (_initialized) return;
    if (_inFlightInit != null) return _inFlightInit;
    _inFlightInit = _loadFromDisk();
    try {
      await _inFlightInit;
      _initialized = true;
    } finally {
      _inFlightInit = null;
    }
  }

  static Future<void> _loadFromDisk() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) {
        items.value = const [];
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        items.value = const [];
        return;
      }
      final loaded = <AiHistoryItem>[];
      for (final entry in decoded) {
        if (entry is Map) {
          loaded.add(AiHistoryItem.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
      loaded.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      items.value = List<AiHistoryItem>.unmodifiable(
        loaded.take(kMaxHistoryItems),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AiHistoryStore] Load notice: $e');
      }
    }
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        items.value.map((e) => e.toJson()).toList(growable: false),
      );
      await prefs.setString(_storageKey, encoded);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AiHistoryStore] Persist notice: $e');
      }
    }
  }

  /// Derives a clean, readable pack title for History and My Shaders display.
  static String deriveTitle(String prompt, String summary) {
    final cleanPrompt = prompt.trim();
    for (final idea in kAiPromptIdeas) {
      if (cleanPrompt.toLowerCase() == idea.prompt.trim().toLowerCase() ||
          cleanPrompt.toLowerCase() == idea.label.toLowerCase()) {
        return idea.label;
      }
    }

    var candidate = cleanPrompt.isNotEmpty ? cleanPrompt : summary.trim();
    candidate = candidate.replaceFirst(
      RegExp(
        r'^(please\s+|create\s+(a|an|the)?\s+|make\s+(the|my|a|an)?\s+|design\s+(a|an)?\s+|build\s+(a|an)?\s+|craft\s+(a|an)?\s+|transform\s+(the)?\s+|improve\s+|style\s+request:\s*|performance\s+style:\s*)',
        caseSensitive: false,
      ),
      '',
    );
    candidate = candidate.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    // Trim after punctuation if the first clause is already descriptive
    final punctIdx = candidate.indexOf(RegExp(r'[.!?,;]'));
    if (punctIdx >= 8) {
      candidate = candidate.substring(0, punctIdx).trim();
    }

    final words = candidate
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(5)
        .toList();
    if (words.isEmpty) return 'AI Shader Preset';

    final titled = words
        .map((w) {
          if (w.length <= 1) return w.toUpperCase();
          return '${w[0].toUpperCase()}${w.substring(1)}';
        })
        .join(' ');
    if (titled.length <= 36) return titled;
    return '${titled.substring(0, 33).trimRight()}...';
  }

  static Future<AiHistoryItem> recordGeneration({
    required String prompt,
    required ShaderAiPatch patch,
    required String targetPackName,
  }) async {
    await init();
    final item = AiHistoryItem(
      id: _uuid.v4(),
      name: deriveTitle(prompt, patch.summary),
      prompt: prompt.trim(),
      targetPackName: targetPackName,
      patch: patch,
      createdAt: DateTime.now(),
    );

    final next = <AiHistoryItem>[item, ...items.value];
    if (next.length > kMaxHistoryItems) {
      next.removeRange(kMaxHistoryItems, next.length);
    }
    items.value = List<AiHistoryItem>.unmodifiable(next);
    await _persist();
    return item;
  }

  static Future<void> removeItem(String id) async {
    await init();
    final next = items.value.where((e) => e.id != id).toList(growable: false);
    items.value = List<AiHistoryItem>.unmodifiable(next);
    await _persist();
  }
}
