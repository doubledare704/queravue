import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/editor/domain/query_models.dart'
    show ColumnKind;
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_job_editor.dart';

Future<void> _expectGolden(String name, {Finder? finder}) => expectLater(
  finder ?? find.byKey(const Key('task-golden')),
  matchesGoldenFile('goldens/$name.png'),
);

void main() {
  late JobEditorHarness h;

  setUp(() => h = JobEditorHarness());

  testWidgets('script job', (tester) async {
    useBuilderGoldenComparator();
    h.editor.validation = const JobValidationModel(
      effects: ['4 read-only statements', '1 write statement'],
    );
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(
        prefill: JobDraft(
          name: 'Nightly cleanup',
          connectionId: 'c1',
          script: ScriptDraft(
            inlineText: 'DELETE FROM sessions WHERE expired',
            allowWrites: true,
          ),
        ),
      ),
    );
    await _expectGolden('job_editor_script');
  });

  testWidgets('export job', (tester) async {
    useBuilderGoldenComparator();
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(
        prefill: JobDraft(
          name: 'Orders export',
          connectionId: 'c2',
          kind: JobKind.export,
          export: ExportDraft(
            source: TableSourceDraft(
              table: TableRef(schema: 'public', table: 'orders'),
            ),
            format: TransferFormat.parquet,
            nameTemplate: '{job}-{run}.{ext}',
            keepLastN: 14,
          ),
        ),
      ),
    );
    await _expectGolden('job_editor_export');
  });

  testWidgets('import job', (tester) async {
    useBuilderGoldenComparator();
    h.editor.validation = const JobValidationModel(
      newTableDdl: 'CREATE TABLE public.orders (\n  id bigint NOT NULL\n);',
    );
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(
        prefill: JobDraft(
          name: 'Load orders',
          connectionId: 'c2',
          kind: JobKind.import,
          import: ImportDraft(
            path: 'incoming/orders.csv',
            target: NewTableTarget(
              TableRef(schema: 'public', table: 'orders'),
              [
                NewTableColumn(
                  name: 'id',
                  typeName: 'bigint',
                  kind: ColumnKind.integer,
                  nullable: false,
                ),
              ],
            ),
            mappings: [ColumnMapping(0, 'id')],
            errorPolicy: ImportErrorPolicy.skip,
            maxRowErrors: 100,
          ),
        ),
      ),
    );
    await _expectGolden('job_editor_import');
  });

  testWidgets('DST schedule preview', (tester) async {
    useBuilderGoldenComparator();
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(
        prefill: JobDraft(
          name: 'Nightly',
          connectionId: 'c2',
          script: ScriptDraft(inlineText: 'SELECT 1'),
        ),
      ),
    );
    final preview = find.byKey(const Key('schedule-preview'));
    await tester.ensureVisible(preview);
    await tester.pump();
    await _expectGolden('job_editor_dst_preview', finder: preview);
  });
}
