import 'dart:convert';
import 'dart:ui' show Color;
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'io_stub.dart' if (dart.library.io) 'io_real.dart';
import 'vv_biomes.dart';
import 'vv_config.dart';

/// Restorable editor session snapshot (settings & sliders only; no binary pack bytes).
class EditorDraft {
  final int draftVersion;
  final int configVersion;
  final DateTime savedAt;
  final int tabIndex;
  final VVShaderConfig config;

  const EditorDraft({
    required this.draftVersion,
    required this.configVersion,
    required this.savedAt,
    required this.tabIndex,
    required this.config,
  });
}

/// Versioned, atomic, corruption-safe draft persistence for [ShaderEditorScreen].
class EditorDraftStore {
  EditorDraftStore._();

  static const int currentDraftSchemaVersion = 1;
  static const String _fileName = 'editor_draft.json';
  static const String _webPrefKey = 'piglix_editor_draft_v1';

  static Future<void> saveDraft(
    VVShaderConfig config, {
    int tabIndex = 0,
  }) async {
    final payload = jsonEncode({
      'draftVersion': currentDraftSchemaVersion,
      'configVersion': VVShaderConfig.currentVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'tabIndex': tabIndex,
      'config': configToJson(config),
    });

    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_webPrefKey, payload);
      return;
    }

    final dirPath = await getShadersDirectoryPath();
    await writeNativeString('$dirPath/$_fileName', payload);
  }

  /// Loads and validates the stored draft. Returns `null` and deletes the
  /// stored payload if it is missing, corrupt, truncated, or uses an old/incompatible schema.
  static Future<EditorDraft?> loadDraft() async {
    try {
      String? raw;
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        raw = prefs.getString(_webPrefKey);
      } else {
        final dirPath = await getShadersDirectoryPath();
        raw = await readNativeString('$dirPath/$_fileName');
      }

      if (raw == null || raw.trim().isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        await clearDraft();
        return null;
      }

      final draftVersion = _asInt(decoded['draftVersion']);
      final configVersion = _asInt(decoded['configVersion']);
      if (draftVersion != currentDraftSchemaVersion ||
          configVersion != VVShaderConfig.currentVersion) {
        await clearDraft();
        return null;
      }

      final configMap = decoded['config'];
      if (configMap is! Map<String, dynamic>) {
        await clearDraft();
        return null;
      }

      final parsedConfig = configFromJson(configMap);
      final savedAtRaw = decoded['savedAt'] as String?;
      final savedAt =
          (savedAtRaw != null ? DateTime.tryParse(savedAtRaw) : null) ??
          DateTime.now();
      final tabIndex = (_asInt(decoded['tabIndex']) ?? 0).clamp(0, 8);

      return EditorDraft(
        draftVersion: draftVersion!,
        configVersion: configVersion!,
        savedAt: savedAt,
        tabIndex: tabIndex,
        config: parsedConfig,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Piglix] Corrupt/incompatible draft discarded: $e');
      }
      await clearDraft();
      return null;
    }
  }

  static Future<void> clearDraft() async {
    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_webPrefKey);
        return;
      }
      final dirPath = await getShadersDirectoryPath();
      await deleteNativeFile('$dirPath/$_fileName');
    } catch (_) {}
  }

  // ── Serialization helpers ──────────────────────────────────────────────────

  static Map<String, dynamic> configToJson(VVShaderConfig c) => {
    'configVersion': c.configVersion,
    'biomeListVersion': c.biomeListVersion,
    'packName': c.packName,
    'packDescription': c.packDescription,
    'packVersion': c.packVersion,
    'exportTarget': c.exportTarget.name,
    'activeMood': c.activeMood,
    'atmosphere': _atmosphereToJson(c.atmosphere),
    'lighting': _lightingToJson(c.lighting),
    'fog': _fogToJson(c.fog),
    'waterGlobal': _waterGlobalToJson(c.waterGlobal),
    'waterTropical': _waterPresetToJson(c.waterTropical),
    'waterOcean': _waterPresetToJson(c.waterOcean),
    'waterDeepOcean': _waterPresetToJson(c.waterDeepOcean),
    'waterRiver': _waterPresetToJson(c.waterRiver),
    'waterSwamp': _waterPresetToJson(c.waterSwamp),
    'colorGrading': _colorGradingToJson(c.colorGrading),
    'surface': {
      'metalness': c.surface.metalness,
      'emissive': c.surface.emissive,
      'roughness': c.surface.roughness,
      'subsurface': c.surface.subsurface,
    },
    'performance': {
      'activeTier': c.performance.activeTier.name,
      'octavesLow': c.performance.octavesLow,
      'octavesMedium': c.performance.octavesMedium,
      'octavesHigh': c.performance.octavesHigh,
      'octavesUltra': c.performance.octavesUltra,
      'texelLow': c.performance.texelLow,
      'texelMedium': c.performance.texelMedium,
      'texelHigh': c.performance.texelHigh,
      'texelUltra': c.performance.texelUltra,
      'exportAllTiers': c.performance.exportAllTiers,
      'styleIntensityLite': c.performance.styleIntensityLite,
    },
    'biomeOverrides': _biomeOverridesToJson(c.biomeOverrides),
  };

  static VVShaderConfig configFromJson(Map<String, dynamic> j) {
    const d = VVShaderConfig();
    final versionRaw = j['packVersion'];
    final packVersion = versionRaw is List && versionRaw.length == 3
        ? versionRaw.map((e) => _asInt(e) ?? 0).toList()
        : d.packVersion;

    return VVShaderConfig(
      configVersion:
          _asInt(j['configVersion']) ?? VVShaderConfig.currentVersion,
      biomeListVersion:
          _asInt(j['biomeListVersion']) ??
          VVShaderConfig.currentBiomeListVersion,
      packName: _asString(j['packName']) ?? d.packName,
      packDescription: _asString(j['packDescription']) ?? d.packDescription,
      packVersion: packVersion,
      exportTarget: _asEnum(
        j['exportTarget'],
        VVExportTarget.values,
        d.exportTarget,
      ),
      activeMood: _asString(j['activeMood']) ?? d.activeMood,
      atmosphere: _atmosphereFromJson(_asMap(j['atmosphere'])),
      lighting: _lightingFromJson(_asMap(j['lighting'])),
      fog: _fogFromJson(_asMap(j['fog'])),
      waterGlobal: _waterGlobalFromJson(_asMap(j['waterGlobal'])),
      waterTropical: _waterPresetFromJson(
        _asMap(j['waterTropical']),
        d.waterTropical,
      ),
      waterOcean: _waterPresetFromJson(_asMap(j['waterOcean']), d.waterOcean),
      waterDeepOcean: _waterPresetFromJson(
        _asMap(j['waterDeepOcean']),
        d.waterDeepOcean,
      ),
      waterRiver: _waterPresetFromJson(_asMap(j['waterRiver']), d.waterRiver),
      waterSwamp: _waterPresetFromJson(_asMap(j['waterSwamp']), d.waterSwamp),
      colorGrading: _colorGradingFromJson(_asMap(j['colorGrading'])),
      surface: _surfaceFromJson(_asMap(j['surface'])),
      performance: _performanceFromJson(_asMap(j['performance'])),
      biomeOverrides: _biomeOverridesFromJson(_asMap(j['biomeOverrides'])),
    );
  }

  static Map<String, dynamic> _atmosphereToJson(AtmosphereConfig a) => {
    'autoDeriveZenith': a.autoDeriveZenith,
    'noonZenith': a.noonZenith.toARGB32(),
    'sunsetZenith': a.sunsetZenith.toARGB32(),
    'nightZenith': a.nightZenith.toARGB32(),
    'sunriseZenith': a.sunriseZenith.toARGB32(),
    'noonHorizon': a.noonHorizon.toARGB32(),
    'sunsetHorizon': a.sunsetHorizon.toARGB32(),
    'nightHorizon': a.nightHorizon.toARGB32(),
    'sunriseHorizon': a.sunriseHorizon.toARGB32(),
    'rayleighNoon': a.rayleighNoon,
    'rayleighSunset': a.rayleighSunset,
    'rayleighNight': a.rayleighNight,
    'rayleighSunrise': a.rayleighSunrise,
    'sunGlowNoon': a.sunGlowNoon,
    'sunGlowSunset': a.sunGlowSunset,
    'sunGlowSunrise': a.sunGlowSunrise,
    'sunGlareNoon': a.sunGlareNoon,
    'sunGlareSunset': a.sunGlareSunset,
    'sunGlareSunrise': a.sunGlareSunrise,
    'moonGlow': a.moonGlow,
    'horizonHazeScale': a.horizonHazeScale,
    'horizonHazeNoon': a.horizonHazeNoon,
    'horizonHazeSunset': a.horizonHazeSunset,
    'horizonHazeNight': a.horizonHazeNight,
    'horizonHazeSunrise': a.horizonHazeSunrise,
  };

  static AtmosphereConfig _atmosphereFromJson(Map<String, dynamic>? j) {
    const d = AtmosphereConfig();
    if (j == null) return d;
    return AtmosphereConfig(
      autoDeriveZenith: _asBool(j['autoDeriveZenith']) ?? d.autoDeriveZenith,
      noonZenith: _asColor(j['noonZenith']) ?? d.noonZenith,
      sunsetZenith: _asColor(j['sunsetZenith']) ?? d.sunsetZenith,
      nightZenith: _asColor(j['nightZenith']) ?? d.nightZenith,
      sunriseZenith: _asColor(j['sunriseZenith']) ?? d.sunriseZenith,
      noonHorizon: _asColor(j['noonHorizon']) ?? d.noonHorizon,
      sunsetHorizon: _asColor(j['sunsetHorizon']) ?? d.sunsetHorizon,
      nightHorizon: _asColor(j['nightHorizon']) ?? d.nightHorizon,
      sunriseHorizon: _asColor(j['sunriseHorizon']) ?? d.sunriseHorizon,
      rayleighNoon: _asDouble(j['rayleighNoon']) ?? d.rayleighNoon,
      rayleighSunset: _asDouble(j['rayleighSunset']) ?? d.rayleighSunset,
      rayleighNight: _asDouble(j['rayleighNight']) ?? d.rayleighNight,
      rayleighSunrise: _asDouble(j['rayleighSunrise']) ?? d.rayleighSunrise,
      sunGlowNoon: _asDouble(j['sunGlowNoon']) ?? d.sunGlowNoon,
      sunGlowSunset: _asDouble(j['sunGlowSunset']) ?? d.sunGlowSunset,
      sunGlowSunrise: _asDouble(j['sunGlowSunrise']) ?? d.sunGlowSunrise,
      sunGlareNoon: _asDouble(j['sunGlareNoon']) ?? d.sunGlareNoon,
      sunGlareSunset: _asDouble(j['sunGlareSunset']) ?? d.sunGlareSunset,
      sunGlareSunrise: _asDouble(j['sunGlareSunrise']) ?? d.sunGlareSunrise,
      moonGlow: _asDouble(j['moonGlow']) ?? d.moonGlow,
      horizonHazeScale: _asDouble(j['horizonHazeScale']) ?? d.horizonHazeScale,
      horizonHazeNoon: _asDouble(j['horizonHazeNoon']) ?? d.horizonHazeNoon,
      horizonHazeSunset:
          _asDouble(j['horizonHazeSunset']) ?? d.horizonHazeSunset,
      horizonHazeNight: _asDouble(j['horizonHazeNight']) ?? d.horizonHazeNight,
      horizonHazeSunrise:
          _asDouble(j['horizonHazeSunrise']) ?? d.horizonHazeSunrise,
    );
  }

  static Map<String, dynamic> _blockGroupToJson(BlockLightGroup g) => {
    'color': g.color.toARGB32(),
    'lightType': g.lightType,
  };

  static BlockLightGroup _blockGroupFromJson(
    Map<String, dynamic>? j,
    BlockLightGroup d,
  ) {
    if (j == null) return d;
    return BlockLightGroup(
      color: _asColor(j['color']) ?? d.color,
      lightType: _asString(j['lightType']) ?? d.lightType,
    );
  }

  static Map<String, dynamic> _lightingToJson(LightingConfig l) => {
    'sunBrightnessMultiplier': l.sunBrightnessMultiplier,
    'sunColorNoon': l.sunColorNoon.toARGB32(),
    'sunColorSunset': l.sunColorSunset.toARGB32(),
    'sunColorSunrise': l.sunColorSunrise.toARGB32(),
    'nightMoonColor': l.nightMoonColor.toARGB32(),
    'moonIlluminance': l.moonIlluminance,
    'moonColor': l.moonColor.toARGB32(),
    'ambientIlluminance': l.ambientIlluminance,
    'ambientColor': l.ambientColor.toARGB32(),
    'skyIntensity': l.skyIntensity,
    'emissiveDesaturation': l.emissiveDesaturation,
    'orbitalOffsetDegrees': l.orbitalOffsetDegrees,
    'flashIlluminance': l.flashIlluminance,
    'flashColor': l.flashColor.toARGB32(),
    'torches': _blockGroupToJson(l.torches),
    'lanterns': _blockGroupToJson(l.lanterns),
    'soulFire': _blockGroupToJson(l.soulFire),
    'candles': _blockGroupToJson(l.candles),
    'redstone': _blockGroupToJson(l.redstone),
    'endRod': _blockGroupToJson(l.endRod),
    'copper': _blockGroupToJson(l.copper),
    'syncWarmToTorch': l.syncWarmToTorch,
    'syncMysticToSoul': l.syncMysticToSoul,
    'shadowStyle': l.shadowStyle,
    'shadowTexelSize': l.shadowTexelSize,
  };

  static LightingConfig _lightingFromJson(Map<String, dynamic>? j) {
    const d = LightingConfig();
    if (j == null) return d;
    return LightingConfig(
      sunBrightnessMultiplier:
          _asDouble(j['sunBrightnessMultiplier']) ?? d.sunBrightnessMultiplier,
      sunColorNoon: _asColor(j['sunColorNoon']) ?? d.sunColorNoon,
      sunColorSunset: _asColor(j['sunColorSunset']) ?? d.sunColorSunset,
      sunColorSunrise: _asColor(j['sunColorSunrise']) ?? d.sunColorSunrise,
      nightMoonColor: _asColor(j['nightMoonColor']) ?? d.nightMoonColor,
      moonIlluminance: _asDouble(j['moonIlluminance']) ?? d.moonIlluminance,
      moonColor: _asColor(j['moonColor']) ?? d.moonColor,
      ambientIlluminance:
          _asDouble(j['ambientIlluminance']) ?? d.ambientIlluminance,
      ambientColor: _asColor(j['ambientColor']) ?? d.ambientColor,
      skyIntensity: _asDouble(j['skyIntensity']) ?? d.skyIntensity,
      emissiveDesaturation:
          _asDouble(j['emissiveDesaturation']) ?? d.emissiveDesaturation,
      orbitalOffsetDegrees:
          _asDouble(j['orbitalOffsetDegrees']) ?? d.orbitalOffsetDegrees,
      flashIlluminance: _asDouble(j['flashIlluminance']) ?? d.flashIlluminance,
      flashColor: _asColor(j['flashColor']) ?? d.flashColor,
      torches: _blockGroupFromJson(_asMap(j['torches']), d.torches),
      lanterns: _blockGroupFromJson(_asMap(j['lanterns']), d.lanterns),
      soulFire: _blockGroupFromJson(_asMap(j['soulFire']), d.soulFire),
      candles: _blockGroupFromJson(_asMap(j['candles']), d.candles),
      redstone: _blockGroupFromJson(_asMap(j['redstone']), d.redstone),
      endRod: _blockGroupFromJson(_asMap(j['endRod']), d.endRod),
      copper: _blockGroupFromJson(_asMap(j['copper']), d.copper),
      syncWarmToTorch: _asBool(j['syncWarmToTorch']) ?? d.syncWarmToTorch,
      syncMysticToSoul: _asBool(j['syncMysticToSoul']) ?? d.syncMysticToSoul,
      shadowStyle: _asString(j['shadowStyle']) ?? d.shadowStyle,
      shadowTexelSize: _asInt(j['shadowTexelSize']) ?? d.shadowTexelSize,
    );
  }

  static Map<String, dynamic> _fogToJson(FogConfig f) => {
    'airFogColor': f.airFogColor.toARGB32(),
    'airFogStart': f.airFogStart,
    'airFogEnd': f.airFogEnd,
    'weatherFogColor': f.weatherFogColor.toARGB32(),
    'weatherFogStart': f.weatherFogStart,
    'weatherFogEnd': f.weatherFogEnd,
    'waterFogColor': f.waterFogColor.toARGB32(),
    'waterFogEnd': f.waterFogEnd,
    'volumetricMaxDensity': f.volumetricMaxDensity,
    'volumetricZeroDensityHeight': f.volumetricZeroDensityHeight,
    'volumetricMaxDensityHeight': f.volumetricMaxDensityHeight,
    'hazeScatteringColor': f.hazeScatteringColor.toARGB32(),
    'underwaterVolumeDensity': f.underwaterVolumeDensity,
    'caveWaterVisibility': f.caveWaterVisibility,
  };

  static FogConfig _fogFromJson(Map<String, dynamic>? j) {
    const d = FogConfig();
    if (j == null) return d;
    return FogConfig(
      airFogColor: _asColor(j['airFogColor']) ?? d.airFogColor,
      airFogStart: _asDouble(j['airFogStart']) ?? d.airFogStart,
      airFogEnd: _asDouble(j['airFogEnd']) ?? d.airFogEnd,
      weatherFogColor: _asColor(j['weatherFogColor']) ?? d.weatherFogColor,
      weatherFogStart: _asDouble(j['weatherFogStart']) ?? d.weatherFogStart,
      weatherFogEnd: _asDouble(j['weatherFogEnd']) ?? d.weatherFogEnd,
      waterFogColor: _asColor(j['waterFogColor']) ?? d.waterFogColor,
      waterFogEnd: _asDouble(j['waterFogEnd']) ?? d.waterFogEnd,
      volumetricMaxDensity:
          _asDouble(j['volumetricMaxDensity']) ?? d.volumetricMaxDensity,
      volumetricZeroDensityHeight:
          _asDouble(j['volumetricZeroDensityHeight']) ??
          d.volumetricZeroDensityHeight,
      volumetricMaxDensityHeight:
          _asDouble(j['volumetricMaxDensityHeight']) ??
          d.volumetricMaxDensityHeight,
      hazeScatteringColor:
          _asColor(j['hazeScatteringColor']) ?? d.hazeScatteringColor,
      underwaterVolumeDensity:
          _asDouble(j['underwaterVolumeDensity']) ?? d.underwaterVolumeDensity,
      caveWaterVisibility:
          _asDouble(j['caveWaterVisibility']) ?? d.caveWaterVisibility,
    );
  }

  static Map<String, dynamic> _waterGlobalToJson(WaterGlobalSettings w) => {
    'wavesEnabled': w.wavesEnabled,
    'causticsEnabled': w.causticsEnabled,
    'causticsFrameLength': w.causticsFrameLength,
    'causticsPower': w.causticsPower,
    'causticsScale': w.causticsScale,
  };

  static WaterGlobalSettings _waterGlobalFromJson(Map<String, dynamic>? j) {
    const d = WaterGlobalSettings();
    if (j == null) return d;
    return WaterGlobalSettings(
      wavesEnabled: _asBool(j['wavesEnabled']) ?? d.wavesEnabled,
      causticsEnabled: _asBool(j['causticsEnabled']) ?? d.causticsEnabled,
      causticsFrameLength:
          _asDouble(j['causticsFrameLength']) ?? d.causticsFrameLength,
      causticsPower: _asInt(j['causticsPower']) ?? d.causticsPower,
      causticsScale: _asDouble(j['causticsScale']) ?? d.causticsScale,
    );
  }

  static Map<String, dynamic> _waterPresetToJson(WaterPresetConfig w) => {
    'cdom': w.cdom,
    'chlorophyll': w.chlorophyll,
    'suspendedSediment': w.suspendedSediment,
    'biomeWaterColorContribution': w.biomeWaterColorContribution,
    'causticsEnabled': w.causticsEnabled,
    'causticsFrameLength': w.causticsFrameLength,
    'causticsScale': w.causticsScale,
    'causticsPower': w.causticsPower,
    'wavesEnabled': w.wavesEnabled,
    'wavesFrequency': w.wavesFrequency,
    'wavesOctaves': w.wavesOctaves,
    'wavesDepth': w.wavesDepth,
    'wavesSampleWidth': w.wavesSampleWidth,
    'wavesSpeed': w.wavesSpeed,
    'wavesPull': w.wavesPull,
    'wavesMix': w.wavesMix,
    'wavesFrequencyScaling': w.wavesFrequencyScaling,
    'wavesSpeedScaling': w.wavesSpeedScaling,
    'wavesDirectionIncrement': w.wavesDirectionIncrement,
    'wavesShape': w.wavesShape,
  };

  static WaterPresetConfig _waterPresetFromJson(
    Map<String, dynamic>? j,
    WaterPresetConfig d,
  ) {
    if (j == null) return d;
    return WaterPresetConfig(
      identifier: d.identifier,
      fileName: d.fileName,
      cdom: _asDouble(j['cdom']) ?? d.cdom,
      chlorophyll: _asDouble(j['chlorophyll']) ?? d.chlorophyll,
      suspendedSediment:
          _asDouble(j['suspendedSediment']) ?? d.suspendedSediment,
      biomeWaterColorContribution:
          _asDouble(j['biomeWaterColorContribution']) ??
          d.biomeWaterColorContribution,
      causticsEnabled: _asBool(j['causticsEnabled']) ?? d.causticsEnabled,
      causticsFrameLength:
          _asDouble(j['causticsFrameLength']) ?? d.causticsFrameLength,
      causticsScale: _asDouble(j['causticsScale']) ?? d.causticsScale,
      causticsPower: _asInt(j['causticsPower']) ?? d.causticsPower,
      wavesEnabled: _asBool(j['wavesEnabled']) ?? d.wavesEnabled,
      wavesFrequency: _asDouble(j['wavesFrequency']) ?? d.wavesFrequency,
      wavesOctaves: _asInt(j['wavesOctaves']) ?? d.wavesOctaves,
      wavesDepth: _asDouble(j['wavesDepth']) ?? d.wavesDepth,
      wavesSampleWidth: _asDouble(j['wavesSampleWidth']) ?? d.wavesSampleWidth,
      wavesSpeed: _asDouble(j['wavesSpeed']) ?? d.wavesSpeed,
      wavesPull: _asDouble(j['wavesPull']) ?? d.wavesPull,
      wavesMix: _asDouble(j['wavesMix']) ?? d.wavesMix,
      wavesFrequencyScaling:
          _asDouble(j['wavesFrequencyScaling']) ?? d.wavesFrequencyScaling,
      wavesSpeedScaling:
          _asDouble(j['wavesSpeedScaling']) ?? d.wavesSpeedScaling,
      wavesDirectionIncrement:
          _asInt(j['wavesDirectionIncrement']) ?? d.wavesDirectionIncrement,
      wavesShape: _asDouble(j['wavesShape']) ?? d.wavesShape,
    );
  }

  static Map<String, dynamic> _colorGradingToJson(ColorGradingConfig c) => {
    'toneMappingOperator': c.toneMappingOperator,
    'temperatureEnabled': c.temperatureEnabled,
    'temperatureType': c.temperatureType,
    'temperature': c.temperature,
    'midtonesContrast': c.midtonesContrast,
    'midtonesGain': c.midtonesGain,
    'midtonesGamma': c.midtonesGamma,
    'midtonesOffset': c.midtonesOffset,
    'midtonesSaturation': c.midtonesSaturation,
    'highlightsEnabled': c.highlightsEnabled,
    'highlightsMin': c.highlightsMin,
    'highlightsContrast': c.highlightsContrast,
    'highlightsGain': c.highlightsGain,
    'highlightsGamma': c.highlightsGamma,
    'highlightsOffset': c.highlightsOffset,
    'highlightsSaturation': c.highlightsSaturation,
    'shadowsEnabled': c.shadowsEnabled,
    'shadowsMax': c.shadowsMax,
    'shadowsContrast': c.shadowsContrast,
    'shadowsGain': c.shadowsGain,
    'shadowsGamma': c.shadowsGamma,
    'shadowsOffset': c.shadowsOffset,
    'shadowsSaturation': c.shadowsSaturation,
  };

  static ColorGradingConfig _colorGradingFromJson(Map<String, dynamic>? j) {
    const d = ColorGradingConfig();
    if (j == null) return d;
    return ColorGradingConfig(
      toneMappingOperator: ColorGradingConfig.normalizeOperator(
        _asString(j['toneMappingOperator']),
      ),
      temperatureEnabled:
          _asBool(j['temperatureEnabled']) ?? d.temperatureEnabled,
      temperatureType: _asString(j['temperatureType']) ?? d.temperatureType,
      temperature: _asDouble(j['temperature']) ?? d.temperature,
      midtonesContrast:
          _asDoubleList3(j['midtonesContrast']) ?? d.midtonesContrast,
      midtonesGain: _asDoubleList3(j['midtonesGain']) ?? d.midtonesGain,
      midtonesGamma: _asDoubleList3(j['midtonesGamma']) ?? d.midtonesGamma,
      midtonesOffset: _asDoubleList3(j['midtonesOffset']) ?? d.midtonesOffset,
      midtonesSaturation:
          _asDoubleList3(j['midtonesSaturation']) ?? d.midtonesSaturation,
      highlightsEnabled: _asBool(j['highlightsEnabled']) ?? d.highlightsEnabled,
      highlightsMin: _asDouble(j['highlightsMin']) ?? d.highlightsMin,
      highlightsContrast:
          _asDoubleList3(j['highlightsContrast']) ?? d.highlightsContrast,
      highlightsGain: _asDoubleList3(j['highlightsGain']) ?? d.highlightsGain,
      highlightsGamma:
          _asDoubleList3(j['highlightsGamma']) ?? d.highlightsGamma,
      highlightsOffset:
          _asDoubleList3(j['highlightsOffset']) ?? d.highlightsOffset,
      highlightsSaturation:
          _asDoubleList3(j['highlightsSaturation']) ?? d.highlightsSaturation,
      shadowsEnabled: _asBool(j['shadowsEnabled']) ?? d.shadowsEnabled,
      shadowsMax: _asDouble(j['shadowsMax']) ?? d.shadowsMax,
      shadowsContrast:
          _asDoubleList3(j['shadowsContrast']) ?? d.shadowsContrast,
      shadowsGain: _asDoubleList3(j['shadowsGain']) ?? d.shadowsGain,
      shadowsGamma: _asDoubleList3(j['shadowsGamma']) ?? d.shadowsGamma,
      shadowsOffset: _asDoubleList3(j['shadowsOffset']) ?? d.shadowsOffset,
      shadowsSaturation:
          _asDoubleList3(j['shadowsSaturation']) ?? d.shadowsSaturation,
    );
  }

  static SurfaceConfig _surfaceFromJson(Map<String, dynamic>? j) {
    const d = SurfaceConfig();
    if (j == null) return d;
    return SurfaceConfig(
      metalness: _asInt(j['metalness']) ?? d.metalness,
      emissive: _asInt(j['emissive']) ?? d.emissive,
      roughness: _asInt(j['roughness']) ?? d.roughness,
      subsurface: _asInt(j['subsurface']) ?? d.subsurface,
    );
  }

  static PerformanceTierConfig _performanceFromJson(Map<String, dynamic>? j) {
    const d = PerformanceTierConfig();
    if (j == null) return d;
    return PerformanceTierConfig(
      activeTier: _asEnum(
        j['activeTier'],
        PerformanceTier.values,
        d.activeTier,
      ),
      octavesLow: _asInt(j['octavesLow']) ?? d.octavesLow,
      octavesMedium: _asInt(j['octavesMedium']) ?? d.octavesMedium,
      octavesHigh: _asInt(j['octavesHigh']) ?? d.octavesHigh,
      octavesUltra: _asInt(j['octavesUltra']) ?? d.octavesUltra,
      texelLow: _asInt(j['texelLow']) ?? d.texelLow,
      texelMedium: _asInt(j['texelMedium']) ?? d.texelMedium,
      texelHigh: _asInt(j['texelHigh']) ?? d.texelHigh,
      texelUltra: _asInt(j['texelUltra']) ?? d.texelUltra,
      exportAllTiers: _asBool(j['exportAllTiers']) ?? d.exportAllTiers,
      styleIntensityLite:
          _asBool(j['styleIntensityLite']) ?? d.styleIntensityLite,
    );
  }

  static Map<String, dynamic> _biomeOverrideToJson(
    BiomeAppearanceOverride b,
  ) => {
    if (b.atmospherePreset != null) 'atmospherePreset': b.atmospherePreset,
    if (b.colorGradingPreset != null)
      'colorGradingPreset': b.colorGradingPreset,
    if (b.lightingPreset != null) 'lightingPreset': b.lightingPreset,
    if (b.waterPreset != null) 'waterPreset': b.waterPreset,
    if (b.fogPreset != null) 'fogPreset': b.fogPreset,
    if (b.skyColor != null) 'skyColor': b.skyColor!.toARGB32(),
    if (b.waterSurfaceColor != null)
      'waterSurfaceColor': b.waterSurfaceColor!.toARGB32(),
    if (b.waterSurfaceOpacity != null)
      'waterSurfaceOpacity': b.waterSurfaceOpacity,
    if (b.grassColor != null) 'grassColor': b.grassColor!.toARGB32(),
    if (b.foliageColor != null) 'foliageColor': b.foliageColor!.toARGB32(),
    if (b.precipitationType != null) 'precipitationType': b.precipitationType,
    if (b.precipitationDensity != null)
      'precipitationDensity': b.precipitationDensity,
  };

  static BiomeAppearanceOverride _biomeOverrideFromJson(
    Map<String, dynamic>? j,
  ) {
    if (j == null) return const BiomeAppearanceOverride();
    return BiomeAppearanceOverride(
      atmospherePreset: _asString(j['atmospherePreset']),
      colorGradingPreset: _asString(j['colorGradingPreset']),
      lightingPreset: _asString(j['lightingPreset']),
      waterPreset: _asString(j['waterPreset']),
      fogPreset: _asString(j['fogPreset']),
      skyColor: _asColor(j['skyColor']),
      waterSurfaceColor: _asColor(j['waterSurfaceColor']),
      waterSurfaceOpacity: _asDouble(j['waterSurfaceOpacity']),
      grassColor: _asColor(j['grassColor']),
      foliageColor: _asColor(j['foliageColor']),
      precipitationType: _asString(j['precipitationType']),
      precipitationDensity: _asDouble(j['precipitationDensity']),
    );
  }

  static Map<String, dynamic> _biomeOverridesToJson(BiomeOverridesConfig b) => {
    'global': _biomeOverrideToJson(b.global),
    'groupOverrides': {
      for (final e in b.groupOverrides.entries)
        e.key.name: _biomeOverrideToJson(e.value),
    },
    'biomeOverrides': {
      for (final e in b.biomeOverrides.entries)
        e.key: _biomeOverrideToJson(e.value),
    },
  };

  static BiomeOverridesConfig _biomeOverridesFromJson(Map<String, dynamic>? j) {
    if (j == null) return const BiomeOverridesConfig();
    final groupMap = <BiomeGroup, BiomeAppearanceOverride>{};
    final rawGroups = _asMap(j['groupOverrides']);
    if (rawGroups != null) {
      final byName = BiomeGroup.values.asNameMap();
      for (final entry in rawGroups.entries) {
        final group = byName[entry.key];
        final val = _asMap(entry.value);
        if (group != null && val != null) {
          groupMap[group] = _biomeOverrideFromJson(val);
        }
      }
    }
    final biomeMap = <String, BiomeAppearanceOverride>{};
    final rawBiomes = _asMap(j['biomeOverrides']);
    if (rawBiomes != null) {
      for (final entry in rawBiomes.entries) {
        final val = _asMap(entry.value);
        if (val != null) {
          biomeMap[entry.key] = _biomeOverrideFromJson(val);
        }
      }
    }
    return BiomeOverridesConfig(
      global: _biomeOverrideFromJson(_asMap(j['global'])),
      groupOverrides: groupMap,
      biomeOverrides: biomeMap,
    );
  }

  static Map<String, dynamic>? _asMap(Object? v) =>
      v is Map<String, dynamic> ? v : null;
  static String? _asString(Object? v) => v is String ? v : null;
  static bool? _asBool(Object? v) => v is bool ? v : null;
  static int? _asInt(Object? v) => v is int ? v : (v is num ? v.toInt() : null);
  static double? _asDouble(Object? v) =>
      v is double ? v : (v is num ? v.toDouble() : null);
  static Color? _asColor(Object? v) => v is int ? Color(v) : null;
  static T _asEnum<T extends Enum>(Object? v, List<T> values, T fallback) {
    if (v is String) {
      for (final item in values) {
        if (item.name == v) return item;
      }
    }
    return fallback;
  }

  static List<double>? _asDoubleList3(Object? v) {
    if (v is List && v.length == 3) {
      final parsed = v.map(_asDouble).toList();
      if (parsed.every((e) => e != null)) {
        return parsed.cast<double>();
      }
    }
    return null;
  }

  /// Deep equality check across all [VVShaderConfig] settings & biome maps.
  static bool configsEqual(VVShaderConfig a, VVShaderConfig b) {
    if (identical(a, b)) return true;
    if (a.configVersion != b.configVersion ||
        a.biomeListVersion != b.biomeListVersion ||
        a.packName != b.packName ||
        a.packDescription != b.packDescription ||
        a.exportTarget != b.exportTarget ||
        a.activeMood != b.activeMood) {
      return false;
    }
    return _jsonValuesEqual(configToJson(a), configToJson(b));
  }

  static bool _jsonValuesEqual(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        if (!b.containsKey(entry.key) ||
            !_jsonValuesEqual(entry.value, b[entry.key])) {
          return false;
        }
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_jsonValuesEqual(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
