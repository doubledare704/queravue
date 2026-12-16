import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/assistant.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/assistant.pbenum.dart' as pbe;
import '../domain/assistant_models.dart';

abstract interface class AssistantRepository {
  Future<List<AssistantProviderConfig>> listProviders();

  /// [apiKey] goes straight to core; null keeps the stored key.
  Future<AssistantProviderConfig> saveProvider(
    AssistantProviderConfig provider, {
    String? apiKey,
  });

  Future<void> deleteProvider(String id);

  Future<ProviderTestOutcome> testProvider(String id);

  Future<List<AssistantModelInfo>> listModels(String providerId);

  Future<ContextPreview> previewContext(AssistantAsk ask);

  /// Cancelling the subscription cancels the provider request. Provider
  /// failures arrive as [AssistantFailure] errors.
  Stream<AssistantEvent> generate(AssistantAsk ask);
}

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcAssistantRepository(() => supervisor.connection);
});

class GrpcAssistantRepository implements AssistantRepository {
  GrpcAssistantRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 30));

  Future<T> _call<T>(Future<T> Function(CoreConnection conn) f) async {
    final conn = _connection();
    if (conn == null) throw const AssistantFailure('Core is not connected');
    try {
      return await f(conn);
    } on GrpcError catch (e) {
      throw AssistantFailure(
        e.code == StatusCode.unimplemented
            ? 'This core does not support the assistant yet'
            : (e.message ?? 'Core call failed'),
      );
    }
  }

  void _throwIf(pb.AssistantError e) {
    if (e.kind != pbe.AssistantErrorKind.ASSISTANT_ERROR_KIND_UNSPECIFIED ||
        e.message.isNotEmpty) {
      throw AssistantFailure(e.message, hint: e.hint);
    }
  }

  @override
  Future<List<AssistantProviderConfig>> listProviders() => _call((c) async {
    final r = await c.assistantService.listProviders(
      pb.ListProvidersRequest(),
      options: _options,
    );
    return r.providers.map(_fromProto).toList();
  });

  @override
  Future<AssistantProviderConfig> saveProvider(
    AssistantProviderConfig provider, {
    String? apiKey,
  }) => _call((c) async {
    final req = pb.SaveProviderRequest(provider: _toProto(provider));
    if (apiKey != null && apiKey.isNotEmpty) req.apiKey = apiKey;
    final r = await c.assistantService.saveProvider(req, options: _options);
    if (r.hasError()) _throwIf(r.error);
    return _fromProto(r.provider);
  });

  @override
  Future<void> deleteProvider(String id) => _call((c) async {
    final r = await c.assistantService.deleteProvider(
      pb.DeleteProviderRequest(id: id),
      options: _options,
    );
    if (r.hasError()) _throwIf(r.error);
  });

  @override
  Future<ProviderTestOutcome> testProvider(String id) => _call((c) async {
    final r = await c.assistantService.testProvider(
      pb.TestProviderRequest(id: id),
      options: _options,
    );
    if (!r.ok) {
      _throwIf(r.error);
      throw const AssistantFailure('The provider did not answer');
    }
    return ProviderTestOutcome(latency: Duration(milliseconds: r.latencyMs));
  });

  @override
  Future<List<AssistantModelInfo>> listModels(String providerId) =>
      _call((c) async {
        final r = await c.assistantService.listModels(
          pb.ListModelsRequest(providerId: providerId),
          options: _options,
        );
        if (r.hasError()) _throwIf(r.error);
        return [
          for (final m in r.models)
            AssistantModelInfo(id: m.id, displayName: m.displayName),
        ];
      });

  @override
  Future<ContextPreview> previewContext(AssistantAsk ask) => _call((c) async {
    final r = await c.assistantService.previewContext(
      pb.PreviewContextRequest(request: _askToProto(ask)),
      options: _options,
    );
    if (r.hasError()) _throwIf(r.error);
    return ContextPreview(
      sections: [for (final s in r.sections) (title: s.title, text: s.text)],
      tables: r.tables,
      estimatedTokens: r.estimatedTokens,
      local: r.local,
    );
  });

  @override
  Stream<AssistantEvent> generate(AssistantAsk ask) {
    final conn = _connection();
    if (conn == null) {
      return Stream.error(const AssistantFailure('Core is not connected'));
    }
    return mapGenerateStream(
      conn.assistantService.generate(
        pb.GenerateRequest(request: _askToProto(ask)),
      ),
    );
  }
}

