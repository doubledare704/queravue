import 'dart:io';

import 'package:grpc/grpc.dart';

Future<void> main(List<String> args) async {
  final path = args.first;
  final address = InternetAddress(path, type: InternetAddressType.unix);
  stdout.writeln('platform=${Platform.operatingSystemVersion}');
  final socket = await Socket.connect(address, 0);
  stdout.writeln('raw AF_UNIX connect OK: ${socket.remoteAddress.type}');
  await socket.close();
  final channel = ClientChannel(
    address,
    port: 0,
    options: const ChannelOptions(credentials: ChannelCredentials.insecure()),
  );
  final method = ClientMethod<List<int>, List<int>>(
    '/grpc.health.v1.Health/Check',
    (v) => v,
    (v) => v,
  );
  final bytes = await channel.createCall(method, Stream.value(<int>[]), CallOptions()).response.single;
  stdout.writeln('grpc Health/Check response bytes=$bytes (expect [8, 1] = SERVING)');
  await channel.shutdown();
}
