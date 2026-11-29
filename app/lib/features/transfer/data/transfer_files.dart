import 'dart:io';

import '../../connections/domain/cancellation.dart';
import '../domain/transfer_models.dart';

Stream<List<int>> readTransferFile(
  File file,
  CancellationToken cancel, {
  int? limit,
}) async* {
  final source = await file.open();
  var sent = 0;
  try {
    while (!cancel.isCancelled && (limit == null || sent < limit)) {
      final wanted = limit == null
          ? transferChunkBytes
          : (limit - sent).clamp(1, transferChunkBytes);
      final chunk = await source.read(wanted);
      if (chunk.isEmpty || cancel.isCancelled) break;
      sent += chunk.length;
      yield chunk;
    }
    if (cancel.isCancelled) throw const OperationCancelled();
  } finally {
    await source.close();
  }
}

Future<ExportCompleted> saveExport(
  File destination,
  Stream<ExportEvent> events,
  CancellationToken cancel,
  void Function(ExportProgressed) progress,
) async {
  final staging = await destination.absolute.parent.createTemp(
    '.queravue-export-',
  );
  final file = File('${staging.path}${Platform.pathSeparator}export');
  try {
    final output = await file.open(mode: FileMode.write);
    ExportCompleted? completed;
    var written = 0;
    try {
      await for (final event in events) {
        if (cancel.isCancelled) throw const OperationCancelled();
        switch (event) {
          case ExportChunk(:final bytes):
            await output.writeFrom(bytes);
            written += bytes.length;
          case ExportProgressed():
            progress(event);
          case ExportCompleted():
            completed = event;
          case ExportStarted():
            break;
        }
      }
    } finally {
      await output.close();
    }
    if (cancel.isCancelled) throw const OperationCancelled();
    if (completed == null) {
      throw const TransferFailure(
        TransferFailureKind.server,
        'The export ended without a summary',
      );
    }
    await file.rename(destination.absolute.path);
    return ExportCompleted(rows: completed.rows, bytes: written);
  } finally {
    await staging.delete(recursive: true);
  }
}
