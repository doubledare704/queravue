import 'package:flutter/foundation.dart';

enum ProviderKind {
  anthropic('Anthropic'),
  openAiCompatible('OpenAI-compatible'),
  ollama('Ollama');

  const ProviderKind(this.label);
  final String label;

  bool get needsKey => this != ollama;
}

@immutable
class AssistantProviderConfig {
  const AssistantProviderConfig({
    this.id = '',
    required this.name,
    required this.kind,
    this.baseUrl = '',
    this.model = '',
    this.effort = '',
    this.hasApiKey = false,
    this.local = false,
  });

  final String id;
  final String name;
  final ProviderKind kind;
  final String baseUrl;
  final String model;
  final String effort;
  final bool hasApiKey;
  final bool local;

  bool get isSaved => id.isNotEmpty;

  AssistantProviderConfig copyWith({
    String? name,
    ProviderKind? kind,
    String? baseUrl,
    String? model,
    String? effort,
  }) => AssistantProviderConfig(
    id: id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    baseUrl: baseUrl ?? this.baseUrl,
    model: model ?? this.model,
    effort: effort ?? this.effort,
    hasApiKey: hasApiKey,
    local: local,
  );
}

@immutable
class AssistantModelInfo {
  const AssistantModelInfo({required this.id, this.displayName = ''});

  final String id;
  final String displayName;

  String get label => displayName.isEmpty ? id : displayName;
}

@immutable
class ProviderTestOutcome {
  const ProviderTestOutcome({required this.latency});

  final Duration latency;
}

class AssistantFailure implements Exception {
  const AssistantFailure(this.message, {this.hint = ''});

  final String message;
  final String hint;

  @override
  String toString() => hint.isEmpty ? message : '$message ($hint)';
}
