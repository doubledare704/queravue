import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';
import 'package:queravue/features/history/data/history_repository.dart';
import 'package:queravue/features/history/domain/history_models.dart';

class FakeAssistantRepository implements AssistantRepository {
  final providers = <AssistantProviderConfig>[];
  final savedKeys = <String, String>{};
  AssistantFailure? testFailure;
  var models = const [
    AssistantModelInfo(id: 'm-small'),
    AssistantModelInfo(id: 'm-big', displayName: 'Big one'),
  ];
  var _next = 1;
  AssistantFailure? listError;

  final asks = <AssistantAsk>[];
  var events = <AssistantEvent>[];
  Stream<AssistantEvent>? liveStream;
  var preview = const ContextPreview(
    sections: [(title: 'Schema', text: 'public.orders(id int)')],
    tables: ['public.orders'],
    estimatedTokens: 42,
    local: false,
  );

  @override
  Future<ContextPreview> previewContext(AssistantAsk ask) async {
    asks.add(ask);
    return preview;
  }

  @override
  Stream<AssistantEvent> generate(AssistantAsk ask) {
    asks.add(ask);
    return liveStream ?? Stream.fromIterable(events);
  }

  @override
  Future<List<AssistantProviderConfig>> listProviders() async {
    if (listError case final e?) throw e;
    return [...providers];
  }

  @override
  Future<AssistantProviderConfig> saveProvider(
    AssistantProviderConfig provider, {
    String? apiKey,
  }) async {
    final id = provider.isSaved ? provider.id : 'p${_next++}';
    if (apiKey != null) savedKeys[id] = apiKey;
    final saved = AssistantProviderConfig(
      id: id,
      name: provider.name,
      kind: provider.kind,
      baseUrl: provider.baseUrl,
      model: provider.model,
      hasApiKey: savedKeys.containsKey(id),
    );
    providers
      ..removeWhere((p) => p.id == id)
      ..add(saved);
    return saved;
  }

  @override
  Future<void> deleteProvider(String id) async =>
      providers.removeWhere((p) => p.id == id);

  @override
  Future<ProviderTestOutcome> testProvider(String id) async {
    if (testFailure case final f?) throw f;
    return const ProviderTestOutcome(latency: Duration(milliseconds: 42));
  }

  @override
  Future<List<AssistantModelInfo>> listModels(String providerId) async =>
      models;
}

class FakeHistoryRepository implements HistoryRepository {
  FakeHistoryRepository(this.items);

  final List<HistoryItem> items;

  @override
  Future<HistoryPage> listHistory({
    String? connectionId,
    String? searchQuery,
    int limit = 50,
    int offset = 0,
  }) async => HistoryPage(items: items, totalCount: items.length);

  @override
  Future<void> clearHistory([String? connectionId]) async {}
}
