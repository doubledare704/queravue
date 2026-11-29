import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:http2/transport.dart';
import 'package:queravue/core_client/gen/queravue/v1/transfer.pb.dart';
import 'package:queravue/core_client/grpc_stream.dart';
import 'package:queravue/features/connections/domain/cancellation.dart';

import '../support/test_h2_server.dart';

const _path = '/queravue.v1.TransferService/Import';

Stream<ImportRequest> _requests(List<List<int>> chunks) async* {
  yield ImportRequest(header: ImportHeader(sessionId: 's1'));
  for (final chunk in chunks) {
    yield ImportRequest(chunk: chunk);
  }
}

Stream<ImportResponse> _call(
  TestH2Server server,
  Stream<ImportRequest> requests,
  CancellationToken cancel, {
  String token = 'tok-import',
  Duration idleTimeout = const Duration(seconds: 30),
}) => bidirectionalGrpcCall<ImportRequest, ImportResponse>(
  address: server.address,
  token: token,
  path: _path,
  requests: requests,
  decode: ImportResponse.fromBuffer,
  cancel: cancel,
  label: 'Import',
  port: server.port,
  idleTimeout: idleTimeout,
);

Future<void> _drain(ServerTransportStream stream) async {
  try {
    await stream.incomingMessages.drain<void>();
  } on Object {
    // The client resets the stream.
  }
}

void _okHeaders(ServerTransportStream stream) => stream.sendHeaders([
  Header.ascii(':status', '200'),
  Header.ascii('content-type', 'application/grpc'),
]);

void _send(ServerTransportStream stream, ImportResponse response) =>
    stream.sendData(frameGrpcMessage(response.writeToBuffer()));

void _finish(ServerTransportStream stream, {int status = 0, String? message}) =>
    stream.sendHeaders([
      Header.ascii('grpc-status', '$status'),
      if (message != null) Header.ascii('grpc-message', message),
    ], endStream: true);

ImportResponse _progress(int rows) =>
    ImportResponse(progress: ImportProgress(rowsCommitted: Int64(rows)));

