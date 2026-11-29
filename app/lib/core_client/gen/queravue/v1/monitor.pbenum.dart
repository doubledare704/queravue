// This is a generated file - do not edit.
//
// Generated from queravue/v1/monitor.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// MonitorErrorKind classifies a monitoring failure.
class MonitorErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const MonitorErrorKind MONITOR_ERROR_KIND_UNSPECIFIED =
      MonitorErrorKind._(
          0, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_UNSPECIFIED');

  /// Nothing changed. Repeat with confirmed=true after the user agrees;
  /// operation says what needs confirming.
  static const MonitorErrorKind MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED =
      MonitorErrorKind._(
          1, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED');

  /// The engine or server version cannot answer this call.
  static const MonitorErrorKind MONITOR_ERROR_KIND_UNSUPPORTED =
      MonitorErrorKind._(
          2, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_UNSUPPORTED');

  /// The source exists but is off, for example pg_stat_statements not loaded
  /// or the Mongo profiler at level 0. hint says how to turn it on.
  static const MonitorErrorKind MONITOR_ERROR_KIND_UNAVAILABLE =
      MonitorErrorKind._(
          3, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_UNAVAILABLE');

  /// The user lacks a grant; hint names it, for example pg_read_all_stats or
  /// clusterMonitor.
  static const MonitorErrorKind MONITOR_ERROR_KIND_PERMISSION =
      MonitorErrorKind._(
          4, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_PERMISSION');

  /// Server unreachable, or the connection or tunnel was lost.
  static const MonitorErrorKind MONITOR_ERROR_KIND_NETWORK =
      MonitorErrorKind._(5, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_NETWORK');

  /// The call exceeded its time limit.
  static const MonitorErrorKind MONITOR_ERROR_KIND_TIMEOUT =
      MonitorErrorKind._(6, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_TIMEOUT');

  /// The call was cancelled.
  static const MonitorErrorKind MONITOR_ERROR_KIND_CANCELED =
      MonitorErrorKind._(
          7, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_CANCELED');

  /// The server rejected the call; message carries its explanation.
  static const MonitorErrorKind MONITOR_ERROR_KIND_SERVER =
      MonitorErrorKind._(8, _omitEnumNames ? '' : 'MONITOR_ERROR_KIND_SERVER');

  static const $core.List<MonitorErrorKind> values = <MonitorErrorKind>[
    MONITOR_ERROR_KIND_UNSPECIFIED,
    MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED,
    MONITOR_ERROR_KIND_UNSUPPORTED,
    MONITOR_ERROR_KIND_UNAVAILABLE,
    MONITOR_ERROR_KIND_PERMISSION,
    MONITOR_ERROR_KIND_NETWORK,
    MONITOR_ERROR_KIND_TIMEOUT,
    MONITOR_ERROR_KIND_CANCELED,
    MONITOR_ERROR_KIND_SERVER,
  ];

  static final $core.List<MonitorErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static MonitorErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MonitorErrorKind._(super.value, super.name);
}

/// MetricUnit says how to format a value.
class MetricUnit extends $pb.ProtobufEnum {
  /// Not set. Shown as a plain number.
  static const MetricUnit METRIC_UNIT_UNSPECIFIED =
      MetricUnit._(0, _omitEnumNames ? '' : 'METRIC_UNIT_UNSPECIFIED');

  /// A count.
  static const MetricUnit METRIC_UNIT_COUNT =
      MetricUnit._(1, _omitEnumNames ? '' : 'METRIC_UNIT_COUNT');

  /// Events per second.
  static const MetricUnit METRIC_UNIT_PER_SECOND =
      MetricUnit._(2, _omitEnumNames ? '' : 'METRIC_UNIT_PER_SECOND');

  /// Bytes.
  static const MetricUnit METRIC_UNIT_BYTES =
      MetricUnit._(3, _omitEnumNames ? '' : 'METRIC_UNIT_BYTES');

  /// A ratio from 0 to 1, shown as a percentage.
  static const MetricUnit METRIC_UNIT_PERCENT =
      MetricUnit._(4, _omitEnumNames ? '' : 'METRIC_UNIT_PERCENT');

  /// Milliseconds.
  static const MetricUnit METRIC_UNIT_MILLISECONDS =
      MetricUnit._(5, _omitEnumNames ? '' : 'METRIC_UNIT_MILLISECONDS');

  /// Seconds.
  static const MetricUnit METRIC_UNIT_SECONDS =
      MetricUnit._(6, _omitEnumNames ? '' : 'METRIC_UNIT_SECONDS');

  static const $core.List<MetricUnit> values = <MetricUnit>[
    METRIC_UNIT_UNSPECIFIED,
    METRIC_UNIT_COUNT,
    METRIC_UNIT_PER_SECOND,
    METRIC_UNIT_BYTES,
    METRIC_UNIT_PERCENT,
    METRIC_UNIT_MILLISECONDS,
    METRIC_UNIT_SECONDS,
  ];

  static final $core.List<MetricUnit?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static MetricUnit? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MetricUnit._(super.value, super.name);
}

/// MetricKind says how the server reports a metric.
class MetricKind extends $pb.ProtobufEnum {
  /// Not set. Treated as GAUGE.
  static const MetricKind METRIC_KIND_UNSPECIFIED =
      MetricKind._(0, _omitEnumNames ? '' : 'METRIC_KIND_UNSPECIFIED');

  /// A current value.
  static const MetricKind METRIC_KIND_GAUGE =
      MetricKind._(1, _omitEnumNames ? '' : 'METRIC_KIND_GAUGE');

  /// A monotonically growing counter; samples carry the rate over the last
  /// interval, computed by core.
  static const MetricKind METRIC_KIND_COUNTER =
      MetricKind._(2, _omitEnumNames ? '' : 'METRIC_KIND_COUNTER');

  static const $core.List<MetricKind> values = <MetricKind>[
    METRIC_KIND_UNSPECIFIED,
    METRIC_KIND_GAUGE,
    METRIC_KIND_COUNTER,
  ];

  static final $core.List<MetricKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MetricKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MetricKind._(super.value, super.name);
}

/// MetricGroup places a metric on the dashboard.
class MetricGroup extends $pb.ProtobufEnum {
  /// Not set. Shown under OTHER.
  static const MetricGroup METRIC_GROUP_UNSPECIFIED =
      MetricGroup._(0, _omitEnumNames ? '' : 'METRIC_GROUP_UNSPECIFIED');

  /// Connections and sessions.
  static const MetricGroup METRIC_GROUP_CONNECTIONS =
      MetricGroup._(1, _omitEnumNames ? '' : 'METRIC_GROUP_CONNECTIONS');

  /// Queries, operations and transactions.
  static const MetricGroup METRIC_GROUP_THROUGHPUT =
      MetricGroup._(2, _omitEnumNames ? '' : 'METRIC_GROUP_THROUGHPUT');

  /// Buffer and cache efficiency.
  static const MetricGroup METRIC_GROUP_CACHE =
      MetricGroup._(3, _omitEnumNames ? '' : 'METRIC_GROUP_CACHE');

  /// Memory use.
  static const MetricGroup METRIC_GROUP_MEMORY =
      MetricGroup._(4, _omitEnumNames ? '' : 'METRIC_GROUP_MEMORY');

  /// Replication state and lag.
  static const MetricGroup METRIC_GROUP_REPLICATION =
      MetricGroup._(5, _omitEnumNames ? '' : 'METRIC_GROUP_REPLICATION');

  /// Disk and storage.
  static const MetricGroup METRIC_GROUP_STORAGE =
      MetricGroup._(6, _omitEnumNames ? '' : 'METRIC_GROUP_STORAGE');

  /// Locks and waits.
  static const MetricGroup METRIC_GROUP_LOCKS =
      MetricGroup._(7, _omitEnumNames ? '' : 'METRIC_GROUP_LOCKS');

  /// Anything else.
  static const MetricGroup METRIC_GROUP_OTHER =
      MetricGroup._(8, _omitEnumNames ? '' : 'METRIC_GROUP_OTHER');

  static const $core.List<MetricGroup> values = <MetricGroup>[
    METRIC_GROUP_UNSPECIFIED,
    METRIC_GROUP_CONNECTIONS,
    METRIC_GROUP_THROUGHPUT,
    METRIC_GROUP_CACHE,
    METRIC_GROUP_MEMORY,
    METRIC_GROUP_REPLICATION,
    METRIC_GROUP_STORAGE,
    METRIC_GROUP_LOCKS,
    METRIC_GROUP_OTHER,
  ];

  static final $core.List<MetricGroup?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static MetricGroup? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MetricGroup._(super.value, super.name);
}

/// SlowQuerySourceKind names where slow queries come from.
class SlowQuerySourceKind extends $pb.ProtobufEnum {
  /// Not set.
  static const SlowQuerySourceKind SLOW_QUERY_SOURCE_KIND_UNSPECIFIED =
      SlowQuerySourceKind._(
          0, _omitEnumNames ? '' : 'SLOW_QUERY_SOURCE_KIND_UNSPECIFIED');

  /// Aggregated statement statistics, such as pg_stat_statements or the
  /// performance_schema digest summary.
  static const SlowQuerySourceKind SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY =
      SlowQuerySourceKind._(
          1, _omitEnumNames ? '' : 'SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY');

  /// A profiler of individual slow operations, such as Mongo system.profile.
  static const SlowQuerySourceKind SLOW_QUERY_SOURCE_KIND_PROFILER =
      SlowQuerySourceKind._(
          2, _omitEnumNames ? '' : 'SLOW_QUERY_SOURCE_KIND_PROFILER');

  /// A server slow log, such as Redis SLOWLOG.
  static const SlowQuerySourceKind SLOW_QUERY_SOURCE_KIND_SLOWLOG =
      SlowQuerySourceKind._(
          3, _omitEnumNames ? '' : 'SLOW_QUERY_SOURCE_KIND_SLOWLOG');

  /// Statements running now for longer than a threshold.
  static const SlowQuerySourceKind SLOW_QUERY_SOURCE_KIND_RUNNING =
      SlowQuerySourceKind._(
          4, _omitEnumNames ? '' : 'SLOW_QUERY_SOURCE_KIND_RUNNING');

  static const $core.List<SlowQuerySourceKind> values = <SlowQuerySourceKind>[
    SLOW_QUERY_SOURCE_KIND_UNSPECIFIED,
    SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY,
    SLOW_QUERY_SOURCE_KIND_PROFILER,
    SLOW_QUERY_SOURCE_KIND_SLOWLOG,
    SLOW_QUERY_SOURCE_KIND_RUNNING,
  ];

  static final $core.List<SlowQuerySourceKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static SlowQuerySourceKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SlowQuerySourceKind._(super.value, super.name);
}

/// SlowQuerySort orders slow queries.
class SlowQuerySort extends $pb.ProtobufEnum {
  /// Not set. Treated as TOTAL_TIME.
  static const SlowQuerySort SLOW_QUERY_SORT_UNSPECIFIED =
      SlowQuerySort._(0, _omitEnumNames ? '' : 'SLOW_QUERY_SORT_UNSPECIFIED');

  /// Total time over all calls, descending.
  static const SlowQuerySort SLOW_QUERY_SORT_TOTAL_TIME =
      SlowQuerySort._(1, _omitEnumNames ? '' : 'SLOW_QUERY_SORT_TOTAL_TIME');

  /// Mean time per call, descending.
  static const SlowQuerySort SLOW_QUERY_SORT_MEAN_TIME =
      SlowQuerySort._(2, _omitEnumNames ? '' : 'SLOW_QUERY_SORT_MEAN_TIME');

  /// Number of calls, descending.
  static const SlowQuerySort SLOW_QUERY_SORT_CALLS =
      SlowQuerySort._(3, _omitEnumNames ? '' : 'SLOW_QUERY_SORT_CALLS');

  static const $core.List<SlowQuerySort> values = <SlowQuerySort>[
    SLOW_QUERY_SORT_UNSPECIFIED,
    SLOW_QUERY_SORT_TOTAL_TIME,
    SLOW_QUERY_SORT_MEAN_TIME,
    SLOW_QUERY_SORT_CALLS,
  ];

  static final $core.List<SlowQuerySort?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static SlowQuerySort? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SlowQuerySort._(super.value, super.name);
}

/// TopologyKind is the shape of a deployment.
class TopologyKind extends $pb.ProtobufEnum {
  /// Not set.
  static const TopologyKind TOPOLOGY_KIND_UNSPECIFIED =
      TopologyKind._(0, _omitEnumNames ? '' : 'TOPOLOGY_KIND_UNSPECIFIED');

  /// A single server.
  static const TopologyKind TOPOLOGY_KIND_STANDALONE =
      TopologyKind._(1, _omitEnumNames ? '' : 'TOPOLOGY_KIND_STANDALONE');

  /// A Mongo replica set.
  static const TopologyKind TOPOLOGY_KIND_REPLICA_SET =
      TopologyKind._(2, _omitEnumNames ? '' : 'TOPOLOGY_KIND_REPLICA_SET');

  /// A sharded Mongo cluster.
  static const TopologyKind TOPOLOGY_KIND_SHARDED =
      TopologyKind._(3, _omitEnumNames ? '' : 'TOPOLOGY_KIND_SHARDED');

  /// A primary with streaming replicas (Postgres, MySQL, Redis replication).
  static const TopologyKind TOPOLOGY_KIND_PRIMARY_REPLICA =
      TopologyKind._(4, _omitEnumNames ? '' : 'TOPOLOGY_KIND_PRIMARY_REPLICA');

  /// A Redis Cluster.
  static const TopologyKind TOPOLOGY_KIND_REDIS_CLUSTER =
      TopologyKind._(5, _omitEnumNames ? '' : 'TOPOLOGY_KIND_REDIS_CLUSTER');

  /// Redis behind Sentinel.
  static const TopologyKind TOPOLOGY_KIND_SENTINEL =
      TopologyKind._(6, _omitEnumNames ? '' : 'TOPOLOGY_KIND_SENTINEL');

  static const $core.List<TopologyKind> values = <TopologyKind>[
    TOPOLOGY_KIND_UNSPECIFIED,
    TOPOLOGY_KIND_STANDALONE,
    TOPOLOGY_KIND_REPLICA_SET,
    TOPOLOGY_KIND_SHARDED,
    TOPOLOGY_KIND_PRIMARY_REPLICA,
    TOPOLOGY_KIND_REDIS_CLUSTER,
    TOPOLOGY_KIND_SENTINEL,
  ];

  static final $core.List<TopologyKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static TopologyKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TopologyKind._(super.value, super.name);
}

/// TopologyGroupKind is what a group of members is.
class TopologyGroupKind extends $pb.ProtobufEnum {
  /// Not set.
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_UNSPECIFIED =
      TopologyGroupKind._(
          0, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_UNSPECIFIED');

  /// A replica set or a primary with its replicas.
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_REPLICA_SET =
      TopologyGroupKind._(
          1, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_REPLICA_SET');

  /// One shard of a sharded cluster or a Redis Cluster.
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_SHARD =
      TopologyGroupKind._(2, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_SHARD');

  /// Config servers of a sharded cluster.
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_CONFIG =
      TopologyGroupKind._(
          3, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_CONFIG');

  /// Query routers (mongos).
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_ROUTERS =
      TopologyGroupKind._(
          4, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_ROUTERS');

  /// Sentinels.
  static const TopologyGroupKind TOPOLOGY_GROUP_KIND_SENTINELS =
      TopologyGroupKind._(
          5, _omitEnumNames ? '' : 'TOPOLOGY_GROUP_KIND_SENTINELS');

  static const $core.List<TopologyGroupKind> values = <TopologyGroupKind>[
    TOPOLOGY_GROUP_KIND_UNSPECIFIED,
    TOPOLOGY_GROUP_KIND_REPLICA_SET,
    TOPOLOGY_GROUP_KIND_SHARD,
    TOPOLOGY_GROUP_KIND_CONFIG,
    TOPOLOGY_GROUP_KIND_ROUTERS,
    TOPOLOGY_GROUP_KIND_SENTINELS,
  ];

  static final $core.List<TopologyGroupKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static TopologyGroupKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TopologyGroupKind._(super.value, super.name);
}

/// TopologyRole is a member's role.
class TopologyRole extends $pb.ProtobufEnum {
  /// Not set or unknown.
  static const TopologyRole TOPOLOGY_ROLE_UNSPECIFIED =
      TopologyRole._(0, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_UNSPECIFIED');

  /// Accepts writes: a Mongo primary, a Postgres or MySQL primary, a Redis
  /// master.
  static const TopologyRole TOPOLOGY_ROLE_PRIMARY =
      TopologyRole._(1, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_PRIMARY');

  /// A Mongo secondary.
  static const TopologyRole TOPOLOGY_ROLE_SECONDARY =
      TopologyRole._(2, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_SECONDARY');

  /// A Mongo arbiter.
  static const TopologyRole TOPOLOGY_ROLE_ARBITER =
      TopologyRole._(3, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_ARBITER');

  /// A hidden Mongo member.
  static const TopologyRole TOPOLOGY_ROLE_HIDDEN =
      TopologyRole._(4, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_HIDDEN');

  /// A delayed Mongo member.
  static const TopologyRole TOPOLOGY_ROLE_DELAYED =
      TopologyRole._(5, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_DELAYED');

  /// A query router (mongos).
  static const TopologyRole TOPOLOGY_ROLE_ROUTER =
      TopologyRole._(6, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_ROUTER');

  /// A config server.
  static const TopologyRole TOPOLOGY_ROLE_CONFIG =
      TopologyRole._(7, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_CONFIG');

  /// A streaming replica (Postgres, MySQL, Redis).
  static const TopologyRole TOPOLOGY_ROLE_REPLICA =
      TopologyRole._(8, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_REPLICA');

  /// A Redis Sentinel.
  static const TopologyRole TOPOLOGY_ROLE_SENTINEL =
      TopologyRole._(9, _omitEnumNames ? '' : 'TOPOLOGY_ROLE_SENTINEL');

  static const $core.List<TopologyRole> values = <TopologyRole>[
    TOPOLOGY_ROLE_UNSPECIFIED,
    TOPOLOGY_ROLE_PRIMARY,
    TOPOLOGY_ROLE_SECONDARY,
    TOPOLOGY_ROLE_ARBITER,
    TOPOLOGY_ROLE_HIDDEN,
    TOPOLOGY_ROLE_DELAYED,
    TOPOLOGY_ROLE_ROUTER,
    TOPOLOGY_ROLE_CONFIG,
    TOPOLOGY_ROLE_REPLICA,
    TOPOLOGY_ROLE_SENTINEL,
  ];

  static final $core.List<TopologyRole?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 9);
  static TopologyRole? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TopologyRole._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
