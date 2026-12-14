import type { PatchCategory } from '../types.js';

export type FieldKind = 'bool' | 'color' | 'double' | 'int' | 'enum' | 'vec3';

export interface FieldRule {
  category: PatchCategory;
  kind: FieldKind;
  min?: number;
  max?: number;
  enumValues?: readonly string[];
  description: string;
}

const VALID_LIGHT_TYPES = ['point_light', 'static_light'] as const;
const VALID_SHADOW_STYLES = ['soft_shadows', 'blocky_shadows'] as const;
const VALID_MOODS = ['dynamic', 'vibrant', 'savanna', 'frost', 'moody'] as const;
const VALID_TONE_OPS = [
  'reinhard',
  'reinhard_luma',
  'reinhard_luminance',
  'hable',
  'aces',
  'generic',
] as const;
const VALID_TEMP_TYPES = ['white_balance', 'color_temperature'] as const;
const VALID_TIERS = ['low', 'medium', 'high', 'ultra'] as const;

function waterPresetRules(prefix: string, label: string): Record<string, FieldRule> {
  return {
    [`${prefix}.cdom`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 15.0,
      description: `${label} dissolved organic matter (0-15; lower = clearer water)`,
    },
    [`${prefix}.chlorophyll`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 10.0,
      description: `${label} chlorophyll green tint (0-10)`,
    },
    [`${prefix}.suspendedSediment`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 300.0,
      description: `${label} suspended sediment cloudiness (0-300; lower = crystal clear)`,
    },
    [`${prefix}.biomeWaterColorContribution`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 1.0,
      description: `${label} biome surface tint blend (0-1)`,
    },
    [`${prefix}.wavesFrequency`]: {
      category: 'water',
      kind: 'double',
      min: 0.01,
      max: 3.0,
      description: `${label} wave ripple frequency (0.01-3.0)`,
    },
    [`${prefix}.wavesOctaves`]: {
      category: 'water',
      kind: 'int',
      min: 1,
      max: 30,
      description: `${label} wave detail octaves (1-30)`,
    },
    [`${prefix}.wavesDepth`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 3.0,
      description: `${label} wave height/depth (0-3.0)`,
    },
    [`${prefix}.wavesSpeed`]: {
      category: 'water',
      kind: 'double',
      min: 0.01,
      max: 10.0,
      description: `${label} wave animation speed (0.01-10.0)`,
    },
    [`${prefix}.wavesMix`]: {
      category: 'water',
      kind: 'double',
      min: 0.0,
      max: 1.0,
      description: `${label} wave crest mix (0-1)`,
    },
    [`${prefix}.wavesShape`]: {
      category: 'water',
      kind: 'double',
      min: 1.0,
      max: 10.0,
      description: `${label} wave sharpness/shape (1.0-10.0)`,
    },
  };
}

function colorGradingGroupRules(prefix: string, label: string): Record<string, FieldRule> {
  return {
    [`colorGrading.${prefix}Contrast`]: {
      category: 'colorGrading',
      kind: 'vec3',
      min: 0.0,
      max: 4.0,
      description: `${label} RGB contrast [r,g,b] (0.0-4.0)`,
    },
    [`colorGrading.${prefix}Gain`]: {
      category: 'colorGrading',
      kind: 'vec3',
      min: 0.0,
      max: 10.0,
      description: `${label} RGB gain [r,g,b] (0.0-10.0)`,
    },
    [`colorGrading.${prefix}Gamma`]: {
      category: 'colorGrading',
      kind: 'vec3',
      min: 0.0,
      max: 4.0,
      description: `${label} RGB gamma [r,g,b] (0.0-4.0)`,
    },
    [`colorGrading.${prefix}Offset`]: {
      category: 'colorGrading',
      kind: 'vec3',
      min: -1.0,
      max: 1.0,
      description: `${label} RGB offset [r,g,b] (-1.0-1.0)`,
    },
    [`colorGrading.${prefix}Saturation`]: {
      category: 'colorGrading',
      kind: 'vec3',
      min: 0.0,
      max: 10.0,
      description: `${label} RGB saturation [r,g,b] (0.0-10.0)`,
    },
  };
}

