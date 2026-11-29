import 'dart:convert';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../documents/domain/models.dart';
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
  r'''^db\s*(?:\.\s*getCollection\(\s*(["'])(.*?)\1\s*\)|\[\s*(["'])(.*?)\3\s*\]|\.\s*([A-Za-z_$][\w$]*))\s*\.\s*(find|aggregate)\s*\(''',
);
final _modifier = RegExp(r'\.\s*(sort|skip|limit|hint|batchSize|toArray)\s*\(');

ExplainTarget shellExplainTarget(String text, String database) {
  final source = text.trim();
  final match = _shellCommand.firstMatch(source);
  const invalid = FormatException(
    'Select one literal db.collection.find(...) or aggregate(...) call.',
  );
  if (match == null) throw invalid;
  final collection = (match.group(2) ?? match.group(4) ?? match.group(5))!;
  final command = match.group(6)!;
  final parser = RelaxedEjsonParser(source, start: match.end);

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
