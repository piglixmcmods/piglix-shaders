import 'dart:convert';
import 'dart:ui' show Color;

import '../../../vv_config.dart';
import '../../../vv_generator.dart';
import '../models/shader_ai_patch.dart';

class ShaderPatchValidationException implements Exception {
  final String message;
  const ShaderPatchValidationException(this.message);

  @override
  String toString() => 'ShaderPatchValidationException: $message';
}

class ShaderPatchApplyResult {
  final VVShaderConfig previousConfig;
  final VVShaderConfig updatedConfig;
  final ValidationReport validationReport;

  const ShaderPatchApplyResult({
    required this.previousConfig,
    required this.updatedConfig,
    required this.validationReport,
  });

  VVShaderConfig rollback() => previousConfig;
}

enum _FieldKind { boolKind, colorKind, doubleKind, intKind, enumKind, vec3Kind }

class _AllowlistSpec {
  final AiPatchCategory category;
  final _FieldKind kind;
  final double? min;
  final double? max;
  final Set<String>? enumValues;

  const _AllowlistSpec({
    required this.category,
    required this.kind,
    this.min,
    this.max,
    this.enumValues,
  });
}

Map<String, _AllowlistSpec> _waterPresetSpecs(String prefix) => {
  '$prefix.cdom': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 15.0,
  ),
  '$prefix.chlorophyll': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 10.0,
  ),
  '$prefix.suspendedSediment': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 300.0,
  ),
  '$prefix.biomeWaterColorContribution': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 1.0,
  ),
  '$prefix.wavesFrequency': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.01,
    max: 3.0,
  ),
  '$prefix.wavesOctaves': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.intKind,
    min: 1,
    max: 30,
  ),
  '$prefix.wavesDepth': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 3.0,
  ),
  '$prefix.wavesSpeed': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.01,
    max: 10.0,
  ),
  '$prefix.wavesMix': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 0.0,
    max: 1.0,
  ),
  '$prefix.wavesShape': const _AllowlistSpec(
    category: AiPatchCategory.water,
    kind: _FieldKind.doubleKind,
    min: 1.0,
    max: 10.0,
  ),
};

Map<String, _AllowlistSpec> _colorGroupSpecs(String prefix) => {
  'colorGrading.${prefix}Contrast': const _AllowlistSpec(
    category: AiPatchCategory.colorGrading,
    kind: _FieldKind.vec3Kind,
    min: 0.0,
    max: 4.0,
  ),
  'colorGrading.${prefix}Gain': const _AllowlistSpec(
    category: AiPatchCategory.colorGrading,
    kind: _FieldKind.vec3Kind,
    min: 0.0,
    max: 10.0,
  ),
  'colorGrading.${prefix}Gamma': const _AllowlistSpec(
    category: AiPatchCategory.colorGrading,
    kind: _FieldKind.vec3Kind,
    min: 0.0,
    max: 4.0,
  ),
  'colorGrading.${prefix}Offset': const _AllowlistSpec(
    category: AiPatchCategory.colorGrading,
    kind: _FieldKind.vec3Kind,
    min: -1.0,
    max: 1.0,
  ),
  'colorGrading.${prefix}Saturation': const _AllowlistSpec(
    category: AiPatchCategory.colorGrading,
    kind: _FieldKind.vec3Kind,
    min: 0.0,
    max: 10.0,
  ),
};

/// Strict, explicit schema allowlist matching [VVShaderConfig] and [validateConfig].
class ShaderPatchService {
  ShaderPatchService._();

  static const int maxPatchFields = 22;
  static const int maxPatchBytes = 12 * 1024;
  static const int _maxJsonDepth = 4;
  static const Set<String> _forbiddenKeys = {
    '__proto__',
    'constructor',
    'prototype',
  };
  static final RegExp _hexRegex = RegExp(r'^#[0-9A-Fa-f]{6}$');

  static void _assertSafeStructure(Object? node, [int depth = 0]) {
    if (depth > _maxJsonDepth) {
      throw const ShaderPatchValidationException(
        'JSON nesting exceeds safety limit.',
      );
    }
    if (node is List) {
      for (final item in node) {
        _assertSafeStructure(item, depth + 1);
      }
      return;
    }
    if (node is Map) {
      for (final entry in node.entries) {
        final key = entry.key.toString();
        if (_forbiddenKeys.contains(key)) {
          throw ShaderPatchValidationException('Forbidden object key: $key');
        }
        _assertSafeStructure(entry.value, depth + 1);
      }
    }
  }

  static const Set<String> _validLightTypes = {'point_light', 'static_light'};
  static const Set<String> _validShadowStyles = {
    'soft_shadows',
    'blocky_shadows',
  };
  static const Set<String> _validMoods = {
    'dynamic',
    'vibrant',
    'savanna',
    'frost',
    'moody',
  };
  static const Set<String> _validTempTypes = {
    'white_balance',
    'color_temperature',
  };
  static const Set<String> _validTiers = {'low', 'medium', 'high', 'ultra'};

