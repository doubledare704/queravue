import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'crash_report_store.dart';

typedef OpenExternal = Future<void> Function(String pathOrUrl);

final openExternalProvider = Provider<OpenExternal>(
  (ref) => (target) async {
    final (command, args) = switch (Platform.operatingSystem) {
      'macos' => ('open', [target]),
      'windows' => ('rundll32.exe', ['url.dll,FileProtocolHandler', target]),
      _ => ('xdg-open', [target]),
    };
    await Process.run(command, args);
  },
);

final openCrashReportsFolderProvider = Provider<Future<void> Function()>(
  (ref) => () async {
    final folder = ref.read(crashReportStoreProvider).directory;
    folder.createSync(recursive: true);
    await ref.read(openExternalProvider)(folder.path);
  },
);
