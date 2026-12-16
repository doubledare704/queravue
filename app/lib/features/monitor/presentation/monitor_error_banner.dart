import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../domain/monitor_models.dart';

class MonitorErrorBanner extends StatelessWidget {
  const MonitorErrorBanner({
    super.key,
    required this.error,
    this.title,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final MonitorError error;
  final String? title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isWarning = error.isPermission || error.isUnavailable;
    final bg = isWarning
        ? cs.tertiaryContainer.withValues(alpha: 0.45)
        : cs.errorContainer.withValues(alpha: 0.65);
    final fg = isWarning ? cs.onTertiaryContainer : cs.onErrorContainer;
    final icon = switch (error.kind) {
      MonitorErrorKind.permission => Icons.lock_outline,
      MonitorErrorKind.unavailable => Icons.power_off_outlined,
      MonitorErrorKind.network => Icons.wifi_off_outlined,
      _ => Icons.warning_amber_rounded,
    };
    final showHint = error.showsHint && error.hint.isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: fg),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title != null && title!.isNotEmpty)
                  Text(
                    title!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                Text(
                  error.message.isNotEmpty ? error.message : error.kind.name,
                  style: theme.textTheme.bodySmall?.copyWith(color: fg),
                ),
                if (showHint) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surface.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: SelectableText(
                            error.hint,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy hint',
                        icon: const Icon(Icons.copy_outlined, size: 14),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: error.hint));
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          if (onDismiss != null)
            IconButton(
              tooltip: 'Dismiss',
              icon: const Icon(Icons.close, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