  static final Map<String, _AllowlistSpec> _allowlist = {
    'activeMood': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.enumKind,
      enumValues: _validMoods,
    ),
    // Atmosphere
    'atmosphere.autoDeriveZenith': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.boolKind,
    ),
    'atmosphere.noonZenith': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.sunsetZenith': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.nightZenith': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.sunriseZenith': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.noonHorizon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.sunsetHorizon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.nightHorizon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.sunriseHorizon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.colorKind,
    ),
    'atmosphere.rayleighNoon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 11.0,
    ),
    'atmosphere.rayleighSunset': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 11.0,
    ),
    'atmosphere.rayleighNight': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 11.0,
    ),
    'atmosphere.rayleighSunrise': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 11.0,
    ),
    'atmosphere.sunGlowNoon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 60.0,
    ),
    'atmosphere.sunGlowSunset': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 60.0,
    ),
    'atmosphere.sunGlowSunrise': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 60.0,
    ),
    'atmosphere.sunGlareNoon': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.01,
      max: 50.0,
    ),
    'atmosphere.sunGlareSunset': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.01,
      max: 50.0,
    ),
    'atmosphere.sunGlareSunrise': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.01,
      max: 50.0,
    ),
    'atmosphere.moonGlow': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 20.0,
    ),
    'atmosphere.horizonHazeScale': const _AllowlistSpec(
      category: AiPatchCategory.atmosphere,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 2.0,
    ),
    // Lighting
    'lighting.sunBrightnessMultiplier': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 2.0,
    ),
    'lighting.sunColorNoon': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.sunColorSunset': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.sunColorSunrise': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.nightMoonColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.moonIlluminance': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 20.0,
    ),
    'lighting.moonColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.ambientIlluminance': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 5.0,
    ),
    'lighting.ambientColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.skyIntensity': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 1.0,
    ),
    'lighting.emissiveDesaturation': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 1.0,
    ),
    'lighting.torchesColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.lanternsColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.soulFireColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.candlesColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.redstoneColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.endRodColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.copperColor': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.colorKind,
    ),
    'lighting.torchesLightType': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.enumKind,
      enumValues: _validLightTypes,
    ),
    'lighting.lanternsLightType': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.enumKind,
      enumValues: _validLightTypes,
    ),
    'lighting.soulFireLightType': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.enumKind,
      enumValues: _validLightTypes,
    ),
    'lighting.candlesLightType': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.enumKind,
      enumValues: _validLightTypes,
    ),
    'lighting.shadowStyle': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.enumKind,
      enumValues: _validShadowStyles,
    ),
    'lighting.shadowTexelSize': const _AllowlistSpec(
      category: AiPatchCategory.lighting,
      kind: _FieldKind.intKind,
      min: 1,
      max: 1024,
    ),
    // Fog
    'fog.airFogColor': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.colorKind,
    ),
    'fog.airFogStart': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.05,
      max: 0.99,
    ),
    'fog.airFogEnd': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 1.0,
    ),
    'fog.weatherFogColor': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.colorKind,
    ),
    'fog.weatherFogStart': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.05,
      max: 0.99,
    ),
    'fog.weatherFogEnd': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 1.0,
    ),
    'fog.waterFogColor': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.colorKind,
    ),
    'fog.waterFogEnd': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 12.0,
      max: 120.0,
    ),
    'fog.volumetricMaxDensity': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.002,
      max: 0.25,
    ),
    'fog.volumetricZeroDensityHeight': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 50.0,
      max: 320.0,
    ),
    'fog.volumetricMaxDensityHeight': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: -64.0,
      max: 200.0,
    ),
    'fog.hazeScatteringColor': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.colorKind,
    ),
    'fog.underwaterVolumeDensity': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.002,
      max: 0.08,
    ),
    'fog.caveWaterVisibility': const _AllowlistSpec(
      category: AiPatchCategory.fog,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 1.0,
    ),
    // Water Global & Presets
    'waterGlobal.wavesEnabled': const _AllowlistSpec(
      category: AiPatchCategory.water,
      kind: _FieldKind.boolKind,
    ),
    'waterGlobal.causticsEnabled': const _AllowlistSpec(
      category: AiPatchCategory.water,
      kind: _FieldKind.boolKind,
    ),
    'waterGlobal.causticsPower': const _AllowlistSpec(
      category: AiPatchCategory.water,
      kind: _FieldKind.intKind,
      min: 1,
      max: 6,
    ),
    'waterGlobal.causticsScale': const _AllowlistSpec(
      category: AiPatchCategory.water,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 5.0,
    ),
    ..._waterPresetSpecs('waterTropical'),
    ..._waterPresetSpecs('waterOcean'),
    ..._waterPresetSpecs('waterDeepOcean'),
    ..._waterPresetSpecs('waterRiver'),
    ..._waterPresetSpecs('waterSwamp'),
    // Color Grading
    'colorGrading.toneMappingOperator': _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.enumKind,
      enumValues: ColorGradingConfig.validOperators,
    ),
    'colorGrading.temperatureEnabled': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.boolKind,
    ),
    'colorGrading.temperatureType': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.enumKind,
      enumValues: _validTempTypes,
    ),
    'colorGrading.temperature': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.doubleKind,
      min: 1000.0,
      max: 15000.0,
    ),
    'colorGrading.highlightsEnabled': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.boolKind,
    ),
    'colorGrading.highlightsMin': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.doubleKind,
      min: 1.0,
      max: 4.0,
    ),
    'colorGrading.shadowsEnabled': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.boolKind,
    ),
    'colorGrading.shadowsMax': const _AllowlistSpec(
      category: AiPatchCategory.colorGrading,
      kind: _FieldKind.doubleKind,
      min: 0.1,
      max: 1.0,
    ),
    ..._colorGroupSpecs('midtones'),
    ..._colorGroupSpecs('highlights'),
    ..._colorGroupSpecs('shadows'),
    // Surface PBR
    'surface.metalness': const _AllowlistSpec(
      category: AiPatchCategory.surface,
      kind: _FieldKind.intKind,
      min: 0,
      max: 255,
    ),
    'surface.emissive': const _AllowlistSpec(
      category: AiPatchCategory.surface,
      kind: _FieldKind.intKind,
      min: 0,
      max: 255,
    ),
    'surface.roughness': const _AllowlistSpec(
      category: AiPatchCategory.surface,
      kind: _FieldKind.intKind,
      min: 0,
      max: 255,
    ),
    'surface.subsurface': const _AllowlistSpec(
      category: AiPatchCategory.surface,
      kind: _FieldKind.intKind,
      min: 0,
      max: 255,
    ),
    // Performance
    'performance.activeTier': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.enumKind,
      enumValues: _validTiers,
    ),
    'performance.octavesLow': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 30,
    ),
    'performance.octavesMedium': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 30,
    ),
    'performance.octavesHigh': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 30,
    ),
    'performance.texelLow': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 1024,
    ),
    'performance.texelMedium': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 1024,
    ),
    'performance.texelHigh': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.intKind,
      min: 1,
      max: 1024,
    ),
    'performance.exportAllTiers': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.boolKind,
    ),
    'performance.styleIntensityLite': const _AllowlistSpec(
      category: AiPatchCategory.performance,
      kind: _FieldKind.boolKind,
    ),
    // Biomes global overworld overrides
    'biomeOverrides.global.skyColor': const _AllowlistSpec(
      category: AiPatchCategory.biomes,
      kind: _FieldKind.colorKind,
    ),
    'biomeOverrides.global.waterSurfaceColor': const _AllowlistSpec(
      category: AiPatchCategory.biomes,
      kind: _FieldKind.colorKind,
    ),
    'biomeOverrides.global.waterSurfaceOpacity': const _AllowlistSpec(
      category: AiPatchCategory.biomes,
      kind: _FieldKind.doubleKind,
      min: 0.0,
      max: 1.0,
    ),
    'biomeOverrides.global.grassColor': const _AllowlistSpec(
      category: AiPatchCategory.biomes,
      kind: _FieldKind.colorKind,
    ),
    'biomeOverrides.global.foliageColor': const _AllowlistSpec(
      category: AiPatchCategory.biomes,
      kind: _FieldKind.colorKind,
    ),
  };

  static bool isAllowedField(String fieldPath) =>
      _allowlist.containsKey(fieldPath);

  static String _colorToHex(Color c) {
    final rgb = (c.toARGB32() & 0x00FFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();
    return '#$rgb';
  }

  static Color _hexToColor(String hex) {
    final clean = hex.substring(1).toUpperCase();
    return Color(int.parse('FF$clean', radix: 16));
  }

  /// Creates a compact JSON snapshot of the user's current editable shader parameters.
  static Map<String, Object> snapshotForAi(VVShaderConfig c) {
    return {
      'activeMood': c.activeMood,
      'atmosphere.autoDeriveZenith': c.atmosphere.autoDeriveZenith,
      'atmosphere.noonHorizon': _colorToHex(c.atmosphere.noonHorizon),
      'atmosphere.sunsetHorizon': _colorToHex(c.atmosphere.sunsetHorizon),
      'atmosphere.nightHorizon': _colorToHex(c.atmosphere.nightHorizon),
      'atmosphere.sunriseHorizon': _colorToHex(c.atmosphere.sunriseHorizon),
      'atmosphere.rayleighNoon': c.atmosphere.rayleighNoon,
      'atmosphere.rayleighSunset': c.atmosphere.rayleighSunset,
      'atmosphere.rayleighNight': c.atmosphere.rayleighNight,
      'atmosphere.sunGlowSunset': c.atmosphere.sunGlowSunset,
      'atmosphere.moonGlow': c.atmosphere.moonGlow,
      'lighting.sunBrightnessMultiplier': c.lighting.sunBrightnessMultiplier,
      'lighting.sunColorSunset': _colorToHex(c.lighting.sunColorSunset),
      'lighting.moonIlluminance': c.lighting.moonIlluminance,
      'lighting.moonColor': _colorToHex(c.lighting.moonColor),
      'lighting.ambientIlluminance': c.lighting.ambientIlluminance,
      'lighting.skyIntensity': c.lighting.skyIntensity,
      'lighting.shadowStyle': c.lighting.shadowStyle,
      'fog.airFogColor': _colorToHex(c.fog.airFogColor),
      'fog.airFogStart': c.fog.airFogStart,
      'fog.airFogEnd': c.fog.airFogEnd,
      'fog.weatherFogStart': c.fog.weatherFogStart,
      'fog.weatherFogEnd': c.fog.weatherFogEnd,
      'fog.waterFogColor': _colorToHex(c.fog.waterFogColor),
      'fog.waterFogEnd': c.fog.waterFogEnd,
      'fog.volumetricMaxDensity': c.fog.volumetricMaxDensity,
      'waterGlobal.wavesEnabled': c.waterGlobal.wavesEnabled,
      'waterGlobal.causticsEnabled': c.waterGlobal.causticsEnabled,
      'waterTropical.cdom': c.waterTropical.cdom,
      'waterTropical.wavesDepth': c.waterTropical.wavesDepth,
      'colorGrading.toneMappingOperator': c.colorGrading.toneMappingOperator,
      'colorGrading.temperature': c.colorGrading.temperature,
      'colorGrading.midtonesSaturation': c.colorGrading.midtonesSaturation,
      'colorGrading.midtonesContrast': c.colorGrading.midtonesContrast,
      'surface.roughness': c.surface.roughness,
      'performance.activeTier': c.performance.activeTier.name,
      'performance.styleIntensityLite': c.performance.styleIntensityLite,
    };
  }

  /// Resolves the current value of any allowlisted field for diff display.
  static Object? readFieldValue(VVShaderConfig cfg, String path) {
    final g = cfg.biomeOverrides.global;
    switch (path) {
      case 'activeMood':
        return cfg.activeMood;
      case 'atmosphere.autoDeriveZenith':
        return cfg.atmosphere.autoDeriveZenith;
      case 'atmosphere.noonZenith':
        return _colorToHex(cfg.atmosphere.noonZenith);
      case 'atmosphere.sunsetZenith':
        return _colorToHex(cfg.atmosphere.sunsetZenith);
      case 'atmosphere.nightZenith':
        return _colorToHex(cfg.atmosphere.nightZenith);
      case 'atmosphere.sunriseZenith':
        return _colorToHex(cfg.atmosphere.sunriseZenith);
      case 'atmosphere.noonHorizon':
        return _colorToHex(cfg.atmosphere.noonHorizon);
      case 'atmosphere.sunsetHorizon':
        return _colorToHex(cfg.atmosphere.sunsetHorizon);
      case 'atmosphere.nightHorizon':
        return _colorToHex(cfg.atmosphere.nightHorizon);
      case 'atmosphere.sunriseHorizon':
        return _colorToHex(cfg.atmosphere.sunriseHorizon);
      case 'atmosphere.rayleighNoon':
        return cfg.atmosphere.rayleighNoon;
      case 'atmosphere.rayleighSunset':
        return cfg.atmosphere.rayleighSunset;
      case 'atmosphere.rayleighNight':
        return cfg.atmosphere.rayleighNight;
      case 'atmosphere.rayleighSunrise':
        return cfg.atmosphere.rayleighSunrise;
      case 'atmosphere.sunGlowNoon':
        return cfg.atmosphere.sunGlowNoon;
      case 'atmosphere.sunGlowSunset':
        return cfg.atmosphere.sunGlowSunset;
      case 'atmosphere.sunGlowSunrise':
        return cfg.atmosphere.sunGlowSunrise;
      case 'atmosphere.sunGlareNoon':
        return cfg.atmosphere.sunGlareNoon;
      case 'atmosphere.sunGlareSunset':
        return cfg.atmosphere.sunGlareSunset;
      case 'atmosphere.sunGlareSunrise':
        return cfg.atmosphere.sunGlareSunrise;
      case 'atmosphere.moonGlow':
        return cfg.atmosphere.moonGlow;
      case 'atmosphere.horizonHazeScale':
        return cfg.atmosphere.horizonHazeScale;
      case 'lighting.sunBrightnessMultiplier':
        return cfg.lighting.sunBrightnessMultiplier;
      case 'lighting.sunColorNoon':
        return _colorToHex(cfg.lighting.sunColorNoon);
      case 'lighting.sunColorSunset':
        return _colorToHex(cfg.lighting.sunColorSunset);
      case 'lighting.sunColorSunrise':
        return _colorToHex(cfg.lighting.sunColorSunrise);
      case 'lighting.nightMoonColor':
        return _colorToHex(cfg.lighting.nightMoonColor);
      case 'lighting.moonIlluminance':
        return cfg.lighting.moonIlluminance;
      case 'lighting.moonColor':
        return _colorToHex(cfg.lighting.moonColor);
      case 'lighting.ambientIlluminance':
        return cfg.lighting.ambientIlluminance;
      case 'lighting.ambientColor':
        return _colorToHex(cfg.lighting.ambientColor);
      case 'lighting.skyIntensity':
        return cfg.lighting.skyIntensity;
      case 'lighting.emissiveDesaturation':
        return cfg.lighting.emissiveDesaturation;
      case 'lighting.torchesColor':
        return _colorToHex(cfg.lighting.torches.color);
      case 'lighting.lanternsColor':
        return _colorToHex(cfg.lighting.lanterns.color);
      case 'lighting.soulFireColor':
        return _colorToHex(cfg.lighting.soulFire.color);
      case 'lighting.candlesColor':
        return _colorToHex(cfg.lighting.candles.color);
      case 'lighting.redstoneColor':
        return _colorToHex(cfg.lighting.redstone.color);
      case 'lighting.endRodColor':
        return _colorToHex(cfg.lighting.endRod.color);
      case 'lighting.copperColor':
        return _colorToHex(cfg.lighting.copper.color);
      case 'lighting.torchesLightType':
        return cfg.lighting.torches.lightType;
      case 'lighting.lanternsLightType':
        return cfg.lighting.lanterns.lightType;
      case 'lighting.soulFireLightType':
        return cfg.lighting.soulFire.lightType;
      case 'lighting.candlesLightType':
        return cfg.lighting.candles.lightType;
      case 'lighting.shadowStyle':
        return cfg.lighting.shadowStyle;
      case 'lighting.shadowTexelSize':
        return cfg.lighting.shadowTexelSize;
      case 'fog.airFogColor':
        return _colorToHex(cfg.fog.airFogColor);
      case 'fog.airFogStart':
        return cfg.fog.airFogStart;
      case 'fog.airFogEnd':
        return cfg.fog.airFogEnd;
      case 'fog.weatherFogColor':
        return _colorToHex(cfg.fog.weatherFogColor);
      case 'fog.weatherFogStart':
        return cfg.fog.weatherFogStart;
      case 'fog.weatherFogEnd':
        return cfg.fog.weatherFogEnd;
      case 'fog.waterFogColor':
        return _colorToHex(cfg.fog.waterFogColor);
      case 'fog.waterFogEnd':
        return cfg.fog.waterFogEnd;
      case 'fog.volumetricMaxDensity':
        return cfg.fog.volumetricMaxDensity;
      case 'fog.volumetricZeroDensityHeight':
        return cfg.fog.volumetricZeroDensityHeight;
      case 'fog.volumetricMaxDensityHeight':
        return cfg.fog.volumetricMaxDensityHeight;
      case 'fog.hazeScatteringColor':
        return _colorToHex(cfg.fog.hazeScatteringColor);
      case 'fog.underwaterVolumeDensity':
        return cfg.fog.underwaterVolumeDensity;
      case 'fog.caveWaterVisibility':
        return cfg.fog.caveWaterVisibility;
      case 'waterGlobal.wavesEnabled':
        return cfg.waterGlobal.wavesEnabled;
      case 'waterGlobal.causticsEnabled':
        return cfg.waterGlobal.causticsEnabled;
      case 'waterGlobal.causticsPower':
        return cfg.waterGlobal.causticsPower;
      case 'waterGlobal.causticsScale':
        return cfg.waterGlobal.causticsScale;
      case 'colorGrading.toneMappingOperator':
        return cfg.colorGrading.toneMappingOperator;
      case 'colorGrading.temperatureEnabled':
        return cfg.colorGrading.temperatureEnabled;
      case 'colorGrading.temperatureType':
        return cfg.colorGrading.temperatureType;
      case 'colorGrading.temperature':
        return cfg.colorGrading.temperature;
      case 'colorGrading.highlightsEnabled':
        return cfg.colorGrading.highlightsEnabled;
      case 'colorGrading.highlightsMin':
        return cfg.colorGrading.highlightsMin;
      case 'colorGrading.shadowsEnabled':
        return cfg.colorGrading.shadowsEnabled;
      case 'colorGrading.shadowsMax':
        return cfg.colorGrading.shadowsMax;
      case 'colorGrading.midtonesContrast':
        return cfg.colorGrading.midtonesContrast;
      case 'colorGrading.midtonesGain':
        return cfg.colorGrading.midtonesGain;
      case 'colorGrading.midtonesGamma':
        return cfg.colorGrading.midtonesGamma;
      case 'colorGrading.midtonesOffset':
        return cfg.colorGrading.midtonesOffset;
      case 'colorGrading.midtonesSaturation':
        return cfg.colorGrading.midtonesSaturation;
      case 'colorGrading.highlightsContrast':
        return cfg.colorGrading.highlightsContrast;
      case 'colorGrading.highlightsGain':
        return cfg.colorGrading.highlightsGain;
      case 'colorGrading.highlightsGamma':
        return cfg.colorGrading.highlightsGamma;
      case 'colorGrading.highlightsOffset':
        return cfg.colorGrading.highlightsOffset;
      case 'colorGrading.highlightsSaturation':
        return cfg.colorGrading.highlightsSaturation;
      case 'colorGrading.shadowsContrast':
        return cfg.colorGrading.shadowsContrast;
      case 'colorGrading.shadowsGain':
        return cfg.colorGrading.shadowsGain;
      case 'colorGrading.shadowsGamma':
        return cfg.colorGrading.shadowsGamma;
      case 'colorGrading.shadowsOffset':
        return cfg.colorGrading.shadowsOffset;
      case 'colorGrading.shadowsSaturation':
        return cfg.colorGrading.shadowsSaturation;
      case 'surface.metalness':
        return cfg.surface.metalness;
      case 'surface.emissive':
        return cfg.surface.emissive;
      case 'surface.roughness':
        return cfg.surface.roughness;
      case 'surface.subsurface':
        return cfg.surface.subsurface;
      case 'performance.activeTier':
        return cfg.performance.activeTier.name;
      case 'performance.octavesLow':
        return cfg.performance.octavesLow;
      case 'performance.octavesMedium':
        return cfg.performance.octavesMedium;
      case 'performance.octavesHigh':
        return cfg.performance.octavesHigh;
      case 'performance.texelLow':
        return cfg.performance.texelLow;
      case 'performance.texelMedium':
        return cfg.performance.texelMedium;
      case 'performance.texelHigh':
        return cfg.performance.texelHigh;
      case 'performance.exportAllTiers':
        return cfg.performance.exportAllTiers;
      case 'performance.styleIntensityLite':
        return cfg.performance.styleIntensityLite;
      case 'biomeOverrides.global.skyColor':
        return g.skyColor != null ? _colorToHex(g.skyColor!) : null;
      case 'biomeOverrides.global.waterSurfaceColor':
        return g.waterSurfaceColor != null
            ? _colorToHex(g.waterSurfaceColor!)
            : null;
      case 'biomeOverrides.global.waterSurfaceOpacity':
        return g.waterSurfaceOpacity;
      case 'biomeOverrides.global.grassColor':
        return g.grassColor != null ? _colorToHex(g.grassColor!) : null;
      case 'biomeOverrides.global.foliageColor':
        return g.foliageColor != null ? _colorToHex(g.foliageColor!) : null;
      default:
        return _readWaterPresetField(cfg, path);
    }
  }

  static Object? _readWaterPresetField(VVShaderConfig cfg, String path) {
    final dot = path.indexOf('.');
    if (dot == -1) return null;
    final prefix = path.substring(0, dot);
    final key = path.substring(dot + 1);
    final WaterPresetConfig? preset = switch (prefix) {
      'waterTropical' => cfg.waterTropical,
      'waterOcean' => cfg.waterOcean,
      'waterDeepOcean' => cfg.waterDeepOcean,
      'waterRiver' => cfg.waterRiver,
      'waterSwamp' => cfg.waterSwamp,
      _ => null,
    };
    if (preset == null) return null;
    return switch (key) {
      'cdom' => preset.cdom,
      'chlorophyll' => preset.chlorophyll,
      'suspendedSediment' => preset.suspendedSediment,
      'biomeWaterColorContribution' => preset.biomeWaterColorContribution,
      'wavesFrequency' => preset.wavesFrequency,
      'wavesOctaves' => preset.wavesOctaves,
      'wavesDepth' => preset.wavesDepth,
      'wavesSpeed' => preset.wavesSpeed,
      'wavesMix' => preset.wavesMix,
      'wavesShape' => preset.wavesShape,
      _ => null,
    };
  }

  static Object _validateValue(String path, Object? raw, _AllowlistSpec spec) {
    switch (spec.kind) {
      case _FieldKind.boolKind:
        if (raw is! bool) {
          throw ShaderPatchValidationException('$path must be a boolean.');
        }
        return raw;
      case _FieldKind.colorKind:
        if (raw is! String || !_hexRegex.hasMatch(raw.trim())) {
          throw ShaderPatchValidationException(
            '$path must be a #RRGGBB hex color.',
          );
        }
        return raw.trim().toUpperCase();
      case _FieldKind.enumKind:
        if (raw is! String || !(spec.enumValues?.contains(raw) ?? false)) {
          throw ShaderPatchValidationException(
            '$path has unsupported value "$raw".',
          );
        }
        return raw;
      case _FieldKind.intKind:
        if (raw is! int) {
          throw ShaderPatchValidationException('$path must be an integer.');
        }
        if (spec.min != null && raw < spec.min!) {
          throw ShaderPatchValidationException('$path ($raw) below min.');
        }
        if (spec.max != null && raw > spec.max!) {
          throw ShaderPatchValidationException('$path ($raw) above max.');
        }
        return raw;
      case _FieldKind.doubleKind:
        if (raw is! num || !raw.isFinite) {
          throw ShaderPatchValidationException(
            '$path must be a finite number.',
          );
        }
        final v = raw.toDouble();
        if (spec.min != null && v < spec.min!) {
          throw ShaderPatchValidationException('$path ($v) below min.');
        }
        if (spec.max != null && v > spec.max!) {
          throw ShaderPatchValidationException('$path ($v) above max.');
        }
        return v;
      case _FieldKind.vec3Kind:
        if (raw is! List || raw.length != 3) {
          throw ShaderPatchValidationException(
            '$path must be a 3-number RGB list.',
          );
        }
        final out = <double>[];
        for (final item in raw) {
          if (item is! num || !item.isFinite) {
            throw ShaderPatchValidationException(
              '$path contains non-numeric entry.',
            );
          }
          final v = item.toDouble();
          if (spec.min != null && v < spec.min!) {
            throw ShaderPatchValidationException(
              '$path channel ($v) below min.',
            );
          }
          if (spec.max != null && v > spec.max!) {
            throw ShaderPatchValidationException(
              '$path channel ($v) above max.',
            );
          }
          out.add(v);
        }
        return out;
    }
  }

  /// Parses & validates an AI response map strictly on the client before preview/apply.
  static ShaderAiPatch parseAndValidateResponse(
    Map<String, dynamic> json,
    VVShaderConfig currentConfig,
  ) {
    _assertSafeStructure(json);
    if (json['success'] == false) {
      throw const ShaderPatchValidationException(
        'AI response indicated failure.',
      );
    }
    final summary = json['summary'];
    if (summary is! String || summary.trim().isEmpty) {
      throw const ShaderPatchValidationException('Missing AI summary.');
    }

    final rawPatch = json['patch'];
    if (rawPatch is! Map) {
      throw const ShaderPatchValidationException('Missing patch object.');
    }
    if (rawPatch.isEmpty) {
      throw const ShaderPatchValidationException('AI produced an empty patch.');
    }
    if (rawPatch.length > maxPatchFields) {
      throw ShaderPatchValidationException(
        'Patch exceeds $maxPatchFields fields.',
      );
    }
    if (utf8.encode(jsonEncode(rawPatch)).length > maxPatchBytes) {
      throw const ShaderPatchValidationException(
        'Patch exceeds size safety limit.',
      );
    }

    final normalizedPatch = <String, Object>{};
    for (final entry in rawPatch.entries) {
      final path = entry.key.toString();
      if (normalizedPatch.containsKey(path)) {
        throw ShaderPatchValidationException('Duplicate patch path: $path');
      }
      final spec = _allowlist[path];
      if (spec == null) {
        throw ShaderPatchValidationException(
          'Unsupported shader property: $path',
        );
      }
      normalizedPatch[path] = _validateValue(path, entry.value, spec);
    }

    final reasonMap = <String, String>{};
    final rawChanges = json['changes'];
    if (rawChanges is List) {
      for (final item in rawChanges) {
        if (item is Map) {
          final field = item['field']?.toString();
          final reason = item['reason']?.toString();
          if (field != null && reason != null && reason.trim().isNotEmpty) {
            reasonMap[field] = reason.trim();
          }
        }
      }
    }

    final changes = normalizedPatch.entries
        .map((entry) {
          final spec = _allowlist[entry.key]!;
          return AiPatchChange(
            category: spec.category,
            field: entry.key,
            oldValue: readFieldValue(currentConfig, entry.key),
            newValue: entry.value,
            reason:
                reasonMap[entry.key] ??
                'Updated ${entry.key} to match your shader request.',
          );
        })
        .toList(growable: false);

    final warnings = (json['warnings'] is List)
        ? (json['warnings'] as List)
              .whereType<String>()
              .map((w) => w.trim())
              .where((w) => w.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final parsed = ShaderAiPatch(
      summary: summary.trim(),
      changes: changes,
      patch: normalizedPatch,
      warnings: warnings,
      performanceImpact: AiPerformanceImpact.fromString(
        json['performanceImpact']?.toString(),
      ),
      modelId:
          json['modelId']?.toString() ??
          '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
      provider: json['provider']?.toString() ?? 'cloudflare_workers_ai',
      remainingCredits: (json['remainingCredits'] as num?)?.toInt(),
      totalUsed: (json['totalUsed'] as num?)?.toInt(),
    );

    // Dry-run patch + existing validateConfig() so invalid states fail fast
    applyPatch(currentConfig, parsed);
    return parsed;
  }

  /// Immutably applies a validated [ShaderAiPatch] onto [currentConfig], preserving all
  /// untouched properties and running [validateConfig].
  static ShaderPatchApplyResult applyPatch(
    VVShaderConfig currentConfig,
    ShaderAiPatch aiPatch,
  ) {
    if (aiPatch.patch.isEmpty) {
      throw const ShaderPatchValidationException('Cannot apply empty patch.');
    }

    var next = currentConfig;

    for (final entry in aiPatch.patch.entries) {
      final path = entry.key;
      final spec = _allowlist[path];
      if (spec == null) {
        throw ShaderPatchValidationException(
          'Unsupported shader property: $path',
        );
      }
      final val = _validateValue(path, entry.value, spec);
      next = _applySingleField(next, path, val);
    }

    // Keep pack-wide water invariants synced across all 5 water preset configs
    next = next.copyWith(
      waterTropical: next.waterTropical.copyWith(
        wavesEnabled: next.waterGlobal.wavesEnabled,
        causticsEnabled: next.waterGlobal.causticsEnabled,
      ),
      waterOcean: next.waterOcean.copyWith(
        wavesEnabled: next.waterGlobal.wavesEnabled,
        causticsEnabled: next.waterGlobal.causticsEnabled,
      ),
      waterDeepOcean: next.waterDeepOcean.copyWith(
        wavesEnabled: next.waterGlobal.wavesEnabled,
        causticsEnabled: next.waterGlobal.causticsEnabled,
      ),
      waterRiver: next.waterRiver.copyWith(
        wavesEnabled: next.waterGlobal.wavesEnabled,
        causticsEnabled: next.waterGlobal.causticsEnabled,
      ),
      waterSwamp: next.waterSwamp.copyWith(
        wavesEnabled: next.waterGlobal.wavesEnabled,
        causticsEnabled: next.waterGlobal.causticsEnabled,
      ),
    );

    final report = validateConfig(next);
    if (!report.isValid) {
      throw ShaderPatchValidationException(report.errors.first);
    }

    return ShaderPatchApplyResult(
      previousConfig: currentConfig,
      updatedConfig: next,
      validationReport: report,
    );
  }

  static VVShaderConfig _applySingleField(
    VVShaderConfig c,
    String path,
    Object val,
  ) {
    if (path == 'activeMood') {
      return c.copyWith(activeMood: val as String);
    }
    if (path.startsWith('atmosphere.')) {
      final a = c.atmosphere;
      final updated = switch (path) {
        'atmosphere.autoDeriveZenith' => a.copyWith(
          autoDeriveZenith: val as bool,
        ),
        'atmosphere.noonZenith' => a.copyWith(
          noonZenith: _hexToColor(val as String),
        ),
        'atmosphere.sunsetZenith' => a.copyWith(
          sunsetZenith: _hexToColor(val as String),
        ),
        'atmosphere.nightZenith' => a.copyWith(
          nightZenith: _hexToColor(val as String),
        ),
        'atmosphere.sunriseZenith' => a.copyWith(
          sunriseZenith: _hexToColor(val as String),
        ),
        'atmosphere.noonHorizon' => a.copyWith(
          noonHorizon: _hexToColor(val as String),
        ),
        'atmosphere.sunsetHorizon' => a.copyWith(
          sunsetHorizon: _hexToColor(val as String),
        ),
        'atmosphere.nightHorizon' => a.copyWith(
          nightHorizon: _hexToColor(val as String),
        ),
        'atmosphere.sunriseHorizon' => a.copyWith(
          sunriseHorizon: _hexToColor(val as String),
        ),
        'atmosphere.rayleighNoon' => a.copyWith(rayleighNoon: val as double),
        'atmosphere.rayleighSunset' => a.copyWith(
          rayleighSunset: val as double,
        ),
        'atmosphere.rayleighNight' => a.copyWith(rayleighNight: val as double),
        'atmosphere.rayleighSunrise' => a.copyWith(
          rayleighSunrise: val as double,
        ),
        'atmosphere.sunGlowNoon' => a.copyWith(sunGlowNoon: val as double),
        'atmosphere.sunGlowSunset' => a.copyWith(sunGlowSunset: val as double),
        'atmosphere.sunGlowSunrise' => a.copyWith(
          sunGlowSunrise: val as double,
        ),
        'atmosphere.sunGlareNoon' => a.copyWith(sunGlareNoon: val as double),
        'atmosphere.sunGlareSunset' => a.copyWith(
          sunGlareSunset: val as double,
        ),
        'atmosphere.sunGlareSunrise' => a.copyWith(
          sunGlareSunrise: val as double,
        ),
        'atmosphere.moonGlow' => a.copyWith(moonGlow: val as double),
        'atmosphere.horizonHazeScale' => a.copyWith(
          horizonHazeScale: val as double,
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(atmosphere: updated);
    }

    if (path.startsWith('lighting.')) {
      final l = c.lighting;
      final updated = switch (path) {
        'lighting.sunBrightnessMultiplier' => l.copyWith(
          sunBrightnessMultiplier: val as double,
        ),
        'lighting.sunColorNoon' => l.copyWith(
          sunColorNoon: _hexToColor(val as String),
        ),
        'lighting.sunColorSunset' => l.copyWith(
          sunColorSunset: _hexToColor(val as String),
        ),
        'lighting.sunColorSunrise' => l.copyWith(
          sunColorSunrise: _hexToColor(val as String),
        ),
        'lighting.nightMoonColor' => l.copyWith(
          nightMoonColor: _hexToColor(val as String),
        ),
        'lighting.moonIlluminance' => l.copyWith(
          moonIlluminance: val as double,
        ),
        'lighting.moonColor' => l.copyWith(
          moonColor: _hexToColor(val as String),
        ),
        'lighting.ambientIlluminance' => l.copyWith(
          ambientIlluminance: val as double,
        ),
        'lighting.ambientColor' => l.copyWith(
          ambientColor: _hexToColor(val as String),
        ),
        'lighting.skyIntensity' => l.copyWith(skyIntensity: val as double),
        'lighting.emissiveDesaturation' => l.copyWith(
          emissiveDesaturation: val as double,
        ),
        'lighting.torchesColor' => l.copyWith(
          torches: l.torches.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.lanternsColor' => l.copyWith(
          lanterns: l.lanterns.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.soulFireColor' => l.copyWith(
          soulFire: l.soulFire.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.candlesColor' => l.copyWith(
          candles: l.candles.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.redstoneColor' => l.copyWith(
          redstone: l.redstone.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.endRodColor' => l.copyWith(
          endRod: l.endRod.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.copperColor' => l.copyWith(
          copper: l.copper.copyWith(color: _hexToColor(val as String)),
        ),
        'lighting.torchesLightType' => l.copyWith(
          torches: l.torches.copyWith(lightType: val as String),
        ),
        'lighting.lanternsLightType' => l.copyWith(
          lanterns: l.lanterns.copyWith(lightType: val as String),
        ),
        'lighting.soulFireLightType' => l.copyWith(
          soulFire: l.soulFire.copyWith(lightType: val as String),
        ),
        'lighting.candlesLightType' => l.copyWith(
          candles: l.candles.copyWith(lightType: val as String),
        ),
        'lighting.shadowStyle' => l.copyWith(shadowStyle: val as String),
        'lighting.shadowTexelSize' => l.copyWith(shadowTexelSize: val as int),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(lighting: updated);
    }

    if (path.startsWith('fog.')) {
      final f = c.fog;
      final updated = switch (path) {
        'fog.airFogColor' => f.copyWith(
          airFogColor: _hexToColor(val as String),
        ),
        'fog.airFogStart' => f.copyWith(airFogStart: val as double),
        'fog.airFogEnd' => f.copyWith(airFogEnd: val as double),
        'fog.weatherFogColor' => f.copyWith(
          weatherFogColor: _hexToColor(val as String),
        ),
        'fog.weatherFogStart' => f.copyWith(weatherFogStart: val as double),
        'fog.weatherFogEnd' => f.copyWith(weatherFogEnd: val as double),
        'fog.waterFogColor' => f.copyWith(
          waterFogColor: _hexToColor(val as String),
        ),
        'fog.waterFogEnd' => f.copyWith(waterFogEnd: val as double),
        'fog.volumetricMaxDensity' => f.copyWith(
          volumetricMaxDensity: val as double,
        ),
        'fog.volumetricZeroDensityHeight' => f.copyWith(
          volumetricZeroDensityHeight: val as double,
        ),
        'fog.volumetricMaxDensityHeight' => f.copyWith(
          volumetricMaxDensityHeight: val as double,
        ),
        'fog.hazeScatteringColor' => f.copyWith(
          hazeScatteringColor: _hexToColor(val as String),
        ),
        'fog.underwaterVolumeDensity' => f.copyWith(
          underwaterVolumeDensity: val as double,
        ),
        'fog.caveWaterVisibility' => f.copyWith(
          caveWaterVisibility: val as double,
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(fog: updated);
    }

    if (path.startsWith('waterGlobal.')) {
      final wg = c.waterGlobal;
      final updated = switch (path) {
        'waterGlobal.wavesEnabled' => wg.copyWith(wavesEnabled: val as bool),
        'waterGlobal.causticsEnabled' => wg.copyWith(
          causticsEnabled: val as bool,
        ),
        'waterGlobal.causticsPower' => wg.copyWith(causticsPower: val as int),
        'waterGlobal.causticsScale' => wg.copyWith(
          causticsScale: val as double,
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(waterGlobal: updated);
    }

    if (path.startsWith('waterTropical.') ||
        path.startsWith('waterOcean.') ||
        path.startsWith('waterDeepOcean.') ||
        path.startsWith('waterRiver.') ||
        path.startsWith('waterSwamp.')) {
      final dot = path.indexOf('.');
      final prefix = path.substring(0, dot);
      final key = path.substring(dot + 1);
      WaterPresetConfig updatePreset(WaterPresetConfig p) {
        return switch (key) {
          'cdom' => p.copyWith(cdom: val as double),
          'chlorophyll' => p.copyWith(chlorophyll: val as double),
          'suspendedSediment' => p.copyWith(suspendedSediment: val as double),
          'biomeWaterColorContribution' => p.copyWith(
            biomeWaterColorContribution: val as double,
          ),
          'wavesFrequency' => p.copyWith(wavesFrequency: val as double),
          'wavesOctaves' => p.copyWith(wavesOctaves: val as int),
          'wavesDepth' => p.copyWith(wavesDepth: val as double),
          'wavesSpeed' => p.copyWith(wavesSpeed: val as double),
          'wavesMix' => p.copyWith(wavesMix: val as double),
          'wavesShape' => p.copyWith(wavesShape: val as double),
          _ => throw ShaderPatchValidationException('Unhandled field $path'),
        };
      }

      return switch (prefix) {
        'waterTropical' => c.copyWith(
          waterTropical: updatePreset(c.waterTropical),
        ),
        'waterOcean' => c.copyWith(waterOcean: updatePreset(c.waterOcean)),
        'waterDeepOcean' => c.copyWith(
          waterDeepOcean: updatePreset(c.waterDeepOcean),
        ),
        'waterRiver' => c.copyWith(waterRiver: updatePreset(c.waterRiver)),
        'waterSwamp' => c.copyWith(waterSwamp: updatePreset(c.waterSwamp)),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
    }

    if (path.startsWith('colorGrading.')) {
      final cg = c.colorGrading;
      final updated = switch (path) {
        'colorGrading.toneMappingOperator' => cg.copyWith(
          toneMappingOperator: val as String,
        ),
        'colorGrading.temperatureEnabled' => cg.copyWith(
          temperatureEnabled: val as bool,
        ),
        'colorGrading.temperatureType' => cg.copyWith(
          temperatureType: val as String,
        ),
        'colorGrading.temperature' => cg.copyWith(temperature: val as double),
        'colorGrading.highlightsEnabled' => cg.copyWith(
          highlightsEnabled: val as bool,
        ),
        'colorGrading.highlightsMin' => cg.copyWith(
          highlightsMin: val as double,
        ),
        'colorGrading.shadowsEnabled' => cg.copyWith(
          shadowsEnabled: val as bool,
        ),
        'colorGrading.shadowsMax' => cg.copyWith(shadowsMax: val as double),
        'colorGrading.midtonesContrast' => cg.copyWith(
          midtonesContrast: val as List<double>,
        ),
        'colorGrading.midtonesGain' => cg.copyWith(
          midtonesGain: val as List<double>,
        ),
        'colorGrading.midtonesGamma' => cg.copyWith(
          midtonesGamma: val as List<double>,
        ),
        'colorGrading.midtonesOffset' => cg.copyWith(
          midtonesOffset: val as List<double>,
        ),
        'colorGrading.midtonesSaturation' => cg.copyWith(
          midtonesSaturation: val as List<double>,
        ),
        'colorGrading.highlightsContrast' => cg.copyWith(
          highlightsContrast: val as List<double>,
        ),
        'colorGrading.highlightsGain' => cg.copyWith(
          highlightsGain: val as List<double>,
        ),
        'colorGrading.highlightsGamma' => cg.copyWith(
          highlightsGamma: val as List<double>,
        ),
        'colorGrading.highlightsOffset' => cg.copyWith(
          highlightsOffset: val as List<double>,
        ),
        'colorGrading.highlightsSaturation' => cg.copyWith(
          highlightsSaturation: val as List<double>,
        ),
        'colorGrading.shadowsContrast' => cg.copyWith(
          shadowsContrast: val as List<double>,
        ),
        'colorGrading.shadowsGain' => cg.copyWith(
          shadowsGain: val as List<double>,
        ),
        'colorGrading.shadowsGamma' => cg.copyWith(
          shadowsGamma: val as List<double>,
        ),
        'colorGrading.shadowsOffset' => cg.copyWith(
          shadowsOffset: val as List<double>,
        ),
        'colorGrading.shadowsSaturation' => cg.copyWith(
          shadowsSaturation: val as List<double>,
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(colorGrading: updated);
    }

    if (path.startsWith('surface.')) {
      final s = c.surface;
      final updated = switch (path) {
        'surface.metalness' => s.copyWith(metalness: val as int),
        'surface.emissive' => s.copyWith(emissive: val as int),
        'surface.roughness' => s.copyWith(roughness: val as int),
        'surface.subsurface' => s.copyWith(subsurface: val as int),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(surface: updated);
    }

    if (path.startsWith('performance.')) {
      final p = c.performance;
      final updated = switch (path) {
        'performance.activeTier' => p.copyWith(
          activeTier: PerformanceTier.values.firstWhere((t) => t.name == val),
        ),
        'performance.octavesLow' => p.copyWith(octavesLow: val as int),
        'performance.octavesMedium' => p.copyWith(octavesMedium: val as int),
        'performance.octavesHigh' => p.copyWith(octavesHigh: val as int),
        'performance.texelLow' => p.copyWith(texelLow: val as int),
        'performance.texelMedium' => p.copyWith(texelMedium: val as int),
        'performance.texelHigh' => p.copyWith(texelHigh: val as int),
        'performance.exportAllTiers' => p.copyWith(exportAllTiers: val as bool),
        'performance.styleIntensityLite' => p.copyWith(
          styleIntensityLite: val as bool,
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(performance: updated);
    }

    if (path.startsWith('biomeOverrides.global.')) {
      final g = c.biomeOverrides.global;
      final updatedGlobal = switch (path) {
        'biomeOverrides.global.skyColor' => g.copyWith(
          skyColor: _hexToColor(val as String),
        ),
        'biomeOverrides.global.waterSurfaceColor' => g.copyWith(
          waterSurfaceColor: _hexToColor(val as String),
        ),
        'biomeOverrides.global.waterSurfaceOpacity' => g.copyWith(
          waterSurfaceOpacity: val as double,
        ),
        'biomeOverrides.global.grassColor' => g.copyWith(
          grassColor: _hexToColor(val as String),
        ),
        'biomeOverrides.global.foliageColor' => g.copyWith(
          foliageColor: _hexToColor(val as String),
        ),
        _ => throw ShaderPatchValidationException('Unhandled field $path'),
      };
      return c.copyWith(
        biomeOverrides: c.biomeOverrides.copyWith(global: updatedGlobal),
      );
    }

    throw ShaderPatchValidationException('Unhandled field $path');
  }
}
