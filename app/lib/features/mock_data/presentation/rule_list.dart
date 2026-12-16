import 'package:material_ui/material_ui.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../domain/mock_rules.dart';

/// The columns or top-level fields of one target and how each is generated.
class MockRuleList extends StatelessWidget {
  const MockRuleList({
    super.key,
    required this.rules,
    required this.selected,
    required this.onSelect,
  });

  final List<pb.MockColumnRule> rules;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView.builder(
      itemCount: rules.length,
      itemBuilder: (context, index) {
        final rule = rules[index];
        final kind = MockRuleKind.of(rule);
        return Material(
          key: Key('mock-rule-$index'),
          color: index == selected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
              : Colors.transparent,
          child: InkWell(
            onTap: () => onSelect(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rule.columnOrPath,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  if (rule.nullRatio > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        '${(rule.nullRatio * 100).round()}% NULL',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  Text(
                    _summary(rule, kind),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

String _summary(pb.MockColumnRule rule, MockRuleKind? kind) => switch (kind) {
  MockRuleKind.faker => rule.faker.kind,
  null => 'no rule',
  _ => kind.label,
};
