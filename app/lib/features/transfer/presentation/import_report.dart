import 'package:material_ui/material_ui.dart';

import '../domain/transfer_models.dart';
import 'transfer_widgets.dart';

class ImportReport extends StatelessWidget {
  const ImportReport({
    super.key,
    required this.committed,
    required this.cancelled,
    this.summary,
    this.failure,
  });

  final int committed;
  final bool cancelled;
  final ImportSummary? summary;
  final TransferFailure? failure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final skipped = summary?.rowsSkipped ?? 0;
    final errors = summary?.rowErrors ?? const <ImportRowError>[];
    final ddl = summary?.ddl ?? '';
    final failed = failure != null && !cancelled;
    final (icon, color, headline) = cancelled
        ? (
            Icons.stop_circle_outlined,
            scheme.tertiary,
            'Import cancelled · at least ${formatRowCount(committed)} stay committed',
          )
        : failed
        ? (
            Icons.error_outline,
            scheme.error,
            'Import stopped · ${formatRowCount(committed)} committed',
          )
        : (
            Icons.check_circle_outline,
            scheme.primary,
            'Imported ${formatRowCount(committed)}',
          );
    return Column(
      key: const Key('import-report'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                headline,
                key: const Key('import-report-headline'),
                style: theme.textTheme.titleSmall,
              ),
            ),
          ],
        ),
        if (skipped > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${formatRowCount(skipped)} skipped',
              key: const Key('import-report-skipped'),
            ),
          ),
        if (failed) ...[
          const SizedBox(height: 8),
          TransferFailureBanner(failure!),
        ],
        if (ddl.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Created with', style: theme.textTheme.labelMedium),
          Container(
            key: const Key('import-report-ddl'),
            padding: const EdgeInsets.all(8),
            color: scheme.surfaceContainerHigh,
            child: SelectableText(
              ddl.trim(),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
        if (errors.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            errors.length < skipped
                ? 'Row errors (first ${errors.length} of $skipped)'
                : 'Row errors',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: 4),
          Expanded(child: _RowErrorList(errors: errors)),
        ],
      ],
    );
  }
}

class _RowErrorList extends StatelessWidget {
  const _RowErrorList({required this.errors});

  final List<ImportRowError> errors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: const Key('import-row-errors'),
      children: [
        Row(
          children: [
            SizedBox(width: 72, child: Text('Line', style: heading)),
            SizedBox(width: 140, child: Text('Column', style: heading)),
            Expanded(child: Text('Problem', style: heading)),
          ],
        ),
        const Divider(height: 8),
        Expanded(
          child: ListView.builder(
            itemCount: errors.length,
            itemExtent: 26,
            itemBuilder: (context, index) {
              final error = errors[index];
              return Row(
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(
                      '${error.line}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: Text(
                      error.column.isEmpty ? '—' : error.column,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      error.message,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
