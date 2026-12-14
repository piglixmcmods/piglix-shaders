import 'package:flutter/material.dart';
import 'nether_pixel_box.dart';

class AiPromptSuggestion {
  final String label;
  final String prompt;
  final bool curated;

  const AiPromptSuggestion({
    required this.label,
    required this.prompt,
    this.curated = false,
  });
}

const List<AiPromptSuggestion> kAiPromptIdeas = [
  AiPromptSuggestion(
    label: 'Red Moon',
    curated: true,
    prompt:
        'Create a dramatic Red Moon night atmosphere with deep crimson zenith skies, glowing red moonlight, and moody dusk fog.',
  ),
  AiPromptSuggestion(
    label: 'Blood Moon',
    prompt:
        'Design an intense Blood Moon look with crimson horizon haze, dim ambient sky, and eerie twilight shadows.',
  ),
  AiPromptSuggestion(
    label: 'Dark Nether World',
    prompt:
        'Transform the atmosphere into a Dark Nether World with ember-orange horizon light, dense smoky fog, and warm glowing torches.',
  ),
  AiPromptSuggestion(
    label: 'Purple Galaxy',
    curated: true,
    prompt:
        'Build a cosmic Purple Galaxy night sky with deep violet zenith tones, luminous magenta horizon glow, and subtle atmospheric mist.',
  ),
  AiPromptSuggestion(
    label: 'End Dimension',
    prompt:
        'Create a surreal End Dimension aesthetic with dark void-purple twilight, mystical cyan highlights, and soft ambient haze.',
  ),
  AiPromptSuggestion(
    label: 'Haunted Night',
    prompt:
        'Craft a spooky Haunted Night world with dense ghostly fog, cold desaturated moonlight, and crisp warm lantern contrast.',
  ),
  AiPromptSuggestion(
    label: 'RTX Style Graphics',
    curated: true,
    prompt:
        'Style request: emulate a high-contrast RTX-inspired visual style using vibrant sunlight, glossy reflective water, crisp shadows, and balanced bloom.',
  ),
  AiPromptSuggestion(
    label: 'PS5 Style MCPE',
    prompt:
        'Style request: console-inspired cinematic visuals with rich atmospheric scattering, dramatic contrast shadows, and filmic ACES color grading.',
  ),
  AiPromptSuggestion(
    label: 'Ultra Realistic Shader',
    prompt:
        'Create an ultra realistic shader look with natural sky scattering, crisp directional sun intensity, clear water refraction, and balanced exposure.',
  ),
  AiPromptSuggestion(
    label: 'Cinematic Lighting',
    curated: true,
    prompt:
        'Make the shader cinematic with ACES tone mapping, warm directional sunlight, rich shadows, and dramatic color grading.',
  ),
  AiPromptSuggestion(
    label: 'Realistic Shadows',
    prompt:
        'Enhance shadow depth and sunlight angle contrast for crisp, natural daylight definition without crushing indoor cave visibility.',
  ),
  AiPromptSuggestion(
    label: 'Vibrant Visuals',
    prompt:
        'Boost daylight sky vibrance, saturated foliage warmth, and crisp emerald-blue water clarity while staying balanced for everyday play.',
  ),
  AiPromptSuggestion(
    label: 'Redmi Low-End',
    curated: true,
    prompt:
        'Performance style: favor conservative low-tier visual settings, lightweight lighting, and gentle fog suited for budget Android devices.',
  ),
  AiPromptSuggestion(
    label: '2GB RAM Smooth Shader',
    prompt:
        'Performance style: prioritize lightweight shader settings, minimal volumetric fog cost, and low-tier quality for smooth mobile gameplay.',
  ),
  AiPromptSuggestion(
    label: 'Low-End Android',
    prompt:
        'Improve sky colors and clean daylight warmth while maintaining low-tier mobile performance and lightweight water settings.',
  ),
  AiPromptSuggestion(
    label: 'Potato Device',
    prompt:
        'Keep visual overhead minimal with low-tier settings, soft ambient lighting, and clean unobstructed fog visibility.',
  ),
  AiPromptSuggestion(
    label: 'Maximum FPS',
    prompt:
        'Target lightweight Vibrant Visuals settings with minimal shadow load, restrained fog density, and clean bright clarity.',
  ),
  AiPromptSuggestion(
    label: 'Lightweight Shader',
    prompt:
        'Apply lightweight lighting, gentle atmospheric scattering, and balanced low-tier water visuals without heavy bloom.',
  ),
  AiPromptSuggestion(
    label: 'Crystal Clear Water',
    curated: true,
    prompt:
        'Make the water look crystal clear and turquoise with smooth waves, low turbidity, and bright underwater visibility.',
  ),
  AiPromptSuggestion(
    label: 'Realistic Ocean',
    prompt:
        'Create deep realistic sapphire ocean water with natural wave motion, crisp sunlit surface reflections, and subtle horizon haze.',
  ),
  AiPromptSuggestion(
    label: 'Beautiful Sunset',
    curated: true,
    prompt:
        'Create a beautiful sunset with warm amber-orange skies, rose-gold horizon haze, and soft golden sunlight.',
  ),
  AiPromptSuggestion(
    label: 'Aurora Sky',
    prompt:
        'Craft an enchanting Aurora Sky night palette with glowing emerald-violet zenith hues, cool horizon mist, and gentle moonlight.',
  ),
  AiPromptSuggestion(
    label: 'Realistic Rain',
    prompt:
        'Create a moody overcast rainy atmosphere with cool slate storm clouds, wet-look surface contrast, and soft misty fog.',
  ),
  AiPromptSuggestion(
    label: 'Magical Forest',
    curated: true,
    prompt:
        'Create a serene Magical Forest world with soft golden-emerald morning mist, rich woodland warmth, and dreamy sunlit haze.',
  ),
];

