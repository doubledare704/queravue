import 'dart:convert';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';

const planFileExtension = '.plan.json';
const planFileFormat = 'queravue.plan';
const planFileVersion = 1;

bool isPlanFileName(String name) => name.endsWith(planFileExtension);

String planFileNameOf(String fileName) => isPlanFileName(fileName)
    ? fileName.substring(0, fileName.length - planFileExtension.length)
    : fileName;

String withPlanFileExtension(String path) =>
    isPlanFileName(path) ? path : '$path$planFileExtension';

class PlanFileFailure implements Exception {
  const PlanFileFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class PlanFile {
  PlanFile({
    required this.target,
    required this.mode,
    required this.plan,
    this.engine,
  });

  final ExplainTarget target;
  final ExplainMode mode;
  final Plan plan;
  final String? engine;

  Map<String, Object?> toJson() => {
    'format': planFileFormat,
    'version': planFileVersion,
    'mode': mode.name,
    if (engine != null) 'engine': engine,
    'target': target.toProto3Json(),
    'plan': plan.toProto3Json(),
  };

  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(toJson())}\n';

  static PlanFile decode(String text, {String name = 'The file'}) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw PlanFileFailure('$name is not valid JSON.');
    }
    if (json is! Map<String, Object?> || json['format'] != planFileFormat) {
      throw PlanFileFailure('$name is not a Queravue plan file.');
    }
    final version = json['version'];
    if (version != planFileVersion) {
      throw PlanFileFailure(
        version is int && version > planFileVersion
            ? '$name was saved by a newer Queravue (plan file version $version).'
            : '$name has an unsupported plan file version ($version).',
      );
    }
    final modeName = json['mode'];
    final mode = ExplainMode.values
        .where((value) => value.name == modeName)
        .firstOrNull;
    if (mode == null || mode == ExplainMode.EXPLAIN_MODE_UNSPECIFIED) {
      throw PlanFileFailure('$name has an unknown explain mode.');
    }
    final targetJson = json['target'];
    final planJson = json['plan'];
    if (targetJson is! Map<String, Object?> ||
        planJson is! Map<String, Object?>) {
      throw PlanFileFailure('$name is missing its plan or explain target.');
    }
    try {
      final target = ExplainTarget()
        ..mergeFromProto3Json(targetJson, ignoreUnknownFields: true);
      final plan = Plan()
        ..mergeFromProto3Json(planJson, ignoreUnknownFields: true);
      if (!plan.hasRoot()) {
        throw PlanFileFailure('$name holds an empty plan.');
      }
      return PlanFile(
        target: target..freeze(),
        mode: mode,
        plan: plan..freeze(),
        engine: json['engine'] is String ? json['engine'] as String : null,
      );
    } on PlanFileFailure {
      rethrow;
    } catch (_) {
      throw PlanFileFailure('$name holds a malformed plan.');
    }
  }
}
