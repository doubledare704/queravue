import 'package:flutter/foundation.dart';

enum MonitorErrorKind {
  unspecified,
  confirmationRequired,
  unsupported,
  unavailable,
  permission,
  network,
  timeout,
  canceled,
  server,
}

@immutable
class MonitorError {
  const MonitorError({
    required this.kind,
    required this.message,
    this.hint = '',
    this.operation = '',
  });

  final MonitorErrorKind kind;
  final String message;
  final String hint;
  final String operation;

  bool get isPermission => kind == MonitorErrorKind.permission;
  bool get isUnavailable => kind == MonitorErrorKind.unavailable;
  bool get isNetwork => kind == MonitorErrorKind.network;
  bool get needsConfirmation => kind == MonitorErrorKind.confirmationRequired;
  bool get showsHint => isPermission || isUnavailable;

  @override
  bool operator ==(Object other) =>
      other is MonitorError &&
      other.kind == kind &&
      other.message == message &&
      other.hint == hint &&
      other.operation == operation;

  @override
  int get hashCode => Object.hash(kind, message, hint, operation);
}

@immutable
class MonitorResult<T> {
  const MonitorResult.ok(T this.value) : error = null;
  const MonitorResult.failed(MonitorError this.error) : value = null;
  const MonitorResult.partial(T this.value, MonitorError this.error);

  final T? value;
  final MonitorError? error;

  bool get isOk => error == null;
}

@immutable
class MonitorStat {
  const MonitorStat({
    required this.key,
    required this.label,
    required this.value,
  });

  final String key;
  final String label;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is MonitorStat &&
      other.key == key &&
      other.label == label &&
      other.value == value;

  @override
  int get hashCode => Object.hash(key, label, value);
}

enum MetricUnit {
  unspecified,
  count,
  perSecond,
  bytes,
  percent,
  milliseconds,
  seconds,
}

enum MetricKind { unspecified, gauge, counter }

enum MetricGroup {
  unspecified,
  connections,
  throughput,
  cache,
  memory,
  replication,
  storage,
  locks,
  other,
}

const metricGroupOrder = <MetricGroup>[
  MetricGroup.connections,
  MetricGroup.throughput,
  MetricGroup.cache,
  MetricGroup.memory,
  MetricGroup.replication,
  MetricGroup.storage,
  MetricGroup.locks,
  MetricGroup.other,
];

MetricGroup normalizeMetricGroup(MetricGroup group) =>
    group == MetricGroup.unspecified ? MetricGroup.other : group;

String metricGroupLabel(MetricGroup group) =>
    switch (normalizeMetricGroup(group)) {
      MetricGroup.connections => 'Connections',
      MetricGroup.throughput => 'Throughput',
      MetricGroup.cache => 'Cache',
      MetricGroup.memory => 'Memory',
      MetricGroup.replication => 'Replication',
      MetricGroup.storage => 'Storage',
      MetricGroup.locks => 'Locks',
      MetricGroup.other || MetricGroup.unspecified => 'Other',
    };

@immutable
class MetricDescriptor {
  const MetricDescriptor({
    required this.key,
    required this.label,
    required this.unit,
    required this.kind,
    required this.group,
    this.description = '',
  });

  final String key;
  final String label;
  final MetricUnit unit;
  final MetricKind kind;
  final MetricGroup group;
  final String description;

  MetricGroup get effectiveGroup => normalizeMetricGroup(group);

  @override
  bool operator ==(Object other) =>
      other is MetricDescriptor &&
      other.key == key &&
      other.label == label &&
      other.unit == unit &&
      other.kind == kind &&
      other.group == group &&
      other.description == description;

  @override
  int get hashCode => Object.hash(key, label, unit, kind, group, description);
}

@immutable
class MetricSample {
  MetricSample({required this.unixMs, Map<String, double?> values = const {}})
    : values = Map.unmodifiable(values);

  final int unixMs;
  final Map<String, double?> values;
}

@immutable
class MetricBackfill {
  const MetricBackfill({
    required this.descriptors,
    required this.samples,
    required this.intervalMs,
  });

  final List<MetricDescriptor> descriptors;
  final List<MetricSample> samples;
  final int intervalMs;
}

sealed class MonitorWatchEvent {
  const MonitorWatchEvent();
}

final class WatchBackfillEvent extends MonitorWatchEvent {
  const WatchBackfillEvent(this.backfill);

  final MetricBackfill backfill;
}

final class WatchSampleEvent extends MonitorWatchEvent {
  const WatchSampleEvent(this.sample);

  final MetricSample sample;
}

final class WatchErrorEvent extends MonitorWatchEvent {
  const WatchErrorEvent(this.error);

  final MonitorError error;
}

typedef SparklinePoint = ({int unixMs, double? value});

