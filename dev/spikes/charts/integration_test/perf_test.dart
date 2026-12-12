// Profile run per variant and chart kind, for example on macOS:
//   flutter drive --profile -d macos --driver=test_driver/perf_driver.dart \
//     --target=integration_test/perf_test.dart --dart-define=VARIANT=own --dart-define=KIND=line
import 'package:charts_spike/app.dart';
import 'scenario.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _variant = String.fromEnvironment('VARIANT', defaultValue: 'own');
const _kind = String.fromEnvironment('KIND', defaultValue: 'line');
const _trace = bool.fromEnvironment('TRACE', defaultValue: true);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('charts perf: $_variant/$_kind', timeout: const Timeout(Duration(minutes: 10)), (tester) async {
    final controller = SpikeController(Variant.values.byName(_variant), ChartKind.values.byName(_kind));
    final m = await runChartScenario(tester, controller, (key, action) {
      if (!_trace) return action();
      return binding.traceAction(action, reportKey: key, streams: const ['Dart', 'Embedder', 'GC']);
    }, idleMs: 1500);
    binding.reportData = {...?binding.reportData, ...m, 'trace': _trace};
  });
}
