import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/import_controller.dart';
import '../application/import_state.dart';
import '../domain/transfer_models.dart';
import 'format_options_editor.dart';
import 'import_mapping_table.dart';
import '../../tasks/application/schedule_prefill.dart';
import '../../tasks/application/task_attention.dart';
import '../../tasks/presentation/schedule_flows.dart';
import 'import_preview.dart';
import 'import_report.dart';
import 'transfer_widgets.dart';

typedef ImportFilePicker = Future<String?> Function();

Future<String?> pickImportFile() async {
  final file = await openFile(
    acceptedTypeGroups: [
      XTypeGroup(
        label: 'Data files',
        extensions: [
          for (final format in TransferFormat.values) format.extension,
          'txt',
        ],
      ),
    ],
  );
  return file?.path;
}

Future<void> showImportWizard(BuildContext context, ImportContext request) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportWizard(request: request),
    );

class ImportWizard extends ConsumerWidget {
  const ImportWizard({
    super.key,
    required this.request,
    this.pickFile = pickImportFile,
  });

  final ImportContext request;
  final ImportFilePicker pickFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = importControllerProvider(request);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final step = state.step;

    Future<void> choose() async {
      final path = await pickFile();
      if (path != null) await controller.chooseFile(File(path));
    }

    final body = switch (step) {
      ImportStep.file => _FileStep(
        state: state,
        controller: controller,
        onChoose: choose,
      ),
      ImportStep.target => _TargetStep(state: state, controller: controller),
      ImportStep.review => _ReviewStep(
        state: state,
        controller: controller,
        production: request.production,
      ),
      ImportStep.running => _RunningStep(state: state, controller: controller),
      ImportStep.report => ImportReport(
        committed: state.committed,
        cancelled: state.cancelled,
        summary: state.summary,
        failure: state.runFailure,
      ),
    };

    return AlertDialog(
      key: const Key('import-wizard'),
      title: Text(_title(step)),
      content: SizedBox(width: 760, height: 480, child: body),
      actions: [
        if (step == ImportStep.target || step == ImportStep.review)
          TextButton(
            key: const Key('import-back'),
            onPressed: controller.back,
            child: const Text('Back'),
          ),
        if (step == ImportStep.report &&
            state.runFailure != null &&
            !state.cancelled)
          TextButton(
            key: const Key('import-retry'),
            onPressed: controller.restart,
            child: const Text('Back to review'),
          ),
        TextButton(
          key: const Key('import-close'),
          onPressed: state.running ? null : () => Navigator.of(context).pop(),
          child: Text(step == ImportStep.report ? 'Close' : 'Cancel'),
        ),
        if (step == ImportStep.file || step == ImportStep.target)
          FilledButton(
            key: const Key('import-next'),
            onPressed: _nextEnabled(step, controller) ? controller.next : null,
            child: const Text('Next'),
          ),
        if (step == ImportStep.review &&
            !state.isScript &&
            ref.watch(tasksAvailableProvider))
          TextButton(
            key: const Key('import-schedule'),
            onPressed: () => scheduleDraftFlow(
              context,
              importDraftFromPlan(
                connectionId: request.connectionId,
                fileName: state.fileName,
                plan: controller.buildPlan(),
              ),
            ),
            child: const Text('Schedule…'),
          ),
        if (step == ImportStep.review)
          FilledButton(
            key: const Key('import-run'),
            onPressed: controller.canRun ? controller.run : null,
            child: const Text('Import'),
          ),
      ],
    );
  }

  bool _nextEnabled(ImportStep step, ImportController controller) =>
      step == ImportStep.file
      ? controller.fileProblem == null
      : controller.targetProblem == null;

  String _title(ImportStep step) => switch (step) {
    ImportStep.file => 'Import · 1 of 3 · File',
    ImportStep.target => 'Import · 2 of 3 · Target and columns',
    ImportStep.review => 'Import · 3 of 3 · Review',
    ImportStep.running => 'Importing…',
    ImportStep.report => 'Import result',
  };
}

class _FileStep extends StatelessWidget {
  const _FileStep({
    required this.state,
    required this.controller,
    required this.onChoose,
  });

