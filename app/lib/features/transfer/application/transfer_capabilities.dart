import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';

class TransferCapabilities {
  const TransferCapabilities(this._names);

  final Set<String> _names;

  bool get loadsTables => _names.contains('bulk_load');
  bool get loadsDocuments => _names.contains('document_load');
  bool get runsSql => _names.contains('execute');
  bool get readsDocuments => _names.contains('document_store');

  bool get canCreateTables => loadsTables && runsSql;
  bool get canImport => loadsTables || loadsDocuments;
  bool get canExport => runsSql || readsDocuments;
}

final transferCapabilitiesProvider =
    Provider.family<TransferCapabilities, String>(
      (ref, connectionId) => TransferCapabilities(
        ref.watch(connectionCapabilitiesProvider(connectionId)) ?? const {},
      ),
    );
