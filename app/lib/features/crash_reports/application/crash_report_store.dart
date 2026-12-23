import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../agent/application/agent_log_reveal.dart';
import 'crash_report_text.dart';
import '../../../shared/app_version.dart';

const _filePrefix = 'crash-';
const _fileSuffix = '.txt';
const _seenMarkerName = 'crash-reports.seen';

class CrashReportStore {
  CrashReportStore(this.directory);

  factory CrashReportStore.forEnvironment() => CrashReportStore(
    Directory(
      defaultAgentLogDir(
        operatingSystem: Platform.operatingSystem,
        environment: Platform.environment,
      ),
    ),
  );

  final Directory directory;

  File get _seenMarker => File('${directory.path}/$_seenMarkerName');

  void write(String report, {DateTime? now}) {
    final stamp = (now ?? DateTime.now())
        .toUtc()
        .toIso8601String()
        .replaceAll(RegExp(r'[-:]'), '')
        .replaceAll('.', '');
    directory.createSync(recursive: true);
    final target = File(
      '${directory.path}/${_filePrefix}app-$stamp$_fileSuffix',
    );
    final temp = File('${target.path}.tmp')..writeAsStringSync(report);
    temp.renameSync(target.path);
  }

  List<File> unseen() {
    if (!directory.existsSync()) return const [];
    final seenAt = _seenMarker.existsSync()
        ? _seenMarker.lastModifiedSync()
        : DateTime.fromMillisecondsSinceEpoch(0);
    final files = directory.listSync().whereType<File>().where((f) {
      final name = f.uri.pathSegments.last;
      return name.startsWith(_filePrefix) &&
          name.endsWith(_fileSuffix) &&
          f.lastModifiedSync().isAfter(seenAt);
    }).toList()..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  void markSeen() {
    directory.createSync(recursive: true);
    _seenMarker.writeAsStringSync(DateTime.now().toIso8601String());
  }

  String joined(List<File> files) =>
      files.map((f) => f.readAsStringSync()).join('\n---\n');
}

/// Reports uncaught Dart errors to a local file. Nothing leaves the machine.
void installCrashReporting(CrashReportStore store) {
  void report(String source, Object error, StackTrace? stack) {
    try {
      store.write(
        buildCrashReport(
          source: source,
          error: error,
          stack: stack,
          now: DateTime.now(),
          appVersion: appVersion,
          operatingSystem:
              '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
        ),
      );
    } on Object {
      return;
    }
  }

  final previousFlutterHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    report('FlutterError.onError', details.exception, details.stack);
    (previousFlutterHandler ?? FlutterError.presentError)(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    report('PlatformDispatcher.onError', error, stack);
    return true;
  };
}

final crashReportStoreProvider = Provider<CrashReportStore>(
  (ref) => CrashReportStore.forEnvironment(),
);

final unseenCrashReportsProvider = Provider<List<File>>(
  (ref) => ref.read(crashReportStoreProvider).unseen(),
);
