// Spike S1 (throwaway): the app's launcher steps against a real queravued, run with plain `dart`.
// Usage: dart afunix_probe.dart <path-to-queravued>
import 'dart:async';
import 'dart:io';

Future<void> main(List<String> args) async {
  final binary = args.single;
  final dir = await Directory.systemTemp.createTemp('queravue-');
  final socket = '${dir.path}${Platform.pathSeparator}core.sock';
  print('socket path: $socket (${socket.length} chars)');
  final process = await Process.start(binary, [
    '--socket', socket, '--exit-on-stdin-eof',
  ], environment: {'QUERAVUE_TOKEN': 'spike-token'});
  process.stderr.drain<void>();
  process.stdout.drain<void>();

  var type = FileSystemEntityType.notFound;
  for (var i = 0; i < 100; i++) {
    type = FileSystemEntity.typeSync(socket);
    if (type != FileSystemEntityType.notFound) break;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  print('typeSync after start: $type (launcher waits for unixDomainSock)');

  try {
    final s = await Socket.connect(
      InternetAddress(socket, type: InternetAddressType.unix),
      0,
      timeout: const Duration(seconds: 2),
    );
    s.destroy();
    print('AF_UNIX connect: ok');
  } on Object catch (e) {
    print('AF_UNIX connect: FAILED $e');
  }

  final signalled = process.kill(ProcessSignal.sigterm);
  print('kill(sigterm) returned $signalled');
  final code = await process.exitCode.timeout(
    const Duration(seconds: 3),
    onTimeout: () => -999,
  );
  print('exit after sigterm: $code (-999 = still running after 3 s)');
  if (code == -999) process.kill();
  await dir.delete(recursive: true).catchError((Object e) {
    print('delete socket dir: FAILED $e');
    return dir;
  });
  print('name resolved by launcher: ${File(Platform.resolvedExecutable).parent.path}/queravued');
}
