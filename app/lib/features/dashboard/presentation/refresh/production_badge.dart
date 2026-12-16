import 'package:material_ui/material_ui.dart';

import '../../domain/dashboard_models.dart';

class ProductionBadge extends StatelessWidget {
  const ProductionBadge({
    super.key,
    this.compact = false,
    this.minRefreshSeconds = DashboardLimits.minProductionRefreshSeconds,
  });

  final bool compact;
  final int minRefreshSeconds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final label = compact
        ? 'Production'
        : 'Production · ${minRefreshSeconds}s min';
    final tooltip =
        'Production connection: read-only queries run without prompts, '
        '10s query timeout, ${minRefreshSeconds}s minimum refresh.';

    return Semantics(
      label: label,
      child: Tooltip(
        message: tooltip,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: compact ? 2 : 4,
          ),
          decoration: BoxDecoration(
            color: cs.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_outlined,
                size: compact ? 12 : 14,
                color: cs.onErrorContainer,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: cs.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
