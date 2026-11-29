import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';

class MockDataSupport {
  const MockDataSupport({
    this.tables = false,
    this.collections = false,
    this.schemaGraph = false,
  });

  final bool tables;
  final bool collections;
  final bool schemaGraph;

  bool get any => tables || collections;
}

final mockDataSupportProvider = Provider.family<MockDataSupport, String>((
  ref,
  connectionId,
) {
  final capabilities = ref.watch(connectionCapabilitiesProvider(connectionId));
  if (capabilities == null) return const MockDataSupport();
  return MockDataSupport(
    tables:
        capabilities.contains('bulk_load') &&
        capabilities.contains('schema_inspector'),
    collections: capabilities.contains('document_load'),
    schemaGraph: capabilities.contains('schema_graph'),
  );
});
