import 'package:material_ui/material_ui.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../domain/plan_scene.dart';

const planRowHeight = 60.0;

class PlanTree extends StatelessWidget {
  const PlanTree({
    super.key,
    required this.section,
    required this.scroll,
    required this.selected,
    required this.onSelect,
  });

  final PlanSection section;
  final ScrollController scroll;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          children: [
            const Expanded(child: Text('Operator')),
            const SizedBox(width: 105, child: Text('Rows est. / act.')),
            SizedBox(width: 76, child: Text(section.shareLabel)),
          ],
        ),
      ),
      const Divider(height: 1),
      Expanded(
        child: ListView.builder(
          controller: scroll,
          itemExtent: planRowHeight,
          itemCount: section.rows.length,
          itemBuilder: (context, index) => _NodeRow(
            row: section.rows[index],
            selected: section.rows[index].key == selected,
            onSelect: onSelect,
          ),
        ),
      ),
    ],
  );
}

class _NodeRow extends StatelessWidget {
  const _NodeRow({
    required this.row,
    required this.selected,
    required this.onSelect,
  });

  final PlanRow row;
  final bool selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final node = row.node;
    final colors = Theme.of(context).colorScheme;
    final object = [
      if (node.object.isNotEmpty) node.object,
      if (node.index.isNotEmpty) node.index,
    ].join(' · ');
    final estimated = node.hasEstimatedRows()
        ? planNumber(node.estimatedRows)
        : '–';
    final actual = node.hasActualRows() ? planNumber(node.actualRows) : '–';
    final share = node.hasTimeShare() && node.timeShare.isFinite
        ? node.timeShare.clamp(0.0, 1.0)
        : null;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? colors.secondaryContainer : null,
        child: InkWell(
          onTap: () => onSelect(row.key),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Padding(
                      padding: EdgeInsets.only(
                        left: (row.depth * 14.0).clamp(
                          0,
                          constraints.maxWidth / 3,
                        ),
                      ),
                      child: Row(
                        children: [
                          if (row.highlighted)
                            Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: Icon(
                                Icons.warning_amber,
                                size: 16,
                                color: colors.error,
                                semanticLabel: 'Has finding',
                              ),
                            ),
                          Flexible(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  node.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (object.isNotEmpty)
                                  Text(
                                    object,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 105,
                  child: Text(
                    '$estimated / $actual',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(
                  width: 76,
                  child: share == null
                      ? const Text('–')
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${planNumber(share * 100)}%'),
                            LinearProgressIndicator(
                              value: share,
                              color: row.highlighted
                                  ? colors.error
                                  : colors.primary,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PlanDetails extends StatelessWidget {
  const PlanDetails({super.key, required this.node, required this.shareLabel});

  final PlanNode node;
  final String shareLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(node.label, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final (label, value) in planDetails(node, shareLabel))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: SelectableText(value)),
            ],
          ),
        ),
    ],
  );
}
