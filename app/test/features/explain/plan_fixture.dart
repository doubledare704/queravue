import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/core_client/gen/queravue/v1/stats.pb.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/domain/plan_file.dart';

PlanFile sqlPlanFile() => PlanFile(
  target: ExplainTarget(
    sql: SqlExplainTarget(text: 'SELECT * FROM orders', database: 'shop'),
  ),
  mode: explainAnalyze,
  plan: fixturePlan(),
);

Plan fixturePlan({ExplainMode mode = explainAnalyze}) => Plan(
  mode: mode,
  raw: '{"stage":"SHARD_MERGE"}',
  rawFormat: PlanRawFormat.PLAN_RAW_FORMAT_JSON,
  planningMs: 0.3,
  executionMs: 18.4,
  warnings: ['Plan figures are per loop where indicated.'],
  root: PlanNode(
    id: 'merge',
    label: 'Shard Merge',
    operation: PlanOperation.PLAN_OPERATION_EXCHANGE,
    estimatedRows: 72,
    actualRows: 42,
    actualLoops: 1,
    timeShare: 0.16,
    children: [
      PlanNode(
        id: 'fetch',
        label: 'Fetch',
        object: 'orders',
        operation: PlanOperation.PLAN_OPERATION_LOOKUP,
        estimatedRows: 72,
        actualRows: 21,
        actualLoops: 2,
        estimatedStartupCost: 0,
        estimatedTotalCost: 9.2,
        actualTotalMs: 8,
        selfMs: 13.6,
        timeShare: 0.74,
        misestimateFactor: 0.29,
        io: 'documents examined 42',
        details: [
          StatEntry(key: 'filter', label: 'Filter', value: 'status = open'),
        ],
        children: [
          PlanNode(
            id: 'index',
            label: 'Index Scan',
            object: 'orders',
            index: 'orders_status',
            operation: PlanOperation.PLAN_OPERATION_INDEX_SCAN,
            timeShare: 0.1,
            estimatedRows: 72,
            actualRows: 21,
            actualLoops: 2,
          ),
        ],
      ),
    ],
  ),
  rejected: [PlanNode(id: 'rejected', label: 'Collection Scan')],
  shards: [
    ShardPlan(
      shard: 'east',
      root: PlanNode(id: 'east', label: 'East Scan', actualLoops: 3),
    ),
    ShardPlan(
      shard: 'west',
      root: PlanNode(id: 'west', label: 'West Scan'),
    ),
  ],
  findings: [
    PlanFinding(
      nodeId: 'fetch',
      message: 'Most time spent fetching documents.',
    ),
    PlanFinding(nodeId: 'east', message: 'Scan on the east shard.'),
  ],
);
