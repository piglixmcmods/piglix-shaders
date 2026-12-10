// vv_tabs_world.dart
// Tabs 6–9 of the Piglix Vibrant Visuals Shader Builder:
// 6. VVBiomesTab       (Tab 5 — 3-layer Global -> Group -> Single Biome overrides)
// 7. VVSurfaceTab      (Tab 6 — Global PBR fallback pbr/global.json)
// 8. VVPerformanceTab  (Tab 7 — Performance score meter, 4 tier profiles, subpacks)
// 9. VVExportTab       (Tab 8 — Pack identity, validation report, in-game guide, .mcpack export)

import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'performance_tiers.dart';
import 'theme/winter/winter.dart';
import 'vv_biomes.dart';
import 'vv_config.dart';
import 'vv_editor_widgets.dart';
import 'vv_generator.dart';
import 'vv_tab_previews.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Shared Preset Tables (matching vv_generator.dart & vv_biomes.dart)
// ─────────────────────────────────────────────────────────────────────────────

const List<({String id, String label})> _kWaterPresetOptions = [
  (id: 'water_tropical', label: 'Tropical'),
  (id: 'water_ocean', label: 'Ocean'),
  (id: 'water_deep_ocean', label: 'Deep Ocean'),
  (id: 'water_river', label: 'River'),
  (id: 'water_swamp', label: 'Swamp'),
];

const List<({String id, String label})> _kPrecipitationOptions = [
  (id: 'none', label: 'None'),
  (id: 'ash', label: 'Ash'),
  (id: 'blue_spores', label: 'Blue Spores'),
  (id: 'red_spores', label: 'Red Spores'),
  (id: 'white_ash', label: 'White Ash'),
];

const List<({String id, String label})> _kFogPresetOptions = [
  (id: 'fog_overworld', label: 'Overworld'),
  (id: 'fog_forest', label: 'Forest'),
  (id: 'fog_taiga', label: 'Taiga'),
  (id: 'fog_mushroom', label: 'Mushroom'),
  (id: 'fog_pale_garden', label: 'Pale Garden'),
  (id: 'fog_desert', label: 'Desert'),
  (id: 'fog_mesa', label: 'Badlands'),
  (id: 'fog_savanna', label: 'Savanna'),
  (id: 'fog_snow', label: 'Snow'),
  (id: 'fog_ice', label: 'Ice'),
  (id: 'fog_swamp', label: 'Swamp'),
  (id: 'fog_jungle', label: 'Jungle'),
  (id: 'fog_cherry', label: 'Cherry Grove'),
  (id: 'fog_deep_dark', label: 'Deep Dark'),
  (id: 'fog_hell', label: 'Nether Wastes'),
  (id: 'fog_crimson_forest', label: 'Crimson Forest'),
  (id: 'fog_warped_forest', label: 'Warped Forest'),
  (id: 'fog_soulsand_valley', label: 'Soul Sand Valley'),
  (id: 'fog_basalt_deltas', label: 'Basalt Deltas'),
  (id: 'fog_end', label: 'The End'),
];

const List<({String id, String label})> _kColorGradingOptions = [
  (id: 'color_grading', label: 'Base (color_grading)'),
  (id: 'mood_dynamic', label: 'Dynamic'),
  (id: 'mood_vibrant', label: 'Vibrant'),
  (id: 'mood_savanna', label: 'Savanna'),
  (id: 'mood_frost', label: 'Frost'),
  (id: 'mood_moody', label: 'Moody'),
];

const List<({String id, String label})> _kAtmosphereOptions = [
  (id: 'global_atmosphere', label: 'Overworld (global)'),
  (id: 'pale_atmosphere', label: 'Pale Garden'),
  (id: 'hell_atmosphere', label: 'Nether Wastes'),
  (id: 'crimson_atmosphere', label: 'Crimson Forest'),
  (id: 'warped_atmosphere', label: 'Warped Forest'),
  (id: 'soul_atmosphere', label: 'Soul Sand Valley'),
  (id: 'deltas_atmosphere', label: 'Basalt Deltas'),
  (id: 'end_atmosphere', label: 'The End'),
];

const List<({String id, String label})> _kLightingOptions = [
  (id: 'global', label: 'Overworld (global)'),
  (id: 'pale_lighting', label: 'Pale Garden'),
  (id: 'hell_lighting', label: 'Nether Wastes'),
  (id: 'crimson_lighting', label: 'Crimson Forest'),
  (id: 'warped_lighting', label: 'Warped Forest'),
  (id: 'soul_lighting', label: 'Soul Sand Valley'),
  (id: 'deltas_lighting', label: 'Basalt Deltas'),
  (id: 'end_lighting', label: 'The End'),
];

enum _BiomeField {
  waterPreset,
  skyColor,
  waterSurfaceColor,
  waterSurfaceOpacity,
  grassColor,
  foliageColor,
  precipitationType,
  precipitationDensity,
  fogPreset,
  colorGradingPreset,
  atmospherePreset,
  lightingPreset,
}

