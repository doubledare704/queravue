import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/assistant_repository.dart';
import '../domain/assistant_models.dart';

final assistantProvidersProvider =
    AsyncNotifierProvider<
      AssistantProvidersController,
      List<AssistantProviderConfig>
    >(AssistantProvidersController.new);

class AssistantProvidersController
    extends AsyncNotifier<List<AssistantProviderConfig>> {
  AssistantRepository get _repo => ref.read(assistantRepositoryProvider);

  @override
  Future<List<AssistantProviderConfig>> build() => _repo.listProviders();

  Future<AssistantProviderConfig> save(
    AssistantProviderConfig provider, {
    String? apiKey,
  }) async {
    final saved = await _repo.saveProvider(provider, apiKey: apiKey);
    state = await AsyncValue.guard(_repo.listProviders);
    return saved;
  }

  Future<void> delete(String id) async {
    await _repo.deleteProvider(id);
    state = await AsyncValue.guard(_repo.listProviders);
  }

  Future<ProviderTestOutcome> test(String id) => _repo.testProvider(id);

  Future<List<AssistantModelInfo>> models(String id) => _repo.listModels(id);
}
