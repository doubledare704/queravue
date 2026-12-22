import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/atom-one-light.dart';

import '../../completion/domain/completion_models.dart';
import '../../completion/presentation/completion_host.dart';
import '../application/editor_tabs.dart';
import '../application/query_run.dart';
import '../domain/text_offsets.dart';
import '../../../shared/widgets/keyboard_access.dart';

/// The SQL editor of one tab: re_editor with SQL highlighting, run and
/// cancel shortcuts, and gutter marks for the statement that ran or failed.
///
/// re_editor has no range decorations, so the statement is marked in the
/// gutter (▸ ran, ✕ failed) and a failure moves the caret to the position
/// the server reported.
class SqlEditor extends ConsumerStatefulWidget {
  const SqlEditor({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<SqlEditor> createState() => _SqlEditorState();
}

class _SqlEditorState extends ConsumerState<SqlEditor> {
  CodeLines? _lastLines;

  CodeLineEditingController get _c => widget.tab.controller;

  @override
  void initState() {
    super.initState();
    _lastLines = _c.codeLines;
    _c.addListener(_onEdit);
  }

  @override
  void didUpdateWidget(SqlEditor old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) {
      old.tab.controller.removeListener(_onEdit);
      _lastLines = _c.codeLines;
      _c.addListener(_onEdit);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onEdit);
    super.dispose();
  }

  /// The marked statement no longer matches the text once it is edited.
  void _onEdit() {
    final lines = _c.codeLines;
    if (identical(lines, _lastLines)) return;
    _lastLines = lines;
    final run = ref.read(queryRunProvider(widget.tab.id));
    if (run.plan.isNotEmpty || run.failedStatement != null) {
      // Not while the run is in flight: its events still refer to this text.
      if (!run.busy) {
        ref.read(queryRunProvider(widget.tab.id).notifier).clearHighlight();
      }
    }
  }

  void _showError(QueryRunState run) {
    final off = run.errorOffset;
    if (off == null || run.failedStatement == null) return;
    final (line, col) = positionOfOffset(_c.text, off);
    _c.selection = CodeLineSelection.collapsed(index: line, offset: col);
    _c.makeCursorCenterIfInvisible();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(queryRunProvider(widget.tab.id), (prev, next) {
      if (prev?.phase != RunPhase.failed && next.phase == RunPhase.failed) {
        _showError(next);
      }
    });
    final run = ref.watch(queryRunProvider(widget.tab.id));

    // Lines of the statement that ran or failed.
    var markFirst = -1, markLast = -2;
    final range = run.highlight;
    if (range != null) {
      (markFirst, markLast) = linesOfRange(_c.text, range.start, range.end);
    }
    final failed = run.failedStatement != null && run.phase == RunPhase.failed;

    final editor = SqlCodeEditor(
      editorKey: Key('sql-editor-${widget.tab.id}'),
      controller: _c,
      lineMark: (i) =>
          i >= markFirst && i <= markLast ? (failed ? '✕' : '▸') : ' ',
    );
    return CompletionHost(
      connectionId: widget.tab.connectionId,
      context: CompletionContext.sql,
      controller: _c,
      child: editor,
    );
  }
}

class SqlCodeEditor extends StatelessWidget {
  const SqlCodeEditor({
    super.key,
    required this.editorKey,
    required this.controller,
    this.lineMark,
    this.focusNode,
  });

  final Key editorKey;
  final CodeLineEditingController controller;
  final String Function(int line)? lineMark;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return EditorFocusExit(
      label: 'SQL editor',
      child: CodeEditor(
        key: editorKey,
        controller: controller,
        focusNode: focusNode,
        autofocus: true,
        wordWrap: false,
        style: CodeEditorStyle(
          fontSize: 13,
          fontFamily: 'Menlo',
          backgroundColor: theme.colorScheme.surface,
          codeTheme: CodeHighlightTheme(
            languages: {'sql': CodeHighlightThemeMode(mode: langSql)},
            theme: theme.brightness == Brightness.dark
                ? atomOneDarkTheme
                : atomOneLightTheme,
          ),
        ),
        indicatorBuilder: (context, editing, chunk, notifier) => Row(
          children: [
            DefaultCodeLineNumber(
              controller: editing,
              notifier: notifier,
              minNumberCount: 3,
              customLineIndex2Text: (i) =>
                  '${lineMark?.call(i) ?? ' '}${i + 1}',
            ),
            DefaultCodeChunkIndicator(
              width: 18,
              controller: chunk,
              notifier: notifier,
            ),
          ],
        ),
      ),
    );
  }
}
