import 'package:material_ui/material_ui.dart';

import '../../grid/domain/cell_format.dart';
import '../domain/mock_models.dart';

/// The first generated rows of one target; a few dozen, so it is not
/// virtualized.
class MockPreviewGrid extends StatelessWidget {
  const MockPreviewGrid({super.key, required this.preview});

  final MockPreviewTable preview;

  @override
  Widget build(BuildContext context) {
    if (preview.documents.isNotEmpty) return _documents(context);
    if (preview.columns.isEmpty) {
      return Center(
        key: const Key('mock-preview-empty'),
        child: Text(
          'Nothing to preview: every column is left to the server.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall;
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          key: const Key('mock-preview-table'),
          headingRowHeight: 32,
          dataRowMinHeight: 26,
          dataRowMaxHeight: 26,
          columnSpacing: 20,
          columns: [
            for (final c in preview.columns)
              DataColumn(label: Text(c, style: theme.textTheme.labelMedium)),
          ],
          rows: [
            for (final row in preview.rows)
              DataRow(
                cells: [
                  for (final cell in row)
                    DataCell(
                      Text(
                        cellPreview(cell),
                        style: cell == null
                            ? mono?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              )
                            : mono,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _documents(BuildContext context) => ListView.separated(
    key: const Key('mock-preview-documents'),
    padding: const EdgeInsets.all(8),
    itemCount: preview.documents.length,
    separatorBuilder: (context, _) => const Divider(height: 12),
    itemBuilder: (context, index) => SelectableText(
      preview.documents[index],
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(fontFamily: 'monospace'),
    ),
  );
}