class AiPromptSuggestions extends StatefulWidget {
  final NetherPalette palette;
  final bool enabled;
  final String currentPrompt;
  final ValueChanged<String> onSelectSuggestion;

  const AiPromptSuggestions({
    super.key,
    required this.palette,
    required this.enabled,
    required this.onSelectSuggestion,
    this.currentPrompt = '',
  });

  @override
  State<AiPromptSuggestions> createState() => _AiPromptSuggestionsState();
}

class _AiPromptSuggestionsState extends State<AiPromptSuggestions> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cleanCurrent = widget.currentPrompt.trim();
    final visibleIdeas = _showAll
        ? kAiPromptIdeas
        : kAiPromptIdeas.where((e) => e.curated).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'POPULAR SHADER IDEAS',
          style: TextStyle(
            color: p.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: visibleIdeas
              .map((idea) {
                final selected = cleanCurrent == idea.prompt.trim();
                return Semantics(
                  button: true,
                  selected: selected,
                  label: idea.label,
                  child: InkWell(
                    onTap: widget.enabled
                        ? () => widget.onSelectSuggestion(idea.prompt)
                        : null,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: NetherPixelBox(
                        borderWidth: 2,
                        borderColor: selected ? p.portalViolet : p.borderLine,
                        fillColor: selected ? p.elevated : p.deep,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        child: Text(
                          idea.label,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              })
              .toList(growable: false),
        ),
        const SizedBox(height: 6),
        Semantics(
          button: true,
          label: _showAll ? 'Show fewer ideas' : 'Show more ideas',
          child: InkWell(
            key: const Key('ai_toggle_more_ideas_btn'),
            onTap: () => setState(() => _showAll = !_showAll),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 42),
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: 1.0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 2,
                  ),
                  child: Text(
                    _showAll ? 'Show fewer ideas' : 'Show more ideas',
                    style: TextStyle(
                      color: p.lavender,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