BiomeAppearanceOverride _clearBiomeField(
  BiomeAppearanceOverride o,
  _BiomeField field,
) {
  return BiomeAppearanceOverride(
    atmospherePreset: field == _BiomeField.atmospherePreset
        ? null
        : o.atmospherePreset,
    colorGradingPreset: field == _BiomeField.colorGradingPreset
        ? null
        : o.colorGradingPreset,
    lightingPreset: field == _BiomeField.lightingPreset
        ? null
        : o.lightingPreset,
    waterPreset: field == _BiomeField.waterPreset ? null : o.waterPreset,
    fogPreset: field == _BiomeField.fogPreset ? null : o.fogPreset,
    skyColor: field == _BiomeField.skyColor ? null : o.skyColor,
    waterSurfaceColor: field == _BiomeField.waterSurfaceColor
        ? null
        : o.waterSurfaceColor,
    waterSurfaceOpacity: field == _BiomeField.waterSurfaceOpacity
        ? null
        : o.waterSurfaceOpacity,
    grassColor: field == _BiomeField.grassColor ? null : o.grassColor,
    foliageColor: field == _BiomeField.foliageColor ? null : o.foliageColor,
    precipitationType: field == _BiomeField.precipitationType
        ? null
        : o.precipitationType,
    precipitationDensity: field == _BiomeField.precipitationDensity
        ? null
        : o.precipitationDensity,
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 6: VVBiomesTab (Tab index 5)
// ─────────────────────────────────────────────────────────────────────────────

class VVBiomesTab extends StatefulWidget {
  final VVShaderConfig config;
  final ValueListenable<VVShaderConfig>? configListenable;
  final VVConfigChanged onConfigChanged;

  const VVBiomesTab({
    super.key,
    required this.config,
    this.configListenable,
    required this.onConfigChanged,
  });

  @override
  State<VVBiomesTab> createState() => _VVBiomesTabState();
}

class _VVBiomesTabState extends State<VVBiomesTab> {
  Color _accentFor(BuildContext context) => WinterColors.of(context).primary;

  /// 0 = Global (Overworld), 1 = Biome Group, 2 = Single Biome
  int _layer = 0;
  BiomeGroup _selectedGroup = BiomeGroup.forest;
  String _selectedBiomeId = kVanillaBiomes.first.id;
  String _searchQuery = '';
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  VanillaBiomeEntry get _selectedBiome =>
      kVanillaBiomeById[_selectedBiomeId] ?? kVanillaBiomes.first;

  VVShaderConfig get _latestConfig =>
      widget.configListenable?.value ?? widget.config;

  BiomeAppearanceOverride _activeOverrideFor(VVShaderConfig cfg) {
    final bo = cfg.biomeOverrides;
    switch (_layer) {
      case 0:
        return bo.global;
      case 1:
        return bo.groupOverrides[_selectedGroup] ??
            const BiomeAppearanceOverride();
      case 2:
      default:
        return bo.biomeOverrides[_selectedBiome.id] ??
            const BiomeAppearanceOverride();
    }
  }

  BiomeAppearanceOverride get _activeOverride =>
      _activeOverrideFor(widget.config);

  /// Resolves the inherited baseline behind the currently active layer so
  /// unset controls still display realistic values.
  BiomeAppearanceOverride _inheritedBaselineFor(VVShaderConfig cfg) {
    final bo = cfg.biomeOverrides;
    final defaultOverworldCg = cfg.activeMood == 'dynamic'
        ? 'color_grading'
        : 'mood_${cfg.activeMood}';

    VanillaBiomeEntry refBiome;
    BiomeAppearanceOverride inherited = const BiomeAppearanceOverride();

    if (_layer == 0) {
      refBiome = kVanillaBiomes.first; // Plains (Overworld reference)
    } else if (_layer == 1) {
      refBiome = kVanillaBiomes.firstWhere(
        (b) => b.group == _selectedGroup,
        orElse: () => kVanillaBiomes.first,
      );
      if (refBiome.dimension == BiomeDimension.overworld) {
        inherited = bo.global;
      }
    } else {
      refBiome = _selectedBiome;
      if (refBiome.dimension == BiomeDimension.overworld) {
        inherited = bo.global.merge(bo.groupOverrides[refBiome.group]);
      } else {
        inherited =
            bo.groupOverrides[refBiome.group] ??
            const BiomeAppearanceOverride();
      }
    }

    final baseCg =
        (refBiome.dimension == BiomeDimension.overworld &&
            refBiome.defaultColorGradingPreset == 'color_grading')
        ? defaultOverworldCg
        : refBiome.defaultColorGradingPreset;

    return BiomeAppearanceOverride(
      atmospherePreset:
          inherited.atmospherePreset ?? refBiome.defaultAtmospherePreset,
      colorGradingPreset: inherited.colorGradingPreset ?? baseCg,
      lightingPreset:
          inherited.lightingPreset ?? refBiome.defaultLightingPreset,
      waterPreset: inherited.waterPreset ?? refBiome.defaultWaterPreset,
      fogPreset: inherited.fogPreset ?? refBiome.defaultFogPreset,
      skyColor: inherited.skyColor ?? refBiome.defaultSkyColor,
      waterSurfaceColor:
          inherited.waterSurfaceColor ?? refBiome.defaultWaterSurfaceColor,
      waterSurfaceOpacity:
          inherited.waterSurfaceOpacity ?? refBiome.defaultWaterSurfaceOpacity,
      grassColor: inherited.grassColor ?? refBiome.defaultGrassColor,
      foliageColor: inherited.foliageColor ?? refBiome.defaultFoliageColor,
      precipitationType:
          inherited.precipitationType ?? refBiome.defaultPrecipitationType,
      precipitationDensity:
          inherited.precipitationDensity ??
          refBiome.defaultPrecipitationDensity,
    );
  }

  BiomeAppearanceOverride _inheritedBaseline() =>
      _inheritedBaselineFor(widget.config);

  void _applyLayerOverride(
    BiomeAppearanceOverride next, {
    bool recordUndo = true,
  }) {
    final latest = _latestConfig;
    final bo = latest.biomeOverrides;
    BiomeOverridesConfig updated;
    switch (_layer) {
      case 0:
        updated = bo.copyWith(global: next);
        break;
      case 1:
        final nextGroups = Map<BiomeGroup, BiomeAppearanceOverride>.from(
          bo.groupOverrides,
        );
        if (next.isEmpty) {
          nextGroups.remove(_selectedGroup);
        } else {
          nextGroups[_selectedGroup] = next;
        }
        updated = bo.copyWith(groupOverrides: nextGroups);
        break;
      case 2:
      default:
        final nextBiomes = Map<String, BiomeAppearanceOverride>.from(
          bo.biomeOverrides,
        );
        if (next.isEmpty) {
          nextBiomes.remove(_selectedBiome.id);
        } else {
          nextBiomes[_selectedBiome.id] = next;
        }
        updated = bo.copyWith(biomeOverrides: nextBiomes);
        break;
    }
    widget.onConfigChanged(
      latest.copyWith(biomeOverrides: updated),
      recordUndo: recordUndo,
    );
  }

  void _resetActiveLayer() {
    _applyLayerOverride(const BiomeAppearanceOverride());
  }

  Future<void> _openCopyFromDialog() async {
    final accent = _accentFor(context);
    final picked = await showWinterDialog<BiomeAppearanceOverride>(
      context: context,
      builder: (ctx) =>
          _CopyFromBiomeDialog(config: widget.config, accent: accent),
    );
    if (picked != null && mounted) {
      _applyLayerOverride(picked);
    }
  }

  Widget _dimensionBadge(BiomeDimension dim) {
    final Color color;
    final String text;
    switch (dim) {
      case BiomeDimension.overworld:
        color = const Color(0xFF4ADE80);
        text = 'Overworld';
        break;
      case BiomeDimension.nether:
        color = const Color(0xFFFB7185);
        text = 'Nether';
        break;
      case BiomeDimension.end:
        color = const Color(0xFFC084FC);
        text = 'End';
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildGroupSelector() {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final groups = widget.config.biomeOverrides.groupOverrides;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: BiomeGroup.values.map((group) {
        final bool isSelected = group == _selectedGroup;
        final bool isEdited = !(groups[group]?.isEmpty ?? true);
        return InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () => setState(() => _selectedGroup = group),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? accent.withValues(alpha: 0.18)
                  : c.surfaceSolid,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isSelected ? accent : c.border,
                width: isSelected ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isEdited) ...[
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  group.displayName,
                  style: TextStyle(
                    color: isSelected ? c.textPrimary : c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSingleBiomeSelector() {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final q = _searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? kVanillaBiomes
        : kVanillaBiomes
              .where(
                (b) =>
                    b.displayName.toLowerCase().contains(q) ||
                    b.id.toLowerCase().contains(q),
              )
              .toList();
    final overrides = widget.config.biomeOverrides.biomeOverrides;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          style: TextStyle(color: c.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            hintText:
                'Search all 87 biomes by name or id (e.g. cherry_grove)...',
            hintStyle: TextStyle(color: c.textMuted, fontSize: 12),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: c.textSecondary,
              size: 18,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: c.textSecondary,
                      size: 17,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            isDense: true,
            filled: true,
            fillColor: c.surfaceSolid,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: accent),
            ),
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Showing ${filtered.length} of ${kVanillaBiomes.length} biomes',
              style: TextStyle(color: c.textSecondary, fontSize: 11),
            ),
            const Spacer(),
            Text(
              'Active: ',
              style: TextStyle(color: c.textSecondary, fontSize: 11),
            ),
            Text(
              _selectedBiome.displayName,
              style: TextStyle(
                color: accent,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            _dimensionBadge(_selectedBiome.dimension),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 220),
          decoration: BoxDecoration(
            color: c.surfaceSolid,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'No biomes match your search.',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                  ),
                )
              : Scrollbar(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: c.divider),
                    itemBuilder: (ctx, idx) {
                      final biome = filtered[idx];
                      final bool isSelected = biome.id == _selectedBiome.id;
                      final bool isEdited =
                          !(overrides[biome.id]?.isEmpty ?? true);
                      return InkWell(
                        onTap: () =>
                            setState(() => _selectedBiomeId = biome.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          color: isSelected
                              ? accent.withValues(alpha: 0.14)
                              : Colors.transparent,
                          child: Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: isEdited
                                      ? accent
                                      : c.textMuted.withValues(alpha: 0.3),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      biome.displayName,
                                      style: TextStyle(
                                        color: isSelected
                                            ? accent
                                            : c.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      biome.id,
                                      style: WinterTheme.codeStyle(
                                        context,
                                        color: c.textMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              _dimensionBadge(biome.dimension),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildActiveLayerBanner(BiomeAppearanceOverride ov) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final String targetTitle;
    final String targetNote;
    if (_layer == 0) {
      targetTitle = 'Global (Overworld Default)';
      targetNote =
          'Applies to all Overworld biomes unless overridden by Group or Single Biome. Nether & End preserve their dimension defaults.';
    } else if (_layer == 1) {
      targetTitle = 'Group · ${_selectedGroup.displayName}';
      targetNote =
          (_selectedGroup == BiomeGroup.nether ||
              _selectedGroup == BiomeGroup.end)
          ? 'Dimension group — inherits dimension defaults unless overridden here.'
          : 'Inherits from Global (Overworld) for any unset property.';
    } else {
      final b = _selectedBiome;
      targetTitle = '${b.displayName} (${b.id})';
      targetNote = b.dimension == BiomeDimension.overworld
          ? 'Inherits Global -> ${b.group.displayName} -> biome defaults.'
          : 'Inherits ${b.group.displayName} -> ${b.dimension.name} dimension defaults.';
    }

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: c.surfaceSolid,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ov.isEmpty ? c.border : accent.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  targetTitle,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_layer == 2) ...[
                _dimensionBadge(_selectedBiome.dimension),
                const SizedBox(width: 6),
              ],
              _OverrideStatusPill(
                isOverridden: !ov.isEmpty,
                overriddenLabel: 'Customized',
                inheritedLabel: 'All Inherited',
                accent: accent,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            targetNote,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 11.5,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _openCopyFromDialog,
                icon: Icon(Icons.copy_all_rounded, size: 15, color: accent),
                label: const Text('Copy from...'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textPrimary,
                  backgroundColor: c.cardElevated,
                  side: BorderSide(color: accent.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: ov.isEmpty ? null : _resetActiveLayer,
                icon: const Icon(Icons.restart_alt_rounded, size: 15),
                label: const Text('Reset layer'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textSecondary,
                  disabledForegroundColor: c.textMuted.withValues(alpha: 0.4),
                  backgroundColor: c.cardElevated,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPresetChipField({
    required String label,
    required String tooltip,
    required String? explicitValue,
    required String effectiveValue,
    required List<({String id, String label})> options,
    required ValueChanged<String> onSelected,
    required VoidCallback onClear,
  }) {
    final bool isOverridden = explicitValue != null;
    final bool knownOption = options.any((o) => o.id == effectiveValue);
    final List<({String value, String label})> chipOptions = [
      ...options.map((o) => (value: o.id, label: o.label)),
      if (!knownOption && effectiveValue.isNotEmpty)
        (value: effectiveValue, label: effectiveValue),
    ];

    final accent = _accentFor(context);
    return _BiomeOverrideCard(
      isOverridden: isOverridden,
      accent: accent,
      onClear: onClear,
      child: VVChipSelector<String>(
        label: label,
        tooltip: tooltip,
        options: chipOptions,
        selected: effectiveValue,
        accent: accent,
        onSelected: onSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final ov = _activeOverride;
    final base = _inheritedBaseline();

    final effectiveWaterPreset =
        ov.waterPreset ?? base.waterPreset ?? 'water_tropical';
    final effectiveWaterColor =
        ov.waterSurfaceColor ??
        base.waterSurfaceColor ??
        const Color(0xFF44AFF5);
    final effectiveWaterOpacity =
        (ov.waterSurfaceOpacity ?? base.waterSurfaceOpacity ?? 1.0).clamp(
          0.0,
          1.0,
        );
    final effectiveGrass =
        ov.grassColor ?? base.grassColor ?? const Color(0xFF79C05A);
    final effectiveFoliage =
        ov.foliageColor ?? base.foliageColor ?? const Color(0xFF59AE30);
    final effectivePrecip =
        ov.precipitationType ?? base.precipitationType ?? 'none';
    final effectivePrecipDensity =
        (ov.precipitationDensity ?? base.precipitationDensity ?? 0.35).clamp(
          0.0,
          1.0,
        );

    final effectiveFog = ov.fogPreset ?? base.fogPreset ?? 'fog_overworld';
    final effectiveCg =
        ov.colorGradingPreset ?? base.colorGradingPreset ?? 'color_grading';
    final effectiveAtmo =
        ov.atmospherePreset ?? base.atmospherePreset ?? 'global_atmosphere';
    final effectiveLight = ov.lightingPreset ?? base.lightingPreset ?? 'global';

    final int customGroupCount = widget
        .config
        .biomeOverrides
        .groupOverrides
        .values
        .where((e) => !e.isEmpty)
        .length;
    final int customBiomeCount = widget
        .config
        .biomeOverrides
        .biomeOverrides
        .values
        .where((e) => !e.isEmpty)
        .length;

    final String biomeLabel = _layer == 0
        ? 'Overworld Global'
        : (_layer == 1
              ? _selectedGroup.displayName
              : _selectedBiome.displayName);

    final String? previewFocus = _layer == 0
        ? null
        : switch (_layer == 1 ? _selectedGroup : _selectedBiome.group) {
            BiomeGroup.snow => 'snowy',
            BiomeGroup.forest => 'plains',
            BiomeGroup.desertBadlands => 'desert',
            BiomeGroup.jungle => 'jungle',
            BiomeGroup.ocean => 'ocean',
            _ => null,
          };

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        VVScopedConfigBuilder(
          fallback: widget.config,
          listenable: widget.configListenable,
          builder: (_, liveCfg) {
            final liveOv = _activeOverrideFor(liveCfg);
            final liveBase = _inheritedBaselineFor(liveCfg);
            return VVBiomesPreviewBanner(
              biomeLabel: biomeLabel,
              focus: previewFocus,
              skyColor:
                  liveOv.skyColor ??
                  liveBase.skyColor ??
                  const Color(0xFF4461D4),
              grassColor:
                  liveOv.grassColor ??
                  liveBase.grassColor ??
                  const Color(0xFF79C05A),
              foliageColor:
                  liveOv.foliageColor ??
                  liveBase.foliageColor ??
                  const Color(0xFF59AE30),
              waterColor:
                  liveOv.waterSurfaceColor ??
                  liveBase.waterSurfaceColor ??
                  const Color(0xFF44AFF5),
              waterOpacity:
                  (liveOv.waterSurfaceOpacity ??
                          liveBase.waterSurfaceOpacity ??
                          1.0)
                      .clamp(0.0, 1.0),
              precipitationType:
                  liveOv.precipitationType ??
                  liveBase.precipitationType ??
                  'none',
              precipitationDensity:
                  (liveOv.precipitationDensity ??
                          liveBase.precipitationDensity ??
                          0.35)
                      .clamp(0.0, 1.0),
              flashIlluminance: liveCfg.lighting.flashIlluminance,
              flashColor: liveCfg.lighting.flashColor,
            );
          },
        ),
        const SizedBox(height: 12),

        // Layer & Target Selector Card
        VVSectionCard(
          title: 'Override Layer',
          accent: accent,
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: c.surfaceSolid,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.border),
            ),
            child: Text(
              'G $customGroupCount/10 · B $customBiomeCount/87',
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          children: [
            VVChipSelector<int>(
              label: 'Layer Scope',
              tooltip:
                  'Higher layers override lower layers. Clear individual fields to inherit again.',
              options: const [
                (value: 0, label: 'Global (Overworld)'),
                (value: 1, label: 'Biome Group'),
                (value: 2, label: 'Single Biome'),
              ],
              selected: _layer,
              accent: accent,
              onSelected: (v) => setState(() => _layer = v),
            ),
            if (_layer == 1) ...[
              const SizedBox(height: 8),
              _buildGroupSelector(),
            ],
            if (_layer == 2) ...[
              const SizedBox(height: 8),
              _buildSingleBiomeSelector(),
            ],
            const SizedBox(height: 12),
            _buildActiveLayerBanner(ov),
          ],
        ),
        const SizedBox(height: 12),

        // Simple Biome Appearance Controls
        VVSectionCard(
          title: 'Biome Look & Weather',
          accent: accent,
          children: [
            _buildPresetChipField(
              label: 'Water Preset',
              tooltip:
                  'Assigns one of your 5 water presets (minecraft:water_identifier).',
              explicitValue: ov.waterPreset,
              effectiveValue: effectiveWaterPreset,
              options: _kWaterPresetOptions,
              onSelected: (v) =>
                  _applyLayerOverride(ov.copyWith(waterPreset: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.waterPreset),
              ),
            ),

            _BiomeOverrideCard(
              isOverridden: ov.waterSurfaceColor != null,
              accent: accent,
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.waterSurfaceColor),
              ),
              child: VVColorRow(
                label: 'Water Surface Color',
                tooltip: 'minecraft:water_appearance.surface_color',
                color: effectiveWaterColor,
                accent: accent,
                trailingBadge: _OverrideStatusPill(
                  isOverridden: ov.waterSurfaceColor != null,
                  accent: accent,
                ),
                onChanged: (c) =>
                    _applyLayerOverride(ov.copyWith(waterSurfaceColor: c)),
              ),
            ),
            _BiomeOverrideCard(
              isOverridden: ov.waterSurfaceOpacity != null,
              accent: accent,
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.waterSurfaceOpacity),
              ),
              child: VVLabeledSlider(
                label: 'Water Opacity',
                tooltip:
                    'minecraft:water_appearance.surface_opacity (0.0 transparent .. 1.0 opaque)',
                value: effectiveWaterOpacity,
                min: 0.0,
                max: 1.0,
                divisions: 100,
                decimals: 2,
                accent: accent,
                onChanged: (v) => _applyLayerOverride(
                  ov.copyWith(waterSurfaceOpacity: v.clamp(0.0, 1.0)),
                  recordUndo: false,
                ),
                onChangeEnd: (v) => _applyLayerOverride(
                  ov.copyWith(waterSurfaceOpacity: v.clamp(0.0, 1.0)),
                  recordUndo: true,
                ),
              ),
            ),
            _BiomeOverrideCard(
              isOverridden: ov.grassColor != null,
              accent: accent,
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.grassColor),
              ),
              child: VVColorRow(
                label: 'Grass Color',
                tooltip: (ov.grassColor == null && base.grassColor == null)
                    ? 'minecraft:grass_appearance.color (currently using vanilla colormap)'
                    : 'minecraft:grass_appearance.color',
                color: effectiveGrass,
                accent: accent,
                trailingBadge: _OverrideStatusPill(
                  isOverridden: ov.grassColor != null,
                  accent: accent,
                ),
                onChanged: (c) =>
                    _applyLayerOverride(ov.copyWith(grassColor: c)),
              ),
            ),
            _BiomeOverrideCard(
              isOverridden: ov.foliageColor != null,
              accent: accent,
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.foliageColor),
              ),
              child: VVColorRow(
                label: 'Foliage Color',
                tooltip: (ov.foliageColor == null && base.foliageColor == null)
                    ? 'minecraft:foliage_appearance.color (currently using vanilla colormap)'
                    : 'minecraft:foliage_appearance.color',
                color: effectiveFoliage,
                accent: accent,
                trailingBadge: _OverrideStatusPill(
                  isOverridden: ov.foliageColor != null,
                  accent: accent,
                ),
                onChanged: (c) =>
                    _applyLayerOverride(ov.copyWith(foliageColor: c)),
              ),
            ),
            _buildPresetChipField(
              label: 'Weather Precipitation',
              tooltip:
                  'Ambient particle precipitation (max 1 per biome in Bedrock).',
              explicitValue: ov.precipitationType,
              effectiveValue: effectivePrecip,
              options: _kPrecipitationOptions,
              onSelected: (v) =>
                  _applyLayerOverride(ov.copyWith(precipitationType: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.precipitationType),
              ),
            ),
            _BiomeOverrideCard(
              isOverridden: ov.precipitationDensity != null,
              accent: accent,
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.precipitationDensity),
              ),
              child: VVLabeledSlider(
                label: 'Precipitation Density',
                tooltip: effectivePrecip == 'none'
                    ? 'Select a precipitation particle above to activate (max 1 per biome).'
                    : 'minecraft:precipitation density (0.0..1.0, max 1 per biome).',
                value: effectivePrecipDensity,
                min: 0.0,
                max: 1.0,
                divisions: 100,
                decimals: 2,
                enabled: effectivePrecip != 'none',
                accent: accent,
                onChanged: (v) => _applyLayerOverride(
                  ov.copyWith(precipitationDensity: v.clamp(0.0, 1.0)),
                  recordUndo: false,
                ),
                onChangeEnd: (v) => _applyLayerOverride(
                  ov.copyWith(precipitationDensity: v.clamp(0.0, 1.0)),
                  recordUndo: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Advanced Biome Links (Collapsible)
        VVSectionCard(
          key: const ValueKey('biomes_adv_section'),
          title: 'Advanced',
          accent: accent,
          collapsible: true,
          initiallyExpanded: false,
          children: [
            _buildPresetChipField(
              label: 'Fog Preset',
              tooltip: 'minecraft:fog_appearance.fog_identifier',
              explicitValue: ov.fogPreset,
              effectiveValue: effectiveFog,
              options: _kFogPresetOptions,
              onSelected: (v) => _applyLayerOverride(ov.copyWith(fogPreset: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.fogPreset),
              ),
            ),
            _buildPresetChipField(
              label: 'Color Mood Link',
              tooltip: 'minecraft:color_grading_identifier',
              explicitValue: ov.colorGradingPreset,
              effectiveValue: effectiveCg,
              options: _kColorGradingOptions,
              onSelected: (v) =>
                  _applyLayerOverride(ov.copyWith(colorGradingPreset: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.colorGradingPreset),
              ),
            ),
            _buildPresetChipField(
              label: 'Atmosphere Identifier',
              tooltip: 'minecraft:atmosphere_identifier.atmosphere_identifier',
              explicitValue: ov.atmospherePreset,
              effectiveValue: effectiveAtmo,
              options: _kAtmosphereOptions,
              onSelected: (v) =>
                  _applyLayerOverride(ov.copyWith(atmospherePreset: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.atmospherePreset),
              ),
            ),
            _buildPresetChipField(
              label: 'Lighting Identifier',
              tooltip: 'minecraft:lighting_identifier.lighting_identifier',
              explicitValue: ov.lightingPreset,
              effectiveValue: effectiveLight,
              options: _kLightingOptions,
              onSelected: (v) =>
                  _applyLayerOverride(ov.copyWith(lightingPreset: v)),
              onClear: () => _applyLayerOverride(
                _clearBiomeField(ov, _BiomeField.lightingPreset),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _OverrideStatusPill extends StatelessWidget {
  final bool isOverridden;
  final String overriddenLabel;
  final String inheritedLabel;
  final Color accent;

  const _OverrideStatusPill({
    required this.isOverridden,
    this.overriddenLabel = 'Overridden',
    this.inheritedLabel = 'Inherited',
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final color = isOverridden ? accent : c.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isOverridden
            ? accent.withValues(alpha: 0.16)
            : c.textPrimary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isOverridden ? accent.withValues(alpha: 0.5) : c.border,
        ),
      ),
      child: Text(
        isOverridden ? overriddenLabel : inheritedLabel,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _BiomeOverrideCard extends StatelessWidget {
  final bool isOverridden;
  final Color accent;
  final VoidCallback onClear;
  final Widget child;

  const _BiomeOverrideCard({
    required this.isOverridden,
    required this.accent,
    required this.onClear,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: c.surfaceSolid.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOverridden ? accent.withValues(alpha: 0.45) : c.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _OverrideStatusPill(isOverridden: isOverridden, accent: accent),
              const Spacer(),
              if (isOverridden)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: onClear,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.cardElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.close_rounded,
                          size: 12,
                          color: c.textSecondary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          'Clear',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

class _CopyFromBiomeDialog extends StatefulWidget {
  final VVShaderConfig config;
  final Color accent;

  const _CopyFromBiomeDialog({required this.config, required this.accent});

  @override
  State<_CopyFromBiomeDialog> createState() => _CopyFromBiomeDialogState();
}

class _CopyFromBiomeDialogState extends State<_CopyFromBiomeDialog> {
  int _tab = 0; // 0 = Groups, 1 = Biomes
  String _query = '';

  BiomeAppearanceOverride _overrideFromBiome(VanillaBiomeEntry b) {
    final custom = widget.config.biomeOverrides.biomeOverrides[b.id];
    if (custom != null && !custom.isEmpty) return custom;
    return BiomeAppearanceOverride(
      atmospherePreset: b.defaultAtmospherePreset,
      colorGradingPreset: b.defaultColorGradingPreset,
      lightingPreset: b.defaultLightingPreset,
      waterPreset: b.defaultWaterPreset,
      fogPreset: b.defaultFogPreset,
      skyColor: b.defaultSkyColor,
      waterSurfaceColor: b.defaultWaterSurfaceColor,
      waterSurfaceOpacity: b.defaultWaterSurfaceOpacity,
      grassColor: b.defaultGrassColor,
      foliageColor: b.defaultFoliageColor,
      precipitationType: b.defaultPrecipitationType,
      precipitationDensity: b.defaultPrecipitationDensity,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final groupMap = widget.config.biomeOverrides.groupOverrides;
    final biomeMap = widget.config.biomeOverrides.biomeOverrides;
    final q = _query.trim().toLowerCase();
    final biomes = q.isEmpty
        ? kVanillaBiomes
        : kVanillaBiomes
              .where(
                (b) =>
                    b.displayName.toLowerCase().contains(q) ||
                    b.id.toLowerCase().contains(q),
              )
              .toList();

    return AlertDialog(
      backgroundColor: c.surfaceSolid,
      shape: RoundedRectangleBorder(
        borderRadius: WinterDecorations.dialogBorderRadius,
        side: BorderSide(color: c.borderStrong, width: 1.4),
      ),
      title: Text(
        'Copy Biome Overrides From...',
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 360,
        height: 390,
        child: Column(
          children: [
            VVChipSelector<int>(
              label: 'Source Type',
              options: const [
                (value: 0, label: 'Biome Groups (10)'),
                (value: 1, label: 'Single Biomes (87)'),
              ],
              selected: _tab,
              accent: widget.accent,
              onSelected: (v) => setState(() => _tab = v),
            ),
            if (_tab == 1) ...[
              const SizedBox(height: 6),
              TextField(
                style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Filter biomes...',
                  hintStyle: TextStyle(color: c.textMuted, fontSize: 12),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: c.textSecondary,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: c.backgroundDeep,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: c.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: widget.accent),
                  ),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ],
            const SizedBox(height: 8),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: c.backgroundDeep,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: _tab == 0
                    ? ListView.separated(
                        itemCount: BiomeGroup.values.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: c.divider),
                        itemBuilder: (ctx, i) {
                          final g = BiomeGroup.values[i];
                          final ov =
                              groupMap[g] ?? const BiomeAppearanceOverride();
                          return ListTile(
                            dense: true,
                            title: Text(
                              g.displayName,
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            trailing: _OverrideStatusPill(
                              isOverridden: !ov.isEmpty,
                              overriddenLabel: 'Edited',
                              inheritedLabel: 'Empty',
                              accent: widget.accent,
                            ),
                            onTap: () => Navigator.of(ctx).pop(ov),
                          );
                        },
                      )
                    : ListView.separated(
                        itemCount: biomes.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: c.divider),
                        itemBuilder: (ctx, i) {
                          final b = biomes[i];
                          final hasCustom = !(biomeMap[b.id]?.isEmpty ?? true);
                          return ListTile(
                            dense: true,
                            title: Text(
                              b.displayName,
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              b.id,
                              style: WinterTheme.codeStyle(
                                context,
                                color: c.textMuted,
                                fontSize: 10.5,
                              ),
                            ),
                            trailing: _OverrideStatusPill(
                              isOverridden: hasCustom,
                              overriddenLabel: 'Custom',
                              inheritedLabel: 'Preset',
                              accent: widget.accent,
                            ),
                            onTap: () =>
                                Navigator.of(ctx).pop(_overrideFromBiome(b)),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 7: VVSurfaceTab (Tab index 6)
// ─────────────────────────────────────────────────────────────────────────────

class VVSurfaceTab extends StatelessWidget {
  final VVShaderConfig config;
  final ValueListenable<VVShaderConfig>? configListenable;
  final VVConfigChanged onConfigChanged;

  const VVSurfaceTab({
    super.key,
    required this.config,
    this.configListenable,
    required this.onConfigChanged,
  });

  VVShaderConfig get _latestConfig => configListenable?.value ?? config;

  void _updateSurface(SurfaceConfig next, {required bool recordUndo}) {
    onConfigChanged(
      _latestConfig.copyWith(surface: next),
      recordUndo: recordUndo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final s = config.surface;
    final shininess = s.shininess;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        VVScopedConfigBuilder(
          fallback: config,
          listenable: configListenable,
          builder: (_, liveCfg) =>
              VVSurfacePreviewBanner(surface: liveCfg.surface),
        ),
        const SizedBox(height: 12),

        // Simple: Global Surface Shininess
        VVSectionCard(
          title: 'Surface Finish',
          accent: accent,
          children: [
            VVLabeledSlider(
              label: 'Global Surface Shininess',
              tooltip:
                  'Sets pbr/global.json fallback roughness (255 matte .. 0 mirror) when blocks lack custom .texture_set.json maps.',
              value: shininess,
              min: 0.0,
              max: 1.0,
              divisions: 100,
              decimals: 2,
              accent: accent,
              onChanged: (v) {
                final cur = _latestConfig.surface;
                _updateSurface(
                  SurfaceConfig.fromShininess(
                    v.clamp(0.0, 1.0),
                    metalness: cur.metalness,
                    emissive: cur.emissive,
                    subsurface: cur.subsurface,
                  ),
                  recordUndo: false,
                );
              },
              onChangeEnd: (v) {
                final cur = _latestConfig.surface;
                _updateSurface(
                  SurfaceConfig.fromShininess(
                    v.clamp(0.0, 1.0),
                    metalness: cur.metalness,
                    emissive: cur.emissive,
                    subsurface: cur.subsurface,
                  ),
                  recordUndo: true,
                );
              },
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: c.surfaceSolid,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.layers_rounded, size: 16, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: VVScopedConfigBuilder(
                      fallback: config,
                      listenable: configListenable,
                      builder: (_, liveCfg) {
                        final ls = liveCfg.surface;
                        return Text(
                          'Roughness: ${ls.roughness} / 255  ·  MERS [${ls.metalness}, ${ls.emissive}, ${ls.roughness}, ${ls.subsurface}]',
                          style: WinterTheme.codeStyle(
                            context,
                            color: c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Advanced: Individual MERS Channels
        VVSectionCard(
          key: const ValueKey('surface_adv_section'),
          title: 'Advanced',
          accent: accent,
          collapsible: true,
          initiallyExpanded: false,
          children: [
            VVLabeledSlider(
              label: 'Fallback Metalness',
              tooltip:
                  'Global metalness fallback (0..255) for blocks, actors, items.',
              value: s.metalness.toDouble(),
              min: 0,
              max: 255,
              divisions: 255,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  metalness: v.round().clamp(0, 255),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  metalness: v.round().clamp(0, 255),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Fallback Emissive',
              tooltip:
                  'Global emissive glow fallback (0..255). Keep 0 unless all blocks should glow.',
              value: s.emissive.toDouble(),
              min: 0,
              max: 255,
              divisions: 255,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  emissive: v.round().clamp(0, 255),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  emissive: v.round().clamp(0, 255),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Fallback Roughness',
              tooltip:
                  'Global roughness fallback (0 = mirror glossy, 255 = fully matte).',
              value: s.roughness.toDouble(),
              min: 0,
              max: 255,
              divisions: 255,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  roughness: v.round().clamp(0, 255),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  roughness: v.round().clamp(0, 255),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Fallback Subsurface',
              tooltip:
                  'Global subsurface scattering fallback for blocks (0..255).',
              value: s.subsurface.toDouble(),
              min: 0,
              max: 255,
              divisions: 255,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  subsurface: v.round().clamp(0, 255),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updateSurface(
                _latestConfig.surface.copyWith(
                  subsurface: v.round().clamp(0, 255),
                ),
                recordUndo: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 8: VVPerformanceTab (Tab index 7)
// ─────────────────────────────────────────────────────────────────────────────

class VVPerformanceTab extends StatelessWidget {
  final VVShaderConfig config;
  final ValueListenable<VVShaderConfig>? configListenable;
  final VVConfigChanged onConfigChanged;

  const VVPerformanceTab({
    super.key,
    required this.config,
    this.configListenable,
    required this.onConfigChanged,
  });

  VVShaderConfig get _latestConfig => configListenable?.value ?? config;

  void _updatePerf(PerformanceTierConfig next, {bool recordUndo = true}) {
    onConfigChanged(
      _latestConfig.copyWith(performance: next),
      recordUndo: recordUndo,
    );
  }

  static Color _scoreColor(String label) {
    switch (label) {
      case 'Low':
        return const Color(0xFF4ADE80);
      case 'Medium':
        return const Color(0xFF22D3EE);
      case 'High':
        return const Color(0xFFFBBF24);
      case 'Heavy':
      default:
        return const Color(0xFFF87171);
    }
  }

  static String _blockLightsLabel(BlockLightsMode mode) {
    switch (mode) {
      case BlockLightsMode.allStatic:
        return 'All Static (0 pt)';
      case BlockLightsMode.torchesLanternsSoulOnly:
        return 'Torch/Lantern/Soul';
      case BlockLightsMode.allExceptCopper:
        return 'All except Copper';
      case BlockLightsMode.allPointLights:
        return 'All Point Lights';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final perf = config.performance;
    final score = computePerformanceScore(config);
    final scoreColor = _scoreColor(score.scoreLabel);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        VVScopedConfigBuilder(
          fallback: config,
          listenable: configListenable,
          builder: (_, liveCfg) {
            final livePerf = liveCfg.performance;
            return VVPerfPreviewBanner(
              score: computePerformanceScore(liveCfg),
              activeProfile: TierProfile.forTier(livePerf.activeTier, livePerf),
            );
          },
        ),
        const SizedBox(height: 12),

        // 1. Live Performance Score Meter Card
        VVSectionCard(
          title: 'Live Performance Score',
          accent: scoreColor,
          badge: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: score.breakdown.tooltipText,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.surfaceSolid,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.borderStrong),
                ),
                textStyle: WinterTheme.codeStyle(
                  context,
                  color: c.textPrimary,
                  fontSize: 11.5,
                  height: 1.4,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: c.textSecondary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: scoreColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  score.scoreLabel.toUpperCase(),
                  style: TextStyle(
                    color: scoreColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          children: [
            Row(
              children: [
                Text(
                  'Load: ${score.numericScore} / 100',
                  style: WinterTheme.codeStyle(
                    context,
                    color: scoreColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  'Point Lights: ${score.pointLightsCount} / ${LightingConfig.totalPointLightBlocks}',
                  style: WinterTheme.codeStyle(
                    context,
                    color: c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (score.numericScore / 100.0).clamp(0.0, 1.0),
                minHeight: 9,
                backgroundColor: c.surfaceSolid,
                valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
              ),
            ),
            if (score.warnings.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.warning.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.warning.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: score.warnings
                      .map(
                        (w) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 14,
                                color: c.warning,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  w,
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 11.5,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // 2. 4 Tier Cards (TierProfile.all)
        VVSectionCard(
          title: 'Quality Tiers',
          accent: accent,
          children: TierProfile.all.map((baseProfile) {
            final profile = TierProfile.forTier(baseProfile.tier, perf);
            final bool isActive = perf.activeTier == profile.tier;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () =>
                    _updatePerf(perf.copyWith(activeTier: profile.tier)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isActive
                        ? accent.withValues(alpha: 0.14)
                        : c.surfaceSolid,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isActive ? accent : c.border,
                      width: isActive ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isActive
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 18,
                            color: isActive ? accent : c.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              profile.displayName,
                              style: TextStyle(
                                color: isActive ? accent : c.textPrimary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.6),
                                ),
                              ),
                              child: Text(
                                'ROOT TIER',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _TierSpecChip(
                            label: 'Waves',
                            value: profile.wavesEnabled
                                ? 'ON (${profile.wavesOctaves} oct)'
                                : 'OFF',
                          ),
                          _TierSpecChip(
                            label: 'Caustics',
                            value: profile.causticsEnabled ? 'ON' : 'OFF',
                          ),
                          _TierSpecChip(
                            label: 'Lights',
                            value: _blockLightsLabel(profile.blockLightsMode),
                          ),
                          _TierSpecChip(
                            label: 'Fog Scale',
                            value:
                                '${(profile.fogDensityScale * 100).round()}%',
                          ),
                          _TierSpecChip(
                            label: 'Shadows',
                            value:
                                '${profile.shadowStyle} · ${profile.shadowTexelSize}px',
                          ),
                          _TierSpecChip(
                            label: 'PBR Sets',
                            value: profile.pbrTextureSets ? 'ON' : 'OFF',
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _TierSpecChip(
                                label: 'Memory Tier',
                                value: '${profile.memoryTier}',
                              ),
                              const SizedBox(width: 4),
                              const ExperimentalBadge(),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        // 3. Subpack Toggles
        VVSectionCard(
          title: 'Subpack Options',
          accent: accent,
          children: [
            VVSwitchRow(
              label: 'Export all 4 tiers as subpacks',
              tooltip:
                  'Writes subpacks/low, medium, high, and ultra in manifest.json.',
              value: perf.exportAllTiers,
              accent: accent,
              onChanged: (v) => _updatePerf(perf.copyWith(exportAllTiers: v)),
            ),
            VVSwitchRow(
              label: 'Include Style Intensity: Lite subpack',
              tooltip:
                  'Adds subpacks/lite blending saturation, contrast, and volumetric fog 40% toward neutral. (Style choice, not hardware tier).',
              value: perf.styleIntensityLite,
              accent: accent,
              onChanged: (v) =>
                  _updatePerf(perf.copyWith(styleIntensityLite: v)),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Minecraft auto-selects the subpack based on available device RAM. You can override it with the gear icon in Global Resources.',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 4. Advanced Per-Tier Octaves & Shadow Texels
        VVSectionCard(
          key: const ValueKey('perf_adv_section'),
          title: 'Advanced',
          accent: accent,
          collapsible: true,
          initiallyExpanded: false,
          children: [
            VVLabeledSlider(
              label: 'Low · Waves Octaves',
              tooltip: 'Wave octave count exported in the Low subpack (1..30).',
              value: perf.octavesLow.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesLow: v.round().clamp(1, 30),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesLow: v.round().clamp(1, 30),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Medium · Waves Octaves',
              tooltip:
                  'Wave octave count exported in the Medium subpack (1..30).',
              value: perf.octavesMedium.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesMedium: v.round().clamp(1, 30),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesMedium: v.round().clamp(1, 30),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'High · Waves Octaves',
              tooltip:
                  'Wave octave count exported in the High subpack (1..30).',
              value: perf.octavesHigh.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesHigh: v.round().clamp(1, 30),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesHigh: v.round().clamp(1, 30),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Ultra · Waves Octaves',
              tooltip:
                  'Wave octave count exported in the Ultra subpack (1..30).',
              value: perf.octavesUltra.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesUltra: v.round().clamp(1, 30),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  octavesUltra: v.round().clamp(1, 30),
                ),
                recordUndo: true,
              ),
            ),
            const Divider(color: kVVBorder, height: 20),
            VVLabeledSlider(
              label: 'Low · Shadow Texel Size',
              tooltip: 'Shadow map texel size for Low tier (1..1024).',
              value: perf.texelLow.toDouble(),
              min: 1,
              max: 1024,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelLow: v.round().clamp(1, 1024),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelLow: v.round().clamp(1, 1024),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Medium · Shadow Texel Size',
              tooltip: 'Shadow map texel size for Medium tier (1..1024).',
              value: perf.texelMedium.toDouble(),
              min: 1,
              max: 1024,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelMedium: v.round().clamp(1, 1024),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelMedium: v.round().clamp(1, 1024),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'High · Shadow Texel Size',
              tooltip: 'Shadow map texel size for High tier (1..1024).',
              value: perf.texelHigh.toDouble(),
              min: 1,
              max: 1024,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelHigh: v.round().clamp(1, 1024),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelHigh: v.round().clamp(1, 1024),
                ),
                recordUndo: true,
              ),
            ),
            VVLabeledSlider(
              label: 'Ultra · Shadow Texel Size',
              tooltip: 'Shadow map texel size for Ultra tier (1..1024).',
              value: perf.texelUltra.toDouble(),
              min: 1,
              max: 1024,
              decimals: 0,
              accent: accent,
              onChanged: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelUltra: v.round().clamp(1, 1024),
                ),
                recordUndo: false,
              ),
              onChangeEnd: (v) => _updatePerf(
                _latestConfig.performance.copyWith(
                  texelUltra: v.round().clamp(1, 1024),
                ),
                recordUndo: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _TierSpecChip extends StatelessWidget {
  final String label;
  final String value;

  const _TierSpecChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.cardElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 10.5),
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(color: c.textSecondary),
            ),
            TextSpan(
              text: value,
              style: WinterTheme.codeStyle(
                context,
                color: c.textPrimary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 9: VVExportTab (Tab index 8)
// ─────────────────────────────────────────────────────────────────────────────

class VVExportTab extends StatefulWidget {
  final VVShaderConfig config;
  final ValueListenable<VVShaderConfig>? configListenable;
  final VVConfigChanged onConfigChanged;
  final Uint8List packIconBytes;
  final VoidCallback onPickIcon;
  final ValidationReport validationReport;
  final ValueListenable<ValidationReport>? validationListenable;
  final List<int>? generatedPackBytes;
  final String? generatedPackName;
  final VoidCallback? onExportPack;
  final VoidCallback? onDownloadPack;
  final VoidCallback? onOpenInMinecraft;

  const VVExportTab({
    super.key,
    required this.config,
    this.configListenable,
    required this.onConfigChanged,
    required this.packIconBytes,
    required this.onPickIcon,
    required this.validationReport,
    this.validationListenable,
    required this.generatedPackBytes,
    required this.generatedPackName,
    this.onExportPack,
    this.onDownloadPack,
    this.onOpenInMinecraft,
  });

  @override
  State<VVExportTab> createState() => _VVExportTabState();
}

class _VVExportTabState extends State<VVExportTab> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.config.packName);
    _descController = TextEditingController(
      text: widget.config.packDescription,
    );
  }

  @override
  void didUpdateWidget(covariant VVExportTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.config.packName != _nameController.text) {
      _nameController.value = TextEditingValue(
        text: widget.config.packName,
        selection: TextSelection.collapsed(
          offset: widget.config.packName.length,
        ),
      );
    }
    if (widget.config.packDescription != _descController.text) {
      _descController.value = TextEditingValue(
        text: widget.config.packDescription,
        selection: TextSelection.collapsed(
          offset: widget.config.packDescription.length,
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  String _buildCodePreviewSnippet(VVShaderConfig cfg) {
    final s = cfg.surface;
    final p = cfg.performance;
    return '// Vibrant Visuals Export Preview\n'
        '{\n'
        '  "pack_name": "${cfg.packName}",\n'
        '  "namespace": "${cfg.packSlug}",\n'
        '  "active_mood": "${cfg.activeMood}",\n'
        '  "tier": "${p.activeTier.name}",\n'
        '  "mers_fallback": [${s.metalness}, ${s.emissive}, ${s.roughness}, ${s.subsurface}],\n'
        '  "waves_enabled": ${cfg.waterGlobal.wavesEnabled},\n'
        '  "caustics_enabled": ${cfg.waterGlobal.causticsEnabled}\n'
        '}';
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final cfg = widget.config;
    final report = widget.validationReport;
    final bytes = widget.generatedPackBytes;

    return Scrollbar(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          VVScopedConfigBuilder(
            fallback: cfg,
            listenable: widget.configListenable,
            builder: (_, liveCfg) {
              final vListenable = widget.validationListenable;
              if (vListenable == null) {
                return VVExportPreviewBanner(
                  packIconBytes: widget.packIconBytes,
                  packName: liveCfg.packName,
                  version: liveCfg.packVersion,
                  isValid: report.isValid,
                  fileSizeInBytes: bytes?.length,
                );
              }
              return ValueListenableBuilder<ValidationReport>(
                valueListenable: vListenable,
                builder: (_, liveReport, _) => VVExportPreviewBanner(
                  packIconBytes: widget.packIconBytes,
                  packName: liveCfg.packName,
                  version: liveCfg.packVersion,
                  isValid: liveReport.isValid,
                  fileSizeInBytes: bytes?.length,
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // 1. Pack Identity Card
          VVSectionCard(
            title: 'Pack Identity',
            accent: accent,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: c.surfaceSolid,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10.5),
                          child: widget.packIconBytes.isEmpty
                              ? Icon(
                                  Icons.image_outlined,
                                  color: accent.withValues(alpha: 0.7),
                                  size: 28,
                                )
                              : Image.memory(
                                  widget.packIconBytes,
                                  width: 64,
                                  height: 64,
                                  cacheWidth: 192,
                                  cacheHeight: 192,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.none,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.broken_image_outlined,
                                    color: c.textMuted,
                                    size: 26,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: widget.onPickIcon,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          backgroundColor: c.surfaceSolid,
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('Choose Icon'),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _nameController,
                          keyboardType: TextInputType.text,
                          textInputAction: TextInputAction.done,
                          enableInteractiveSelection: true,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Pack Name',
                            labelStyle: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: c.surfaceSolid,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: c.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: accent),
                            ),
                          ),
                          onChanged: (v) =>
                              widget.onConfigChanged(cfg.copyWith(packName: v)),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceSolid,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Namespace: ',
                                style: TextStyle(
                                  color: c.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  '${cfg.packSlug}:',
                                  overflow: TextOverflow.ellipsis,
                                  style: WinterTheme.codeStyle(
                                    context,
                                    color: accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                maxLines: 2,
                style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'Pack Description',
                  labelStyle: TextStyle(color: c.textSecondary, fontSize: 12),
                  isDense: true,
                  filled: true,
                  fillColor: c.surfaceSolid,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: c.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: accent),
                  ),
                ),
                onChanged: (v) =>
                    widget.onConfigChanged(cfg.copyWith(packDescription: v)),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. Activation in Minecraft Card
          VVSectionCard(
            title: 'How to Activate in Minecraft',
            accent: accent,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surfaceSolid,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _activationStep(
                      colors: c,
                      accent: accent,
                      number: '1',
                      title: 'Enable Vibrant Visuals Mode',
                      body:
                          'Go to Settings > Video > Graphics Mode > Vibrant Visuals. Note: It is greyed out if any active pack does not support VV.',
                    ),
                    const SizedBox(height: 10),
                    _activationStep(
                      colors: c,
                      accent: accent,
                      number: '2',
                      title: 'Top of Global Resources',
                      body:
                          'Put this pack at the top of your Global Resources list so its Vibrant Visuals configurations take precedence.',
                    ),
                    const SizedBox(height: 10),
                    _activationStep(
                      colors: c,
                      accent: accent,
                      number: '3',
                      title: 'Low-End Devices',
                      body:
                          'On lower-end or mobile devices, select "Favor Performance" in Video settings or choose Low/Medium quality mode.',
                    ),
                    const SizedBox(height: 10),
                    _activationStep(
                      colors: c,
                      accent: accent,
                      number: '4',
                      title: 'Subpack RAM Auto-Selection',
                      body:
                          'Minecraft auto-selects the subpack based on available device RAM. You can override it with the gear icon in Global Resources.',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 3. Collapsible Shader Config Code Preview (Winter Code Palette)
          VVSectionCard(
            title: 'Shader Config Code Preview',
            accent: c.isWinter ? c.iceHighlight : accent,
            collapsible: true,
            initiallyExpanded: false,
            children: [
              VVScopedConfigBuilder(
                fallback: cfg,
                listenable: widget.configListenable,
                builder: (_, liveCfg) => WinterCodePreview(
                  code: _buildCodePreviewSnippet(liveCfg),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _activationStep({
    required WinterColors colors,
    required Color accent,
    required String number,
    required String title,
    required String body,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.2),
            shape: BoxShape.circle,
            border: Border.all(color: accent.withValues(alpha: 0.6)),
          ),
          child: Text(
            number,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
