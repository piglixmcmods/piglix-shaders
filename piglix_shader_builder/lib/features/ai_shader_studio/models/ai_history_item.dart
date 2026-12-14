import 'shader_ai_patch.dart';

class AiHistoryItem {
  final String id;
  final String name;
  final String prompt;
  final String targetPackName;
  final ShaderAiPatch patch;
  final DateTime createdAt;

  const AiHistoryItem({
    required this.id,
    required this.name,
    required this.prompt,
    required this.targetPackName,
    required this.patch,
    required this.createdAt,
  });

  List<AiPatchCategory> get categories => patch.categories;
  int get changeCount => patch.changes.length;
  String get summary => patch.summary;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'prompt': prompt,
    'targetPackName': targetPackName,
    'patch': patch.toJson(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory AiHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawPatch = json['patch'];
    final patchMap = rawPatch is Map<String, dynamic>
        ? rawPatch
        : (rawPatch is Map
              ? Map<String, dynamic>.from(rawPatch)
              : <String, dynamic>{});
    return AiHistoryItem(
      id:
          json['id'] as String? ??
          'ai_${DateTime.now().millisecondsSinceEpoch}',
      name: json['name'] as String? ?? 'AI Generated Shader',
      prompt: json['prompt'] as String? ?? '',
      targetPackName:
          json['targetPackName'] as String? ?? 'Piglix Vibrant Pack',
      patch: ShaderAiPatch.fromJson(patchMap),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
