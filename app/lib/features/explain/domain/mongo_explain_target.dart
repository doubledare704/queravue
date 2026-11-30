import 'dart:convert';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../documents/domain/models.dart';
import '../../documents/pipeline_builder/domain/pipeline_codec.dart';
import '../../documents/pipeline_builder/domain/pipeline_stage.dart';
import '../../documents/pipeline_builder/domain/relaxed_parser.dart';

ExplainTarget mongoTarget(
  String database,
  String collection,
  String command,
  String body,
) => ExplainTarget(
  mongo: MongoExplainTarget(
    database: database,
    collection: collection,
    command: command,
    bodyJson: body,
  ),
);

ExplainTarget mongoFindTarget(
  String database,
  String collection,
  FindQuery query,
) => mongoTarget(
  database,
  collection,
  'find',
  jsonEncode({
    'filter': query.filter.trim().isEmpty
        ? <String, Object?>{}
        : _document(query.filter, 'filter'),
    if (query.projection.trim().isNotEmpty)
      'projection': _document(query.projection, 'projection'),
    if (query.sort.trim().isNotEmpty) 'sort': _document(query.sort, 'sort'),
    if (query.skip != 0) 'skip': query.skip,
    if (query.limit != 0) 'limit': query.limit,
  }),
);

Map<String, Object?> _document(String text, String name) {
  final value = jsonDecode(text);
  if (value is Map<String, Object?>) return value;
  throw FormatException('The $name must be an Extended JSON document.');
}

final _shellCommand = RegExp(
  r'''db\s*(?:\.\s*getCollection\(\s*(["'])(.*?)\1\s*\)|\[\s*(["'])(.*?)\3\s*\]|\.\s*([A-Za-z_$][\w$]*))\s*\.\s*(find|aggregate)\s*\(''',
);
final _modifier = RegExp(r'\.\s*(sort|skip|limit|hint|batchSize|toArray)\s*\(');

ExplainTarget shellExplainTarget(String text, String database) {
  final source = text.trim();
  final parser = RelaxedEjsonParser(source)..skipTrivia();
  final match = _shellCommand.matchAsPrefix(source, parser.position);
  const invalid = FormatException(
    'Select one literal db.collection.find(...) or aggregate(...) call.',
  );
  if (match == null) throw invalid;
  final collection = (match.group(2) ?? match.group(4) ?? match.group(5))!;
  final command = match.group(6)!;
  parser.position = match.end;

  bool consume(String token) {
    parser.skipTrivia();
    if (!source.startsWith(token, parser.position)) return false;
    parser.position += token.length;
    return true;
  }

  final body = <String, Object?>{};
  final closed = consume(')');
  if (command == 'find') {
    final filter = closed ? <String, Object?>{} : parser.parseValue();
    if (filter is! Map<String, Object?>) throw invalid;
    body['filter'] = filter;
    if (!closed && consume(',')) {
      final projection = parser.parseValue();
      if (projection is! Map<String, Object?>) throw invalid;
      body['projection'] = projection;
    }
  } else {
    if (closed) throw invalid;
    final argument = parser.parseValue();
    if (argument is List<Object?>) {
      body['pipeline'] = argument;
    } else {
      throw invalid;
    }
  }

  if (!closed && !consume(')')) throw invalid;
  if (command == 'find') {
    parser.skipTrivia();
    var modifier = _modifier.matchAsPrefix(source, parser.position);
    while (modifier != null) {
      parser.position = modifier.end;
      final name = modifier.group(1)!;
      if (name != 'toArray') body[name] = parser.parseValue();
      if (!consume(')')) throw invalid;
      parser.skipTrivia();
      if (name == 'toArray') break;
      modifier = _modifier.matchAsPrefix(source, parser.position);
    }
  }
  consume(';');
  parser.skipTrivia();
  if (parser.position != source.length) throw invalid;
  return mongoTarget(database, collection, command, jsonEncode(body));
}

ExplainTarget mongoPipelineExplainTarget(
  String database,
  String collection,
  List<PipelineStage> stages,
) {
  if (enabledStages(stages).any((stage) => stage.isUnparsed)) {
    throw const FormatException(
      'An enabled pipeline stage is invalid. Fix or disable it before explaining the pipeline.',
    );
  }
  return mongoTarget(
    database,
    collection,
    'aggregate',
    '{"pipeline":${pipelineToJson(stages)}}',
  );
}

final _historyDatabaseHeader = RegExp(r'^// ([^\s/\\."\$*<>:|?\x00]+)\r?\n');

ExplainTarget mongoHistoryExplainTarget(String text, String defaultDatabase) {
  final header = _historyDatabaseHeader.firstMatch(text);
  if (header != null) {
    final database = header.group(1)!;
    if (utf8.encode(database).length < 64) {
      return shellExplainTarget(text.substring(header.end), database);
    }
  }
  return shellExplainTarget(text, defaultDatabase);
}

const _profilerCommands = {
  'find',
  'aggregate',
  'count',
  'distinct',
  'update',
  'delete',
};
const _profilerEnvelopeKeys = {
  r'$db',
  'lsid',
  r'$clusterTime',
  'txnNumber',
  'comment',
  'readConcern',
  'writeConcern',
  r'$readPreference',
  'maxTimeMS',
};

ExplainTarget? mongoProfilerExplainTarget(
  String text,
  String database,
  String collection,
) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  final command = decoded.keys.where(_profilerCommands.contains).firstOrNull;
  if (command == null) return null;
  final target = decoded[command];
  final name = collection.isNotEmpty
      ? collection
      : target is String
      ? target
      : '';
  final databaseName = database.isNotEmpty
      ? database
      : decoded[r'$db'] is String
      ? decoded[r'$db'] as String
      : '';
  if (name.isEmpty || databaseName.isEmpty) return null;
  final body = {
    for (final entry in decoded.entries)
      if (entry.key != command && !_profilerEnvelopeKeys.contains(entry.key))
        entry.key: entry.value,
  };
  _flattenWriteBody(command, body);
  return mongoTarget(databaseName, name, command, jsonEncode(body));
}

void _flattenWriteBody(String command, Map<String, Object?> body) {
  final key = switch (command) {
    'update' => 'updates',
    'delete' => 'deletes',
    _ => null,
  };
  if (key == null) return;
  final entries = body.remove(key);
  if (entries is List<Object?> &&
      entries.isNotEmpty &&
      entries.first is Map<String, Object?>) {
    body.addAll(entries.first! as Map<String, Object?>);
  }
}
