import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/crash_reports/application/crash_report_store.dart';
import 'shared/image_cache_limits.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installCrashReporting(CrashReportStore.forEnvironment());
  limitImageCache();
  runApp(const ProviderScope(child: QueravueApp()));
}