export const VV_FIELD_ALLOWLIST: Record<string, FieldRule> = {
  // Active color grading mood preset
  activeMood: {
    category: 'colorGrading',
    kind: 'enum',
    enumValues: VALID_MOODS,
    description: 'Overworld mood preset (dynamic|vibrant|savanna|frost|moody)',
  },

  // Atmosphere (Sky & Time)
  'atmosphere.autoDeriveZenith': {
    category: 'atmosphere',
    kind: 'bool',
    description: 'Auto-derive zenith from horizon (set false when setting custom zenith colors)',
  },
  'atmosphere.noonZenith': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Noon sky zenith #RRGGBB',
  },
  'atmosphere.sunsetZenith': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Sunset sky zenith #RRGGBB',
  },
  'atmosphere.nightZenith': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Night sky zenith #RRGGBB',
  },
  'atmosphere.sunriseZenith': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Sunrise sky zenith #RRGGBB',
  },
  'atmosphere.noonHorizon': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Noon sky horizon #RRGGBB',
  },
  'atmosphere.sunsetHorizon': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Sunset sky horizon #RRGGBB',
  },
  'atmosphere.nightHorizon': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Night sky horizon #RRGGBB',
  },
  'atmosphere.sunriseHorizon': {
    category: 'atmosphere',
    kind: 'color',
    description: 'Sunrise sky horizon #RRGGBB',
  },
  'atmosphere.rayleighNoon': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 11.0,
    description: 'Noon Rayleigh sky scattering (0-11)',
  },
  'atmosphere.rayleighSunset': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 11.0,
    description: 'Sunset Rayleigh sky scattering (0-11)',
  },
  'atmosphere.rayleighNight': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 11.0,
    description: 'Night Rayleigh sky scattering (0-11)',
  },
  'atmosphere.rayleighSunrise': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 11.0,
    description: 'Sunrise Rayleigh sky scattering (0-11)',
  },
  'atmosphere.sunGlowNoon': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 60.0,
    description: 'Noon sun Mie halo glow (0-60)',
  },
  'atmosphere.sunGlowSunset': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 60.0,
    description: 'Sunset sun Mie halo glow (0-60)',
  },
  'atmosphere.sunGlowSunrise': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 60.0,
    description: 'Sunrise sun Mie halo glow (0-60)',
  },
  'atmosphere.sunGlareNoon': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.01,
    max: 50.0,
    description: 'Noon sun glare tightness (0.01-50)',
  },
  'atmosphere.sunGlareSunset': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.01,
    max: 50.0,
    description: 'Sunset sun glare tightness (0.01-50)',
  },
  'atmosphere.sunGlareSunrise': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.01,
    max: 50.0,
    description: 'Sunrise sun glare tightness (0.01-50)',
  },
  'atmosphere.moonGlow': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 20.0,
    description: 'Night moon Mie halo glow (0-20)',
  },
  'atmosphere.horizonHazeScale': {
    category: 'atmosphere',
    kind: 'double',
    min: 0.0,
    max: 2.0,
    description: 'Global horizon haze multiplier (0-2)',
  },

  // Lighting & Shadows
  'lighting.sunBrightnessMultiplier': {
    category: 'lighting',
    kind: 'double',
    min: 0.1,
    max: 2.0,
    description: 'Sun brightness scale (0.1-2.0)',
  },
  'lighting.sunColorNoon': {
    category: 'lighting',
    kind: 'color',
    description: 'Noon sunlight tint #RRGGBB',
  },
  'lighting.sunColorSunset': {
    category: 'lighting',
    kind: 'color',
    description: 'Sunset sunlight tint #RRGGBB',
  },
  'lighting.sunColorSunrise': {
    category: 'lighting',
    kind: 'color',
    description: 'Sunrise sunlight tint #RRGGBB',
  },
  'lighting.nightMoonColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Night sun/moon transition color #RRGGBB',
  },
  'lighting.moonIlluminance': {
    category: 'lighting',
    kind: 'double',
    min: 0.0,
    max: 20.0,
    description: 'Moonlight lux at night (0-20)',
  },
  'lighting.moonColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Moonlight color tint #RRGGBB',
  },
  'lighting.ambientIlluminance': {
    category: 'lighting',
    kind: 'double',
    min: 0.0,
    max: 5.0,
    description: 'Cave/indirect ambient light lux (0-5)',
  },
  'lighting.ambientColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Cave/indirect ambient tint #RRGGBB',
  },
  'lighting.skyIntensity': {
    category: 'lighting',
    kind: 'double',
    min: 0.1,
    max: 1.0,
    description: 'Sky shadow fill intensity (0.1-1.0; lower = deeper shadows)',
  },
  'lighting.emissiveDesaturation': {
    category: 'lighting',
    kind: 'double',
    min: 0.0,
    max: 1.0,
    description: 'Emissive block desaturation (0-1)',
  },
  'lighting.torchesColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Torch/campfire light color #RRGGBB',
  },
  'lighting.lanternsColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Lantern light color #RRGGBB',
  },
  'lighting.soulFireColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Soul torch/fire light color #RRGGBB',
  },
  'lighting.candlesColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Candle light color #RRGGBB',
  },
  'lighting.redstoneColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Redstone light color #RRGGBB',
  },
  'lighting.endRodColor': {
    category: 'lighting',
    kind: 'color',
    description: 'End rod/beacon light color #RRGGBB',
  },
  'lighting.copperColor': {
    category: 'lighting',
    kind: 'color',
    description: 'Copper bulb/lantern light color #RRGGBB',
  },
  'lighting.torchesLightType': {
    category: 'lighting',
    kind: 'enum',
    enumValues: VALID_LIGHT_TYPES,
    description: 'Torch light mode (point_light|static_light)',
  },
  'lighting.lanternsLightType': {
    category: 'lighting',
    kind: 'enum',
    enumValues: VALID_LIGHT_TYPES,
    description: 'Lantern light mode (point_light|static_light)',
  },
  'lighting.soulFireLightType': {
    category: 'lighting',
    kind: 'enum',
    enumValues: VALID_LIGHT_TYPES,
    description: 'Soul fire light mode (point_light|static_light)',
  },
  'lighting.candlesLightType': {
    category: 'lighting',
    kind: 'enum',
    enumValues: VALID_LIGHT_TYPES,
    description: 'Candle light mode (point_light|static_light)',
  },
  'lighting.shadowStyle': {
    category: 'lighting',
    kind: 'enum',
    enumValues: VALID_SHADOW_STYLES,
    description: 'Shadow rendering style (soft_shadows|blocky_shadows)',
  },
  'lighting.shadowTexelSize': {
    category: 'lighting',
    kind: 'int',
    min: 1,
    max: 1024,
    description: 'Shadow map texel size (1-1024)',
  },

  // Fog & Air
  'fog.airFogColor': {
    category: 'fog',
    kind: 'color',
    description: 'Distance air fog #RRGGBB',
  },
  'fog.airFogStart': {
    category: 'fog',
    kind: 'double',
    min: 0.05,
    max: 0.99,
    description: 'Air fog start fraction (0.05-0.99, must be < airFogEnd)',
  },
  'fog.airFogEnd': {
    category: 'fog',
    kind: 'double',
    min: 0.1,
    max: 1.0,
    description: 'Air fog end fraction (0.1-1.0)',
  },
  'fog.weatherFogColor': {
    category: 'fog',
    kind: 'color',
    description: 'Rain/weather fog #RRGGBB',
  },
  'fog.weatherFogStart': {
    category: 'fog',
    kind: 'double',
    min: 0.05,
    max: 0.99,
    description: 'Weather fog start fraction (0.05-0.99, must be < weatherFogEnd)',
  },
  'fog.weatherFogEnd': {
    category: 'fog',
    kind: 'double',
    min: 0.1,
    max: 1.0,
    description: 'Weather fog end fraction (0.1-1.0)',
  },
  'fog.waterFogColor': {
    category: 'fog',
    kind: 'color',
    description: 'Underwater fog tint #RRGGBB',
  },
  'fog.waterFogEnd': {
    category: 'fog',
    kind: 'double',
    min: 12.0,
    max: 120.0,
    description: 'Underwater view distance in blocks (12-120)',
  },
  'fog.volumetricMaxDensity': {
    category: 'fog',
    kind: 'double',
    min: 0.002,
    max: 0.25,
    description: 'Volumetric ground fog max density (0.002-0.25)',
  },
  'fog.volumetricZeroDensityHeight': {
    category: 'fog',
    kind: 'double',
    min: 50.0,
    max: 320.0,
    description: 'Height Y where volumetric fog fades out (50-320)',
  },
  'fog.volumetricMaxDensityHeight': {
    category: 'fog',
    kind: 'double',
    min: -64.0,
    max: 200.0,
    description: 'Height Y of peak volumetric fog density (-64-200)',
  },
  'fog.hazeScatteringColor': {
    category: 'fog',
    kind: 'color',
    description: 'Air scattering haze tint #RRGGBB',
  },
  'fog.underwaterVolumeDensity': {
    category: 'fog',
    kind: 'double',
    min: 0.002,
    max: 0.08,
    description: 'Underwater volumetric density (0.002-0.08)',
  },
  'fog.caveWaterVisibility': {
    category: 'fog',
    kind: 'double',
    min: 0.0,
    max: 1.0,
    description: 'Underwater cave clarity (0-1; 1 = clearest)',
  },

  // Water Global + Presets
  'waterGlobal.wavesEnabled': {
    category: 'water',
    kind: 'bool',
    description: 'Enable pack-wide water surface waves',
  },
  'waterGlobal.causticsEnabled': {
    category: 'water',
    kind: 'bool',
    description: 'Enable pack-wide underwater caustics',
  },
  'waterGlobal.causticsPower': {
    category: 'water',
    kind: 'int',
    min: 1,
    max: 6,
    description: 'Caustics brightness power (1-6)',
  },
  'waterGlobal.causticsScale': {
    category: 'water',
    kind: 'double',
    min: 0.1,
    max: 5.0,
    description: 'Caustics projection scale (0.1-5.0)',
  },
  ...waterPresetRules('waterTropical', 'Tropical water'),
  ...waterPresetRules('waterOcean', 'Ocean water'),
  ...waterPresetRules('waterDeepOcean', 'Deep Ocean water'),
  ...waterPresetRules('waterRiver', 'River water'),
  ...waterPresetRules('waterSwamp', 'Swamp water'),

  // Color Grading
  'colorGrading.toneMappingOperator': {
    category: 'colorGrading',
    kind: 'enum',
    enumValues: VALID_TONE_OPS,
    description: 'Tone mapper (aces|hable|reinhard|reinhard_luma|reinhard_luminance|generic)',
  },
  'colorGrading.temperatureEnabled': {
    category: 'colorGrading',
    kind: 'bool',
    description: 'Enable white-balance color temperature',
  },
  'colorGrading.temperatureType': {
    category: 'colorGrading',
    kind: 'enum',
    enumValues: VALID_TEMP_TYPES,
    description: 'Temperature mode (white_balance|color_temperature)',
  },
  'colorGrading.temperature': {
    category: 'colorGrading',
    kind: 'double',
    min: 1000.0,
    max: 15000.0,
    description: 'Color temperature in Kelvin (1000 warm - 15000 cool)',
  },
  'colorGrading.highlightsEnabled': {
    category: 'colorGrading',
    kind: 'bool',
    description: 'Enable highlight tonal grading',
  },
  'colorGrading.highlightsMin': {
    category: 'colorGrading',
    kind: 'double',
    min: 1.0,
    max: 4.0,
    description: 'Highlights threshold min (1.0-4.0)',
  },
  'colorGrading.shadowsEnabled': {
    category: 'colorGrading',
    kind: 'bool',
    description: 'Enable shadow tonal grading',
  },
  'colorGrading.shadowsMax': {
    category: 'colorGrading',
    kind: 'double',
    min: 0.1,
    max: 1.0,
    description: 'Shadows threshold max (0.1-1.0)',
  },
  ...colorGradingGroupRules('midtones', 'Midtones'),
  ...colorGradingGroupRules('highlights', 'Highlights'),
  ...colorGradingGroupRules('shadows', 'Shadows'),

  // Surface PBR
  'surface.metalness': {
    category: 'surface',
    kind: 'int',
    min: 0,
    max: 255,
    description: 'Global PBR metalness fallback (0-255)',
  },
  'surface.emissive': {
    category: 'surface',
    kind: 'int',
    min: 0,
    max: 255,
    description: 'Global PBR emissive fallback (0-255)',
  },
  'surface.roughness': {
    category: 'surface',
    kind: 'int',
    min: 0,
    max: 255,
    description: 'Global PBR roughness fallback (0=mirror glossy, 255=matte)',
  },
  'surface.subsurface': {
    category: 'surface',
    kind: 'int',
    min: 0,
    max: 255,
    description: 'Global PBR subsurface scattering fallback (0-255)',
  },

  // Performance
  'performance.activeTier': {
    category: 'performance',
    kind: 'enum',
    enumValues: VALID_TIERS,
    description: 'Root performance tier (low|medium|high|ultra)',
  },
  'performance.octavesLow': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 30,
    description: 'Low tier wave octaves (1-30)',
  },
  'performance.octavesMedium': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 30,
    description: 'Medium tier wave octaves (1-30)',
  },
  'performance.octavesHigh': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 30,
    description: 'High tier wave octaves (1-30)',
  },
  'performance.texelLow': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 1024,
    description: 'Low tier shadow texel size (1-1024)',
  },
  'performance.texelMedium': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 1024,
    description: 'Medium tier shadow texel size (1-1024)',
  },
  'performance.texelHigh': {
    category: 'performance',
    kind: 'int',
    min: 1,
    max: 1024,
    description: 'High tier shadow texel size (1-1024)',
  },
  'performance.exportAllTiers': {
    category: 'performance',
    kind: 'bool',
    description: 'Export low/medium/high/ultra subpacks',
  },
  'performance.styleIntensityLite': {
    category: 'performance',
    kind: 'bool',
    description: 'Include optional Lite intensity subpack',
  },

  // Global Biome Appearance Overrides (Overworld global tint layer)
  'biomeOverrides.global.skyColor': {
    category: 'biomes',
    kind: 'color',
    description: 'Global overworld biome sky tint #RRGGBB',
  },
  'biomeOverrides.global.waterSurfaceColor': {
    category: 'biomes',
    kind: 'color',
    description: 'Global overworld water surface color #RRGGBB (e.g. turquoise)',
  },
  'biomeOverrides.global.waterSurfaceOpacity': {
    category: 'biomes',
    kind: 'double',
    min: 0.0,
    max: 1.0,
    description: 'Global overworld water surface opacity (0=transparent..1=opaque)',
  },
  'biomeOverrides.global.grassColor': {
    category: 'biomes',
    kind: 'color',
    description: 'Global overworld grass tint #RRGGBB',
  },
  'biomeOverrides.global.foliageColor': {
    category: 'biomes',
    kind: 'color',
    description: 'Global overworld leaf/foliage tint #RRGGBB',
  },
};

export function renderAllowlistPromptGuide(): string {
  return Object.entries(VV_FIELD_ALLOWLIST)
    .map(([path, rule]) => `- ${path} (${rule.kind}): ${rule.description}`)
    .join('\n');
}