  final ImportState state;
  final ImportController controller;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inferred = state.inferred;
    final failure = inferred?.failure ?? state.failure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OutlinedButton.icon(
              key: const Key('import-choose-file'),
              onPressed: state.inferring ? null : onChoose,
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(state.hasFile ? 'Change file…' : 'Choose file…'),
            ),
            const SizedBox(width: 12),
            if (state.hasFile)
              Expanded(
                child: Text(
                  '${state.fileName} · ${formatTransferBytes(state.fileBytes)}',
                  key: const Key('import-file-name'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (state.inferring) const LinearProgressIndicator(),
        if (failure != null) TransferFailureBanner(failure),
        if (inferred != null &&
            inferred.failure == null &&
            controller.fileProblem != null)
          Text(
            controller.fileProblem!,
            key: const Key('import-file-problem'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        if (inferred != null && inferred.failure == null) ...[
          Wrap(
            spacing: 8,
            key: const Key('import-formats'),
            children: [
              for (final format in state.supported.importFormats)
                ChoiceChip(
                  key: Key('import-format-${format.name}'),
                  label: Text(format.label),
                  selected: format == state.format,
                  onSelected: (_) => controller.selectFormat(format),
                ),
            ],
          ),
          const SizedBox(height: 8),
          FormatOptionsEditor(
            format: state.format,
            options: state.options,
            forImport: true,
            onChanged: controller.updateOptions,
          ),
          for (final warning in inferred.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                warning,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text('Preview', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Expanded(
            child: state.failure != null
                ? const SizedBox.shrink()
                : state.isScript
                ? const Text(
                    'The file runs as a script, statement by statement.',
                  )
                : ImportPreview(
                    file: inferred,
                    columnNames: [
                      for (final column in state.columns) column.sourceName,
                    ],
                  ),
          ),
        ] else
          const Spacer(),
      ],
    );
  }
}

class _TargetStep extends StatelessWidget {
  const _TargetStep({required this.state, required this.controller});

  final ImportState state;
  final ImportController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kinds = controller.targetKinds;
    final problem = controller.targetProblem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          key: const Key('import-target-kinds'),
          children: [
            for (final kind in kinds)
              ChoiceChip(
                key: Key('import-target-${kind.name}'),
                label: Text(kind.label),
                selected: kind == state.targetKind,
                onSelected: (_) => controller.selectTargetKind(kind),
              ),
          ],
        ),
        const SizedBox(height: 12),
        switch (state.targetKind) {
          ImportTargetKind.existingTable => Text(
            'Into ${state.targetTable?.qualifiedName ?? ''}',
            key: const Key('import-existing-table'),
          ),
          ImportTargetKind.newTable => TransferTextField(
            key: const Key('import-new-table-name'),
            label: 'New table name',
            value: state.newTableName,
            onChanged: controller.setNewTableName,
          ),
          ImportTargetKind.collection => TransferTextField(
            key: const Key('import-collection-name'),
            label: 'Collection',
            value: state.collectionName,
            onChanged: controller.setCollectionName,
          ),
        },
        const SizedBox(height: 12),
        Expanded(
          child: state.hasColumns
              ? ImportMappingTable(
                  columns: state.columns,
                  targetKind: state.targetKind,
                  targetColumns: state.targetColumns,
                  onInclude: controller.setInclude,
                  onTargetName: controller.setTargetName,
                  onTypeName: controller.setTypeName,
                  onNullable: controller.setNullable,
                )
              : const Text('Documents are imported as they are.'),
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              problem,
              key: const Key('import-target-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}

class _ReviewStep extends StatelessWidget {
  const _ReviewStep({
    required this.state,
    required this.controller,
    required this.production,
  });

  final ImportState state;
  final ImportController controller;
  final bool production;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final included = state.columns.where((c) => c.include).length;
    final target = switch (state.targetKind) {
      _ when state.isScript => 'Runs the file as a script',
      ImportTargetKind.existingTable =>
        '${state.targetTable?.qualifiedName ?? ''} · existing table',
      ImportTargetKind.newTable => '${state.newTableName} · new table',
      ImportTargetKind.collection => '${state.collectionName} · collection',
    };
    return ListView(
      children: [
        Text(
          '${state.fileName} · ${state.format.label}',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          state.hasColumns && !state.isScript
              ? '$target · $included of ${state.columns.length} columns'
              : target,
          key: const Key('import-review-target'),
        ),
        const SizedBox(height: 16),
        if (state.isScript)
          const Text('The script stops at the first failing statement.')
        else ...[
          Text('When a row is rejected', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          SegmentedButton<ImportErrorPolicy>(
            key: const Key('import-error-policy'),
            segments: const [
              ButtonSegment(
                value: ImportErrorPolicy.stop,
                label: Text('Stop the import'),
              ),
              ButtonSegment(
                value: ImportErrorPolicy.skip,
                label: Text('Skip the row'),
              ),
            ],
            selected: {state.errorPolicy},
            onSelectionChanged: (selection) =>
                controller.setErrorPolicy(selection.single),
          ),
          if (state.errorPolicy == ImportErrorPolicy.skip)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TransferTextField(
                key: const Key('import-max-errors'),
                label: 'Stop after this many rejected rows',
                value: '${state.maxRowErrors}',
                width: 260,
                onChanged: (value) {
                  final count = int.tryParse(value);
                  if (count != null) controller.setMaxRowErrors(count);
                },
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Rows are committed in batches. Cancelling or a failure keeps the batches already committed.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (state.targetKind == ImportTargetKind.newTable && !state.isScript)
          _DdlReview(state: state),
        if (production)
          CheckboxListTile(
            key: const Key('import-confirm-production'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: state.confirmedProduction,
            onChanged: (value) =>
                controller.setConfirmedProduction(value ?? false),
            title: const Text(
              'This is a production connection. I confirm writing to it.',
            ),
          ),
      ],
    );
  }
}

class _DdlReview extends StatelessWidget {
  const _DdlReview({required this.state});

  final ImportState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = state.ddlPreview;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        key: const Key('import-ddl-review'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'The table is created first with',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 4),
          if (state.ddlLoading)
            const LinearProgressIndicator()
          else if (state.ddlError != null)
            Text(
              'Could not preview the DDL: ${state.ddlError}',
              style: TextStyle(color: theme.colorScheme.error),
            )
          else if (preview != null) ...[
            Container(
              padding: const EdgeInsets.all(8),
              color: theme.colorScheme.surfaceContainerHigh,
              child: SelectableText(
                preview.statements.map((s) => s.sql.trim()).join('\n\n'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
            for (final warning in preview.warnings)
              Text(warning, style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _RunningStep extends StatelessWidget {
  const _RunningStep({required this.state, required this.controller});

  final ImportState state;
  final ImportController controller;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TransferProgressBar(
        label:
            '${formatRowCount(state.rowsCommitted)} committed · ${formatTransferBytes(state.bytesRead)} read of ${formatTransferBytes(state.fileBytes)}',
        cancelVisible: state.cancelVisible,
        onCancel: controller.cancel,
      ),
    ],
  );
}