const maxMonitorWindow = Duration(minutes: 15);

const monitorWindowChoices = <Duration>[
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
];

@immutable
class ActivityEntry {
  const ActivityEntry({
    required this.id,
    this.user = '',
    this.database = '',
    this.client = '',
    this.state = '',
    this.query = '',
    this.startedUnixMs,
    this.durationMs,
    this.wait = '',
    this.details = const [],
    this.cancellable = false,
  });

  final String id;
  final String user;
  final String database;
  final String client;
  final String state;
  final String query;
  final int? startedUnixMs;
  final double? durationMs;
  final String wait;
  final List<MonitorStat> details;
  final bool cancellable;
}

enum SlowQuerySourceKind {
  unspecified,
  statementSummary,
  profiler,
  slowlog,
  running,
}

String slowQuerySourceKindLabel(SlowQuerySourceKind kind) => switch (kind) {
  SlowQuerySourceKind.statementSummary => 'Summary',
  SlowQuerySourceKind.profiler => 'Profiler',
  SlowQuerySourceKind.slowlog => 'Slow log',
  SlowQuerySourceKind.running => 'Running',
  SlowQuerySourceKind.unspecified => 'Source',
};

@immutable
class SlowQuerySource {
  const SlowQuerySource({
    required this.kind,
    required this.name,
    required this.available,
    this.reason,
  });

  final SlowQuerySourceKind kind;
  final String name;
  final bool available;
  final MonitorError? reason;
}

enum SlowQuerySort { totalTime, meanTime, calls }

String slowQuerySortLabel(SlowQuerySort sort) => switch (sort) {
  SlowQuerySort.totalTime => 'Total time',
  SlowQuerySort.meanTime => 'Mean time',
  SlowQuerySort.calls => 'Calls',
};

@immutable
class SlowQueryEntry {
  const SlowQueryEntry({
    required this.fingerprint,
    required this.text,
    this.sample = '',
    this.calls,
    this.totalMs,
    this.meanMs,
    this.maxMs,
    this.rows,
    this.database = '',
    this.user = '',
    this.firstSeenUnixMs,
    this.lastSeenUnixMs,
    this.source = SlowQuerySourceKind.unspecified,
    this.collection = '',
    this.details = const [],
  });

  final String fingerprint;
  final String text;
  final String sample;
  final int? calls;
  final double? totalMs;
  final double? meanMs;
  final double? maxMs;
  final int? rows;
  final String database;
  final String user;
  final int? firstSeenUnixMs;
  final int? lastSeenUnixMs;
  final SlowQuerySourceKind source;
  final String collection;
  final List<MonitorStat> details;

  String get displayText => sample.isNotEmpty ? sample : text;
}

enum TopologyKind {
  unspecified,
  standalone,
  replicaSet,
  sharded,
  primaryReplica,
  redisCluster,
  sentinel,
}

String topologyKindLabel(TopologyKind kind) => switch (kind) {
  TopologyKind.standalone => 'Standalone',
  TopologyKind.replicaSet => 'Replica set',
  TopologyKind.sharded => 'Sharded cluster',
  TopologyKind.primaryReplica => 'Primary / replica',
  TopologyKind.redisCluster => 'Redis Cluster',
  TopologyKind.sentinel => 'Sentinel',
  TopologyKind.unspecified => 'Topology',
};

enum TopologyGroupKind {
  unspecified,
  replicaSet,
  shard,
  config,
  routers,
  sentinels,
}

String topologyGroupKindLabel(TopologyGroupKind kind) => switch (kind) {
  TopologyGroupKind.replicaSet => 'Replica set',
  TopologyGroupKind.shard => 'Shard',
  TopologyGroupKind.config => 'Config servers',
  TopologyGroupKind.routers => 'Routers',
  TopologyGroupKind.sentinels => 'Sentinels',
  TopologyGroupKind.unspecified => 'Group',
};

enum TopologyRole {
  unspecified,
  primary,
  secondary,
  arbiter,
  hidden,
  delayed,
  router,
  config,
  replica,
  sentinel,
}

String topologyRoleLabel(TopologyRole role) => switch (role) {
  TopologyRole.primary => 'PRIMARY',
  TopologyRole.secondary => 'SECONDARY',
  TopologyRole.arbiter => 'ARBITER',
  TopologyRole.hidden => 'HIDDEN',
  TopologyRole.delayed => 'DELAYED',
  TopologyRole.router => 'ROUTER',
  TopologyRole.config => 'CONFIG',
  TopologyRole.replica => 'REPLICA',
  TopologyRole.sentinel => 'SENTINEL',
  TopologyRole.unspecified => 'MEMBER',
};

