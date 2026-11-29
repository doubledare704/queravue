// This is a generated file - do not edit.
//
// Generated from queravue/v1/explain.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// ExplainMode selects whether the statement runs.
class ExplainMode extends $pb.ProtobufEnum {
  /// Not set. Treated as ESTIMATE.
  static const ExplainMode EXPLAIN_MODE_UNSPECIFIED =
      ExplainMode._(0, _omitEnumNames ? '' : 'EXPLAIN_MODE_UNSPECIFIED');

  /// The planner's plan; the statement does not run.
  static const ExplainMode EXPLAIN_MODE_ESTIMATE =
      ExplainMode._(1, _omitEnumNames ? '' : 'EXPLAIN_MODE_ESTIMATE');

  /// The statement runs and the plan carries actual rows and times. Writes run
  /// in a transaction that is rolled back, and need confirmed.
  static const ExplainMode EXPLAIN_MODE_ANALYZE =
      ExplainMode._(2, _omitEnumNames ? '' : 'EXPLAIN_MODE_ANALYZE');

  static const $core.List<ExplainMode> values = <ExplainMode>[
    EXPLAIN_MODE_UNSPECIFIED,
    EXPLAIN_MODE_ESTIMATE,
    EXPLAIN_MODE_ANALYZE,
  ];

  static final $core.List<ExplainMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ExplainMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ExplainMode._(super.value, super.name);
}

