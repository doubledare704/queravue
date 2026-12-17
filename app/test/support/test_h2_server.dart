import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http2/transport.dart';

class TestH2Server {
  TestH2Server._(this.socket, this.address, this.port, this._tempDir);

  final ServerSocket socket;
  final InternetAddress address;
  final int port;
  final Directory? _tempDir;
  final List<ServerTransportConnection> _connections = [];
  final List<Socket> _rawSockets = [];
  StreamSubscription<Socket>? _sub;
  int connectionCount = 0;

  static Future<TestH2Server> start(
    InternetAddress address,
    Future<void> Function(ServerTransportStream stream) onStream, {
    bool rawAcceptOnly = false,
  }) async {
    final socket = await ServerSocket.bind(address, 0);
    final server = TestH2Server._(socket, address, socket.port, null);
    server._listen(onStream, rawAcceptOnly: rawAcceptOnly);
    return server;
  }

  static Future<TestH2Server> startUnix(
    Future<void> Function(ServerTransportStream stream) onStream,
  ) async {
    final dir = await Directory.systemTemp.createTemp('queravue-h2-');
    final addr = InternetAddress(
      '${dir.path}/core.sock',
      type: InternetAddressType.unix,
    );
    final socket = await ServerSocket.bind(addr, 0);
    final server = TestH2Server._(socket, addr, 0, dir);
    server._listen(onStream);
    return server;
  }

  void _listen(
    Future<void> Function(ServerTransportStream stream) onStream, {
    bool rawAcceptOnly = false,
  }) {
    _sub = socket.listen((client) {
      connectionCount++;
      _rawSockets.add(client);
      if (rawAcceptOnly) return;
      final conn = ServerTransportConnection.viaSocket(client);
      _connections.add(conn);
      conn.incomingStreams.listen(
        (stream) => unawaited(onStream(stream)),
        onError: (_) {},
      );
    });
  }

  Future<void> close() async {
    await _sub?.cancel();
    for (final conn in _connections) {
      try {
        await conn.terminate().timeout(
          const Duration(milliseconds: 100),
          onTimeout: () {},
        );
      } on Object {
        // package:http2 asserts when queued messages remain at terminate; the sockets are destroyed below anyway.
      }
    }
    for (final s in _rawSockets) {
      s.destroy();
    }
    await socket.close();
    if (_tempDir != null && _tempDir.existsSync()) {
      await _tempDir.delete(recursive: true);
    }
  }
}

Uint8List frameGrpcMessage(List<int> payload, {int compressed = 0}) {
  final out = Uint8List(5 + payload.length);
  out[0] = compressed;
  out.buffer.asByteData().setUint32(1, payload.length);
  out.setRange(5, out.length, payload);
  return out;
}
