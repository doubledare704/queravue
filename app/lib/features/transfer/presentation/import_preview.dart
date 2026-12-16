import 'package:material_ui/material_ui.dart';

import '../../grid/domain/cell_format.dart';
import '../domain/transfer_models.dart';

class ImportPreview extends StatelessWidget {
  const ImportPreview({
    super.key,
    required this.file,
    required this.columnNames,
  });

  final InferredFile file;
  final List<String> columnNames;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!file.hasColumns) {
      return ListView(
        key: const Key('import-preview-documents'),
        children: [
          for (final document in file.previewDocuments)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                document,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
        ],
      );
    }
    const cellWidth = 150.0;
    final muted = theme.colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      key: const Key('import-preview-grid'),
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: cellWidth * file.columns.length,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (final (i, column) in file.columns.indexed)
                  SizedBox(
                    width: cellWidth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            columnNames[i],
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                          Text(
                            '${column.kind.name} · ${column.suggestedType}',
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: file.previewRows.length,
                itemExtent: 26,
                itemBuilder: (context, rowIndex) {
                  final row = file.previewRows[rowIndex];
                  return Row(
                    children: [
                      for (var c = 0; c < file.columns.length; c++)
                        SizedBox(
                          width: cellWidth,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              c < row.length ? formatCell(row[c]) : '',
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: c < row.length && row[c] == null
                                    ? muted
                                    : null,
                                fontStyle: c < row.length && row[c] == null
                                    ? FontStyle.italic
                                    : null,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
