import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../core_status/core_status_controller.dart';

final syncAvailableProvider = Provider<bool>((ref) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected &&
      (status.info.capabilities.contains('sync_pg') ||
          status.info.capabilities.contains('sync_mongo'));
});