/// ExplainErrorKind classifies a failed explain.
class ExplainErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_UNSPECIFIED =
      ExplainErrorKind._(
          0, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_UNSPECIFIED');

  /// Nothing ran. Repeat with confirmed=true after the user agrees; operation
  /// says what needs confirming.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED =
      ExplainErrorKind._(
          1, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED');

  /// The engine cannot explain this statement in this mode, for example
  /// ANALYZE of a write on an engine without transactional DML, or any DDL.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_UNSUPPORTED =
      ExplainErrorKind._(
          2, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_UNSUPPORTED');

  /// The statement or command is malformed.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_INVALID =
      ExplainErrorKind._(3, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_INVALID');

  /// The server rejected the explain; message carries its explanation.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_SERVER =
      ExplainErrorKind._(4, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_SERVER');

  /// The explain was cancelled.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_CANCELED =
      ExplainErrorKind._(
          5, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_CANCELED');

  /// The explain exceeded its time limit.
  static const ExplainErrorKind EXPLAIN_ERROR_KIND_TIMEOUT =
      ExplainErrorKind._(6, _omitEnumNames ? '' : 'EXPLAIN_ERROR_KIND_TIMEOUT');

  static const $core.List<ExplainErrorKind> values = <ExplainErrorKind>[
    EXPLAIN_ERROR_KIND_UNSPECIFIED,
    EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED,
    EXPLAIN_ERROR_KIND_UNSUPPORTED,
    EXPLAIN_ERROR_KIND_INVALID,
    EXPLAIN_ERROR_KIND_SERVER,
    EXPLAIN_ERROR_KIND_CANCELED,
    EXPLAIN_ERROR_KIND_TIMEOUT,
  ];

  static final $core.List<ExplainErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static ExplainErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ExplainErrorKind._(super.value, super.name);
}

/// PlanOperation is a normalised operator category shared by every engine.
class PlanOperation extends $pb.ProtobufEnum {
  /// Not set.
  static const PlanOperation PLAN_OPERATION_UNSPECIFIED =
      PlanOperation._(0, _omitEnumNames ? '' : 'PLAN_OPERATION_UNSPECIFIED');

  /// Full scan of a table or collection.
  static const PlanOperation PLAN_OPERATION_SCAN =
      PlanOperation._(1, _omitEnumNames ? '' : 'PLAN_OPERATION_SCAN');

  /// Index scan that also reads the table.
  static const PlanOperation PLAN_OPERATION_INDEX_SCAN =
      PlanOperation._(2, _omitEnumNames ? '' : 'PLAN_OPERATION_INDEX_SCAN');

  /// Index scan answered from the index alone.
  static const PlanOperation PLAN_OPERATION_INDEX_ONLY_SCAN = PlanOperation._(
      3, _omitEnumNames ? '' : 'PLAN_OPERATION_INDEX_ONLY_SCAN');

  /// Fetch of rows or documents by key, such as a Mongo FETCH or a key lookup.
  static const PlanOperation PLAN_OPERATION_LOOKUP =
      PlanOperation._(4, _omitEnumNames ? '' : 'PLAN_OPERATION_LOOKUP');

  /// Join of two inputs, including Mongo $lookup.
  static const PlanOperation PLAN_OPERATION_JOIN =
      PlanOperation._(5, _omitEnumNames ? '' : 'PLAN_OPERATION_JOIN');

  /// Sort.
  static const PlanOperation PLAN_OPERATION_SORT =
      PlanOperation._(6, _omitEnumNames ? '' : 'PLAN_OPERATION_SORT');

  /// Grouping or aggregation.
  static const PlanOperation PLAN_OPERATION_AGGREGATE =
      PlanOperation._(7, _omitEnumNames ? '' : 'PLAN_OPERATION_AGGREGATE');

  /// Filter over an input.
  static const PlanOperation PLAN_OPERATION_FILTER =
      PlanOperation._(8, _omitEnumNames ? '' : 'PLAN_OPERATION_FILTER');

  /// Limit or offset.
  static const PlanOperation PLAN_OPERATION_LIMIT =
      PlanOperation._(9, _omitEnumNames ? '' : 'PLAN_OPERATION_LIMIT');

  /// Materialisation, hashing or buffering of an input.
  static const PlanOperation PLAN_OPERATION_MATERIALIZE =
      PlanOperation._(10, _omitEnumNames ? '' : 'PLAN_OPERATION_MATERIALIZE');

  /// Union or append of inputs.
  static const PlanOperation PLAN_OPERATION_UNION =
      PlanOperation._(11, _omitEnumNames ? '' : 'PLAN_OPERATION_UNION');

  /// Data exchange between workers, nodes or shards.
  static const PlanOperation PLAN_OPERATION_EXCHANGE =
      PlanOperation._(12, _omitEnumNames ? '' : 'PLAN_OPERATION_EXCHANGE');

  /// Insert, update or delete.
  static const PlanOperation PLAN_OPERATION_WRITE =
      PlanOperation._(13, _omitEnumNames ? '' : 'PLAN_OPERATION_WRITE');

  /// Anything else; label carries the engine's name.
  static const PlanOperation PLAN_OPERATION_OTHER =
      PlanOperation._(14, _omitEnumNames ? '' : 'PLAN_OPERATION_OTHER');

  static const $core.List<PlanOperation> values = <PlanOperation>[
    PLAN_OPERATION_UNSPECIFIED,
    PLAN_OPERATION_SCAN,
    PLAN_OPERATION_INDEX_SCAN,
    PLAN_OPERATION_INDEX_ONLY_SCAN,
    PLAN_OPERATION_LOOKUP,
    PLAN_OPERATION_JOIN,
    PLAN_OPERATION_SORT,
    PLAN_OPERATION_AGGREGATE,
    PLAN_OPERATION_FILTER,
    PLAN_OPERATION_LIMIT,
    PLAN_OPERATION_MATERIALIZE,
    PLAN_OPERATION_UNION,
    PLAN_OPERATION_EXCHANGE,
    PLAN_OPERATION_WRITE,
    PLAN_OPERATION_OTHER,
  ];

  static final $core.List<PlanOperation?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 14);
  static PlanOperation? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PlanOperation._(super.value, super.name);
}

/// PlanFindingKind is a hint core derives from a plan.
class PlanFindingKind extends $pb.ProtobufEnum {
  /// Not set.
  static const PlanFindingKind PLAN_FINDING_KIND_UNSPECIFIED =
      PlanFindingKind._(
          0, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_UNSPECIFIED');

  /// The node with the largest self time, or the largest cost when estimated.
  static const PlanFindingKind PLAN_FINDING_KIND_HOTTEST_NODE =
      PlanFindingKind._(
          1, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_HOTTEST_NODE');

  /// A full scan over a table or collection estimated at more than 10,000 rows.
  static const PlanFindingKind PLAN_FINDING_KIND_FULL_SCAN_LARGE =
      PlanFindingKind._(
          2, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_FULL_SCAN_LARGE');

  /// Actual rows differ from estimated rows by a factor of at least 10.
  static const PlanFindingKind PLAN_FINDING_KIND_MISESTIMATE =
      PlanFindingKind._(
          3, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_MISESTIMATE');

  /// A sort spilled to disk or sorted many rows in memory.
  static const PlanFindingKind PLAN_FINDING_KIND_SORT_SPILL = PlanFindingKind._(
      4, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_SORT_SPILL');

  /// A scan filters on columns that no index of the table leads with.
  static const PlanFindingKind PLAN_FINDING_KIND_NO_INDEX_FOR_FILTER =
      PlanFindingKind._(
          5, _omitEnumNames ? '' : 'PLAN_FINDING_KIND_NO_INDEX_FOR_FILTER');

  static const $core.List<PlanFindingKind> values = <PlanFindingKind>[
    PLAN_FINDING_KIND_UNSPECIFIED,
    PLAN_FINDING_KIND_HOTTEST_NODE,
    PLAN_FINDING_KIND_FULL_SCAN_LARGE,
    PLAN_FINDING_KIND_MISESTIMATE,
    PLAN_FINDING_KIND_SORT_SPILL,
    PLAN_FINDING_KIND_NO_INDEX_FOR_FILTER,
  ];

  static final $core.List<PlanFindingKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static PlanFindingKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PlanFindingKind._(super.value, super.name);
}

/// PlanRawFormat is the format of the native plan text.
class PlanRawFormat extends $pb.ProtobufEnum {
  /// Not set.
  static const PlanRawFormat PLAN_RAW_FORMAT_UNSPECIFIED =
      PlanRawFormat._(0, _omitEnumNames ? '' : 'PLAN_RAW_FORMAT_UNSPECIFIED');

  /// Plain text.
  static const PlanRawFormat PLAN_RAW_FORMAT_TEXT =
      PlanRawFormat._(1, _omitEnumNames ? '' : 'PLAN_RAW_FORMAT_TEXT');

  /// JSON or Extended JSON.
  static const PlanRawFormat PLAN_RAW_FORMAT_JSON =
      PlanRawFormat._(2, _omitEnumNames ? '' : 'PLAN_RAW_FORMAT_JSON');

  /// XML, such as SQL Server showplan.
  static const PlanRawFormat PLAN_RAW_FORMAT_XML =
      PlanRawFormat._(3, _omitEnumNames ? '' : 'PLAN_RAW_FORMAT_XML');

  static const $core.List<PlanRawFormat> values = <PlanRawFormat>[
    PLAN_RAW_FORMAT_UNSPECIFIED,
    PLAN_RAW_FORMAT_TEXT,
    PLAN_RAW_FORMAT_JSON,
    PLAN_RAW_FORMAT_XML,
  ];

  static final $core.List<PlanRawFormat?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static PlanRawFormat? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PlanRawFormat._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