void main() {
  test('delivers events while the client is still sending', () async {
    final headers = <String, String>{};
    final received = <ImportRequest>[];
    final firstChunkSeen = Completer<void>();
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      _okHeaders(stream);
      final decoder = GrpcHttpDecoder();
      await for (final message in stream.incomingMessages.transform(decoder)) {
        if (message is GrpcMetadata) headers.addAll(message.metadata);
        if (message is GrpcData) {
          received.add(ImportRequest.fromBuffer(message.data));
          if (received.length == 2) {
            _send(stream, _progress(500));
            firstChunkSeen.complete();
          }
        }
      }
      _send(stream, _progress(900));
      _send(
        stream,
        ImportResponse(summary: ImportSummary(ddl: 'CREATE TABLE t ()')),
      );
      _finish(stream);
    });
    addTearDown(server.close);

    final gate = Completer<void>();
    Stream<ImportRequest> gated() async* {
      yield ImportRequest(header: ImportHeader(sessionId: 's1'));
      yield ImportRequest(chunk: [1, 2, 3]);
      await gate.future;
      yield ImportRequest(chunk: [4, 5]);
    }

    final events = <ImportResponse>[];
    final done = Completer<void>();
    _call(server, gated(), CancellationToken()).listen((event) {
      events.add(event);
      if (events.length == 1) gate.complete();
    }, onDone: done.complete);
    await done.future;

    expect(events.map((e) => e.whichEvent()), [
      ImportResponse_Event.progress,
      ImportResponse_Event.progress,
      ImportResponse_Event.summary,
    ]);
    expect(events.last.summary.ddl, 'CREATE TABLE t ()');
    expect(received.map((r) => r.whichMessage()), [
      ImportRequest_Message.header,
      ImportRequest_Message.chunk,
      ImportRequest_Message.chunk,
    ]);
    expect(headers[':path'], _path);
    expect(headers['authorization'], 'Bearer tok-import');
    expect(headers['te'], 'trailers');
  });

  test('surfaces a trailers-only error and redacts the token', () async {
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      stream.sendHeaders([
        Header.ascii(':status', '200'),
        Header.ascii('content-type', 'application/grpc'),
        Header.ascii('grpc-status', '${StatusCode.failedPrecondition}'),
        Header.ascii('grpc-message', 'bad%20tok-import%20session'),
      ], endStream: true);
    });
    addTearDown(server.close);

    final events = <ImportResponse>[];
    final error = Completer<Object>();
    _call(
      server,
      _requests([]),
      CancellationToken(),
    ).listen(events.add, onError: error.complete);
    final failure = await error.future;

    expect(events, isEmpty);
    expect(failure, isA<GrpcError>());
    expect((failure as GrpcError).code, StatusCode.failedPrecondition);
    expect(failure.message, 'bad <redacted> session');
  });

  test('delivers events before a failing status', () async {
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      _okHeaders(stream);
      _send(stream, _progress(10));
      _finish(stream, status: StatusCode.internal, message: 'boom');
    });
    addTearDown(server.close);

    final events = <ImportResponse>[];
    final error = Completer<Object>();
    _call(
      server,
      _requests([]),
      CancellationToken(),
    ).listen(events.add, onError: error.complete);
    final failure = await error.future;

    expect(events, hasLength(1));
    expect((failure as GrpcError).code, StatusCode.internal);
    expect(failure.message, 'boom');
  });

  test('a server that finishes early ends the call without an error', () async {
    final sourceClosed = Completer<void>();
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      _okHeaders(stream);
      _send(
        stream,
        ImportResponse(
          error: TransferError(
            kind: TransferErrorKind.TRANSFER_ERROR_KIND_CONSTRAINT,
            message: 'duplicate key',
          ),
        ),
      );
      _send(stream, ImportResponse(summary: ImportSummary()));
      _finish(stream);
    });
    addTearDown(server.close);

    Stream<ImportRequest> endless() async* {
      try {
        yield ImportRequest(header: ImportHeader(sessionId: 's1'));
        while (true) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
          yield ImportRequest(chunk: List.filled(1024, 7));
        }
      } finally {
        sourceClosed.complete();
      }
    }

    final events = await _call(server, endless(), CancellationToken()).toList();

    expect(events.map((e) => e.whichEvent()), [
      ImportResponse_Event.error,
      ImportResponse_Event.summary,
    ]);
    await sourceClosed.future.timeout(const Duration(seconds: 2));
  });

  test('cancelling resets the stream and reports OperationCancelled', () async {
    final serverTerminated = Completer<int?>();
    final sawHeader = Completer<void>();
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      stream.onTerminated = (code) {
        if (!serverTerminated.isCompleted) serverTerminated.complete(code);
      };
      _okHeaders(stream);
      _send(stream, _progress(1));
      sawHeader.complete();
      await _drain(stream);
    });
    addTearDown(server.close);

    final cancel = CancellationToken();
    Stream<ImportRequest> open() async* {
      yield ImportRequest(header: ImportHeader(sessionId: 's1'));
      await Completer<void>().future;
    }

    final events = <ImportResponse>[];
    final error = Completer<Object>();
    _call(server, open(), cancel).listen(events.add, onError: error.complete);
    await sawHeader.future;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    cancel.cancel();

    expect(await error.future, isA<OperationCancelled>());
    expect(events, hasLength(1));
    expect(await serverTerminated.future, ErrorCode.CANCEL);
  });

  test('cancelling the subscription resets the stream', () async {
    final serverTerminated = Completer<int?>();
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      stream.onTerminated = (code) {
        if (!serverTerminated.isCompleted) serverTerminated.complete(code);
      };
      _okHeaders(stream);
      _send(stream, _progress(1));
      await _drain(stream);
    });
    addTearDown(server.close);

    Stream<ImportRequest> open() async* {
      yield ImportRequest(header: ImportHeader(sessionId: 's1'));
      await Completer<void>().future;
    }

    final subscription = _call(
      server,
      open(),
      CancellationToken(),
    ).listen((_) {});
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await subscription.cancel();

    expect(await serverTerminated.future, ErrorCode.CANCEL);
  });

  test('a call cancelled before it starts opens no connection', () async {
    final server = await TestH2Server.start(
      InternetAddress.loopbackIPv4,
      (_) async {},
    );
    addTearDown(server.close);
    final cancel = CancellationToken()..cancel();

    await expectLater(
      _call(server, _requests([]), cancel).toList(),
      throwsA(isA<OperationCancelled>()),
    );
    expect(server.connectionCount, 0);
  });

  test('an idle server times the call out', () async {
    final server = await TestH2Server.start(InternetAddress.loopbackIPv4, (
      stream,
    ) async {
      _okHeaders(stream);
      await _drain(stream);
    });
    addTearDown(server.close);

    await expectLater(
      _call(
        server,
        _requests([]),
        CancellationToken(),
        idleTimeout: const Duration(milliseconds: 80),
      ).toList(),
      throwsA(
        isA<GrpcError>().having(
          (e) => e.code,
          'code',
          StatusCode.deadlineExceeded,
        ),
      ),
    );
  });
}