@immutable
class TopologyMember {
  const TopologyMember({
    required this.id,
    required this.address,
    this.role = TopologyRole.unspecified,
    this.state = '',
    this.healthy = true,
    this.lagSeconds,
    this.syncSource = '',
    this.priority,
    this.votes,
    this.version = '',
    this.uptimeSeconds,
    this.isCurrent = false,
    this.details = const [],
  });

  final String id;
  final String address;
  final TopologyRole role;
  final String state;
  final bool healthy;
  final double? lagSeconds;
  final String syncSource;
  final double? priority;
  final int? votes;
  final String version;
  final int? uptimeSeconds;
  final bool isCurrent;
  final List<MonitorStat> details;
}

@immutable
class TopologyGroup {
  const TopologyGroup({
    required this.name,
    required this.kind,
    required this.members,
    this.details = const [],
  });

  final String name;
  final TopologyGroupKind kind;
  final List<TopologyMember> members;
  final List<MonitorStat> details;

  String get key => '${kind.name}:$name';
}

@immutable
class TopologyModel {
  const TopologyModel({
    required this.kind,
    required this.groups,
    this.currentMemberId = '',
    this.readPreference = '',
    this.details = const [],
  });

  final TopologyKind kind;
  final List<TopologyGroup> groups;
  final String currentMemberId;
  final String readPreference;
  final List<MonitorStat> details;
}

String formatMetricValue(double? value, MetricUnit unit) {
  if (value == null || !value.isFinite) return '—';
  return switch (unit) {
    MetricUnit.count => _formatCompactNumber(value),
    MetricUnit.perSecond => '${_formatRate(value)}/s',
    MetricUnit.bytes => _formatBytes(value),
    MetricUnit.percent => '${(value * 100).toStringAsFixed(1)}%',
    MetricUnit.milliseconds => formatDurationMs(value),
    MetricUnit.seconds => formatLagSeconds(value),
    MetricUnit.unspecified => _formatPlain(value),
  };
}

String formatDurationMs(double? ms) {
  if (ms == null || !ms.isFinite) return '—';
  if (ms < 0) return '0 ms';
  if (ms < 1) return '${ms.toStringAsFixed(2)} ms';
  if (ms < 1000) return '${ms.toStringAsFixed(ms < 10 ? 1 : 0)} ms';
  final seconds = ms / 1000.0;
  if (seconds < 60) return '${seconds.toStringAsFixed(2)} s';
  final mins = seconds ~/ 60;
  final remSeconds = (seconds % 60).round();
  return '${mins}m ${remSeconds}s';
}

String formatLagSeconds(double? seconds) {
  if (seconds == null || !seconds.isFinite) return '—';
  if (seconds <= 0) return '0.0 s';
  if (seconds < 1) return '${(seconds * 1000).round()} ms';
  if (seconds < 60) return '${seconds.toStringAsFixed(1)} s';
  final mins = seconds ~/ 60;
  final rem = (seconds % 60).round();
  return '${mins}m ${rem}s';
}

String formatUptimeSeconds(int? seconds) {
  if (seconds == null || seconds < 0) return '—';
  if (seconds < 60) return '${seconds}s';
  final days = seconds ~/ 86400;
  final hours = (seconds % 86400) ~/ 3600;
  final mins = (seconds % 3600) ~/ 60;
  if (days > 0) return '${days}d ${hours}h';
  if (hours > 0) return '${hours}h ${mins}m';
  return '${mins}m';
}

String formatCompactCount(int? count) =>
    count == null ? '—' : _formatCompactNumber(count.toDouble());

String _formatPlain(double value) {
  if ((value - value.roundToDouble()).abs() < 1e-6 && value.abs() < 1e12) {
    return '${value.round()}';
  }
  return value.toStringAsFixed(2);
}

String _formatCompactNumber(double value) {
  final abs = value.abs();
  if (abs >= 1e9) return '${(value / 1e9).toStringAsFixed(1)}B';
  if (abs >= 1e6) return '${(value / 1e6).toStringAsFixed(1)}M';
  if (abs >= 1e3) return '${(value / 1e3).toStringAsFixed(1)}k';
  if ((value - value.roundToDouble()).abs() < 1e-6) {
    return '${value.round()}';
  }
  return value.toStringAsFixed(1);
}

String _formatRate(double value) {
  final abs = value.abs();
  if (abs >= 1e6) return '${(value / 1e6).toStringAsFixed(1)}M';
  if (abs >= 1e3) return '${(value / 1e3).toStringAsFixed(1)}k';
  if (abs >= 100) return value.toStringAsFixed(0);
  if (abs >= 10) return value.toStringAsFixed(1);
  return value.toStringAsFixed(abs == 0 ? 0 : 1);
}

String _formatBytes(double bytes) {
  if (bytes < 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var value = bytes;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  if (unit == 0) return '${value.round()} B';
  return '${value.toStringAsFixed(1)} ${units[unit]}';
}
