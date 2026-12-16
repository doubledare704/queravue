import 'package:flutter/foundation.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart' show Plan;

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

enum AssistantTaskKind { generateQuery, explain, optimize, fixError }

@immutable
class AssistantAsk {
  const AssistantAsk({
    required this.providerId,
    required this.task,
    required this.sessionId,
    this.prompt = '',
    this.queryText = '',
    this.errorText = '',
    this.plan,
  });

  final String providerId;
  final AssistantTaskKind task;
  final String sessionId;
  final String prompt;
  final String queryText;
  final String errorText;
  final Plan? plan;
}

sealed class AssistantEvent {
  const AssistantEvent();
}

class AssistantDelta extends AssistantEvent {
  const AssistantDelta(this.text);
  final String text;
}

class AssistantReply extends AssistantEvent {
  const AssistantReply({this.sql = '', this.explanation = '', this.notes = ''});
  final String sql;
  final String explanation;
  final String notes;
}

class AssistantUsageInfo extends AssistantEvent {
  const AssistantUsageInfo({
    required this.inputTokens,
    required this.outputTokens,
    required this.firstToken,
  });
  final int inputTokens;
  final int outputTokens;
  final Duration firstToken;
}

@immutable
class ContextPreview {
  const ContextPreview({
    required this.sections,
    required this.tables,
    required this.estimatedTokens,
    required this.local,
  });

  final List<({String title, String text})> sections;
  final List<String> tables;
  final int estimatedTokens;
  final bool local;
}
