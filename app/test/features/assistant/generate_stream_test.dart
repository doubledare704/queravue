import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/assistant.pb.dart' as pb;
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';

void main() {
  test('cancelling before the first event cancels the source call', () async {
    var cancelled = false;
    final source = StreamController<pb.GenerateResponse>(
      onCancel: () => cancelled = true,
    );
    final sub = mapGenerateStream(source.stream).listen((_) {});
    await sub.cancel();
    expect(cancelled, isTrue);
    await source.close();
  });

  test('maps events and turns an error event into a failure', () async {
    final events = mapGenerateStream(
      Stream.fromIterable([
        pb.GenerateResponse(delta: 'SE'),
        pb.GenerateResponse(final_2: pb.AssistantReply(sql: 'SELECT 1')),
        pb.GenerateResponse(error: pb.AssistantError(message: 'denied')),
      ]),
    );
    final seen = <Object>[];
    final done = Completer<void>();
    events.listen(seen.add, onError: seen.add, onDone: done.complete);
    await done.future;
    expect(seen[0], isA<AssistantDelta>());
    expect((seen[1] as AssistantReply).sql, 'SELECT 1');
    expect((seen[2] as AssistantFailure).message, 'denied');
  });
}
