enum AiPatchCategory {
  atmosphere,
  lighting,
  fog,
  water,
  colorGrading,
  surface,
  performance,
  biomes;

  String get displayLabel {
    switch (this) {
      case AiPatchCategory.atmosphere:
        return 'Sky & Atmosphere';
      case AiPatchCategory.lighting:
        return 'Lighting & Shadows';
      case AiPatchCategory.fog:
        return 'Fog & Air';
      case AiPatchCategory.water:
        return 'Water';
      case AiPatchCategory.colorGrading:
        return 'Color Grading';
      case AiPatchCategory.surface:
        return 'Surface PBR';
      case AiPatchCategory.performance:
        return 'Performance';
      case AiPatchCategory.biomes:
        return 'Biomes';
    }
  }

  static AiPatchCategory? tryParse(String raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}

enum AiPerformanceImpact {
  low,
  medium,
  high;

  String get label {
    switch (this) {
      case AiPerformanceImpact.low:
        return 'Low Impact';
      case AiPerformanceImpact.medium:
        return 'Balanced Impact';
      case AiPerformanceImpact.high:
        return 'High GPU Impact';
    }
  }

  static AiPerformanceImpact fromString(String? raw) {
    switch (raw) {
      case 'medium':
        return AiPerformanceImpact.medium;
      case 'high':
        return AiPerformanceImpact.high;
      case 'low':
      default:
        return AiPerformanceImpact.low;
    }
  }
}

class AiPatchChange {
  final AiPatchCategory category;
  final String field;
  final Object? oldValue;
  final Object newValue;
  final String reason;

  const AiPatchChange({
    required this.category,
    required this.field,
    required this.oldValue,
    required this.newValue,
    required this.reason,
  });

  String get shortFieldName {
    final parts = field.split('.');
    return parts.length > 1 ? parts.sublist(1).join('.') : field;
  }

  static String formatPatchValue(Object? value) {
    if (value == null) return 'default';
    if (value is bool) return value ? 'ON' : 'OFF';
    if (value is num) {
      if (value is int) return '$value';
      return value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
    }
    if (value is List) {
      final nums = value
          .map((e) => e is num ? e.toStringAsFixed(2) : e.toString())
          .join(', ');
      return '[$nums]';
    }
    return value.toString();
  }

  String formatValue(Object? value) => formatPatchValue(value);

  Map<String, dynamic> toJson() => {
    'category': category.name,
    'field': field,
    'oldValue': oldValue,
    'newValue': newValue,
    'reason': reason,
  };

  factory AiPatchChange.fromJson(Map<String, dynamic> json) {
    final rawField = json['field'] as String? ?? '';
    final prefix = rawField.split('.').first;
    final parsedCat =
        AiPatchCategory.tryParse(json['category'] as String? ?? '') ??
        _inferCategory(prefix);
    return AiPatchChange(
      category: parsedCat,
      field: rawField,
      oldValue: json['oldValue'],
      newValue: json['newValue'] ?? '',
      reason: json['reason'] as String? ?? '',
    );
  }

  static AiPatchCategory _inferCategory(String prefix) {
    if (prefix == 'atmosphere') return AiPatchCategory.atmosphere;
    if (prefix == 'lighting') return AiPatchCategory.lighting;
    if (prefix == 'fog') return AiPatchCategory.fog;
    if (prefix.startsWith('water')) return AiPatchCategory.water;
    if (prefix == 'colorGrading') return AiPatchCategory.colorGrading;
    if (prefix == 'surface') return AiPatchCategory.surface;
    if (prefix == 'performance') return AiPatchCategory.performance;
    return AiPatchCategory.biomes;
  }
}

class ShaderAiPatch {
  final String summary;
  final List<AiPatchChange> changes;
  final Map<String, Object> patch;
  final List<String> warnings;
  final AiPerformanceImpact performanceImpact;
  final String modelId;
  final String provider;
  final int? remainingCredits;
  final int? totalUsed;

  const ShaderAiPatch({
    required this.summary,
    required this.changes,
    required this.patch,
    this.warnings = const [],
    this.performanceImpact = AiPerformanceImpact.low,
    this.modelId = '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
    this.provider = 'cloudflare_workers_ai',
    this.remainingCredits,
    this.totalUsed,
  });

  List<AiPatchCategory> get categories {
    final seen = <AiPatchCategory>{};
    for (final c in changes) {
      seen.add(c.category);
    }
    return seen.toList(growable: false);
  }

  Map<String, dynamic> toJson() => {
    'summary': summary,
    'changes': changes.map((c) => c.toJson()).toList(growable: false),
    'patch': patch,
    'warnings': warnings,
    'performanceImpact': performanceImpact.name,
    'modelId': modelId,
    'provider': provider,
  };

  factory ShaderAiPatch.fromJson(Map<String, dynamic> json) {
    final rawChanges = json['changes'];
    final parsedChanges = <AiPatchChange>[];
    if (rawChanges is List) {
      for (final item in rawChanges) {
        if (item is Map<String, dynamic>) {
          parsedChanges.add(AiPatchChange.fromJson(item));
        } else if (item is Map) {
          parsedChanges.add(
            AiPatchChange.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawPatch = json['patch'];
    final parsedPatch = <String, Object>{};
    if (rawPatch is Map) {
      rawPatch.forEach((k, v) {
        if (k is String && v != null) {
          parsedPatch[k] = v;
        }
      });
    }

    final rawWarnings = json['warnings'];
    final parsedWarnings = <String>[];
    if (rawWarnings is List) {
      for (final w in rawWarnings) {
        if (w is String && w.isNotEmpty) {
          parsedWarnings.add(w);
        }
      }
    }

    return ShaderAiPatch(
      summary: json['summary'] as String? ?? 'AI generated shader preset',
      changes: parsedChanges,
      patch: parsedPatch,
      warnings: parsedWarnings,
      performanceImpact: AiPerformanceImpact.fromString(
        json['performanceImpact'] as String?,
      ),
      modelId:
          json['modelId'] as String? ??
          '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
      provider: json['provider'] as String? ?? 'cloudflare_workers_ai',
    );
  }
}
