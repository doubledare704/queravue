import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../core_status/core_status_controller.dart';

final compareSchemaAvailableProvider = Provider<bool>(
  (ref) => _hello(ref, 'compare_schema'),
);

final compareDataAvailableProvider = Provider<bool>(
  (ref) => _hello(ref, 'compare_data'),
);

final compareAvailableProvider = Provider<bool>(
  (ref) =>
      ref.watch(compareSchemaAvailableProvider) ||
      ref.watch(compareDataAvailableProvider),
);

bool _hello(Ref ref, String name) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected && status.info.capabilities.contains(name);
}
