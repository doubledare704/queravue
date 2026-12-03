import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/job_editor_repository.dart';
import '../domain/job_draft.dart';
import '../domain/task_models.dart';

@immutable
class ChannelsState {
  const ChannelsState({
    this.loading = true,
    this.channels = const [],
    this.failure,
    this.testing = const {},
    this.testResults = const {},
  });

  final bool loading;
  final List<ChannelModel> channels;
  final TaskFailure? failure;
  final Set<String> testing;
  final Map<String, String> testResults;

  ChannelsState copyWith({
    bool? loading,
    List<ChannelModel>? channels,
    TaskFailure? failure,
    bool clearFailure = false,
    Set<String>? testing,
    Map<String, String>? testResults,
  }) => ChannelsState(
    loading: loading ?? this.loading,
    channels: channels ?? this.channels,
    failure: clearFailure ? null : (failure ?? this.failure),
    testing: testing ?? this.testing,
    testResults: testResults ?? this.testResults,
  );
}

final channelsControllerProvider =
    NotifierProvider.autoDispose<ChannelsController, ChannelsState>(
      ChannelsController.new,
    );

class ChannelsController extends Notifier<ChannelsState> {
  JobEditorRepository get _repo => ref.read(jobEditorRepositoryProvider);

  @override
  ChannelsState build() {
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(reload());
    });
    return const ChannelsState();
  }

  Future<void> reload() async {
    final result = await _repo.listChannels();
    if (!ref.mounted) return;
    state = result.isOk
        ? state.copyWith(
            loading: false,
            channels: result.value,
            clearFailure: true,
          )
        : state.copyWith(loading: false, failure: result.error);
  }

  Future<TaskFailure?> save(
    ChannelModel channel,
    ChannelSecretsInput secrets,
  ) async {
    final result = await _repo.saveChannel(channel, secrets);
    if (!ref.mounted) return result.error;
    if (!result.isOk) return result.error;
    await reload();
    return null;
  }

  Future<TaskFailure?> delete(String channelId) async {
    final failure = await _repo.deleteChannel(channelId);
    if (!ref.mounted) return failure;
    if (failure == null) await reload();
    return failure;
  }

  Future<void> test(String channelId) async {
    state = state.copyWith(testing: {...state.testing, channelId});
    final result = await _repo.testChannel(channelId);
    if (!ref.mounted) return;
    final message = !result.isOk
        ? result.error!.message
        : (result.value! ? 'Sample delivered' : 'Not delivered');
    state = state.copyWith(
      testing: {...state.testing}..remove(channelId),
      testResults: {...state.testResults, channelId: message},
    );
  }
}