/// Cancelling the result cancels [source] at once, which ends the gRPC call.
Stream<AssistantEvent> mapGenerateStream(Stream<pb.GenerateResponse> source) =>
    source
        .map(_eventOf)
        .where((e) => e != null)
        .cast<AssistantEvent>()
        .transform(
          StreamTransformer<AssistantEvent, AssistantEvent>.fromHandlers(
            handleError: (e, st, sink) => sink.addError(
              e is GrpcError
                  ? AssistantFailure(
                      e.code == StatusCode.unimplemented
                          ? 'This core does not support the assistant yet'
                          : (e.message ?? 'Core call failed'),
                    )
                  : e,
              st,
            ),
          ),
        );

AssistantEvent? _eventOf(pb.GenerateResponse e) => switch (e.whichEvent()) {
  pb.GenerateResponse_Event.delta => AssistantDelta(e.delta),
  pb.GenerateResponse_Event.final_2 => AssistantReply(
    sql: e.final_2.sql,
    explanation: e.final_2.explanation,
    notes: e.final_2.notes,
  ),
  pb.GenerateResponse_Event.usage => AssistantUsageInfo(
    inputTokens: e.usage.inputTokens,
    outputTokens: e.usage.outputTokens,
    firstToken: Duration(milliseconds: e.usage.firstTokenMs),
  ),
  pb.GenerateResponse_Event.error => throw AssistantFailure(
    e.error.message,
    hint: e.error.hint,
  ),
  pb.GenerateResponse_Event.notSet => null,
};

pb.AssistantRequest _askToProto(AssistantAsk a) => pb.AssistantRequest(
  providerId: a.providerId,
  task: switch (a.task) {
    AssistantTaskKind.generateQuery =>
      pbe.AssistantTask.ASSISTANT_TASK_GENERATE_QUERY,
    AssistantTaskKind.explain => pbe.AssistantTask.ASSISTANT_TASK_EXPLAIN,
    AssistantTaskKind.optimize => pbe.AssistantTask.ASSISTANT_TASK_OPTIMIZE,
    AssistantTaskKind.fixError => pbe.AssistantTask.ASSISTANT_TASK_FIX_ERROR,
  },
  sessionId: a.sessionId,
  prompt: a.prompt,
  queryText: a.queryText,
  errorText: a.errorText,
  plan: a.plan,
);

AssistantProviderConfig _fromProto(pb.AssistantProvider p) =>
    AssistantProviderConfig(
      id: p.id,
      name: p.name,
      kind: switch (p.kind) {
        pbe.AssistantProviderKind.ASSISTANT_PROVIDER_KIND_ANTHROPIC =>
          ProviderKind.anthropic,
        pbe.AssistantProviderKind.ASSISTANT_PROVIDER_KIND_OLLAMA =>
          ProviderKind.ollama,
        _ => ProviderKind.openAiCompatible,
      },
      baseUrl: p.baseUrl,
      model: p.model,
      effort: p.effort,
      hasApiKey: p.hasApiKey,
      local: p.local,
    );

pb.AssistantProvider _toProto(AssistantProviderConfig p) =>
    pb.AssistantProvider(
      id: p.id,
      name: p.name,
      kind: switch (p.kind) {
        ProviderKind.anthropic =>
          pbe.AssistantProviderKind.ASSISTANT_PROVIDER_KIND_ANTHROPIC,
        ProviderKind.openAiCompatible =>
          pbe.AssistantProviderKind.ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE,
        ProviderKind.ollama =>
          pbe.AssistantProviderKind.ASSISTANT_PROVIDER_KIND_OLLAMA,
      },
      baseUrl: p.baseUrl,
      model: p.model,
      effort: p.effort,
    );
