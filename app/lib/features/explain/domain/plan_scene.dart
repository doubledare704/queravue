import 'package:flutter/painting.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../diagram/domain/diagram_layout.dart';
import '../../diagram/domain/diagram_models.dart';

final _trailingFractionZeros = RegExp(r'\.?0+$');

String planNumber(double value) {
  final formatted = value.toStringAsFixed(3);
  return formatted.contains('e')
      ? formatted
      : formatted.replaceFirst(_trailingFractionZeros, '');
}

typedef PlanRow = ({String key, int depth, PlanNode node, bool highlighted});

class PlanScene {
  PlanScene(this.plan)
    : sections = [
        PlanSection('Winning plan', plan.root, plan.findings),
        for (final (index, root) in plan.rejected.indexed)
          PlanSection('Rejected ${index + 1}', root, plan.findings),
        for (final shard in plan.shards)
          PlanSection('Shard ${shard.shard}', shard.root, plan.findings),
      ];

  final Plan plan;
  final List<PlanSection> sections;

  late final _nodeLocations = <String, (int, String)>{
    for (final (index, section) in sections.indexed)
      for (final row in section.rows) row.node.id: (index, row.key),
  };

  (int, String)? locate(PlanFinding finding) => _nodeLocations[finding.nodeId];
}

class PlanSection {
  PlanSection(this.title, PlanNode root, Iterable<PlanFinding> findings) {
    final marked = findings.map((finding) => finding.nodeId).toSet();
    var nextLeaf = 0.0;
    double visit(PlanNode node, String key, int depth) {
      final row = (
        key: key,
        depth: depth,
        node: node,
        highlighted: marked.contains(node.id),
      );
      rows.add(row);
      final card = DiagramTable(
        name: key,
        label: node.label,
        highlighted: row.highlighted,
        columns: [
          if (node.object.isNotEmpty)
            DiagramColumn(name: node.object, nullable: false),
          if (node.index.isNotEmpty)
            DiagramColumn(name: node.index, typeName: 'index', nullable: false),
        ],
        relations: [
          for (var child = 0; child < node.children.length; child++)
            DiagramRelation(columns: const [], referencedTable: '$key.$child'),
        ],
      );
      _cards.add(card);
      final children = [
        for (final (index, child) in node.children.indexed)
          visit(child, '$key.$index', depth + 1),
      ];
      final center = children.isEmpty
          ? nextLeaf++
          : (children.first + children.last) / 2;
      final height = tableHeaderHeight + card.columns.length * tableRowHeight;
      rects[key] = Rect.fromLTWH(
        depth * 250.0,
        center * 104 - height / 2,
        198,
        height,
      );
      return center;
    }

    visit(root, 'root', 0);
  }

  final String title;
  final rows = <PlanRow>[];
  final _cards = <DiagramTable>[];
  final rects = <String, Rect>{};
  late final graph = SchemaGraph(List.unmodifiable(_cards));
  late final shareLabel = rows.any((row) => row.node.hasActualTotalMs())
      ? 'Time share'
      : 'Cost share';
}

List<(String, String)> planDetails(PlanNode node, String shareLabel) => [
  (
    'Operation',
    node.operation.name
        .replaceFirst('PLAN_OPERATION_', '')
        .replaceAll('_', ' ')
        .toLowerCase(),
  ),
  if (node.object.isNotEmpty) ('Object', node.object),
  if (node.index.isNotEmpty) ('Index', node.index),
  if (node.hasEstimatedRows())
    ('Estimated rows', planNumber(node.estimatedRows)),
  if (node.hasEstimatedStartupCost())
    ('Estimated startup cost', planNumber(node.estimatedStartupCost)),
  if (node.hasEstimatedTotalCost())
    ('Estimated total cost', planNumber(node.estimatedTotalCost)),
  if (node.hasActualRows())
    ('Actual rows per loop', planNumber(node.actualRows)),
  if (node.hasActualLoops()) ('Loops', planNumber(node.actualLoops)),
  if (node.hasActualTotalMs())
    ('Total time per loop', '${planNumber(node.actualTotalMs)} ms'),
  if (node.hasSelfMs()) ('Self time', '${planNumber(node.selfMs)} ms'),
  if (node.hasTimeShare()) (shareLabel, '${planNumber(node.timeShare * 100)}%'),
  if (node.hasMisestimateFactor())
    ('Misestimate factor', '${planNumber(node.misestimateFactor)}×'),
  if (node.io.isNotEmpty) ('I/O', node.io),
  for (final detail in node.details)
    (detail.label.isEmpty ? detail.key : detail.label, detail.value),
];
