# Accessibility

Target: WCAG 2.2 AA contrast in both themes, 200 % text scale without clipped
controls on the main screens, visible focus, every icon button labelled.

## Main screens

| Screen | Guideline test (`app/test/a11y/`) |
|---|---|
| Connections list, editor and results grid, status bar | `workspace_a11y_test.dart` |
| Connection dialog | `connection_dialog_a11y_test.dart` |
| Schema tree | `schema_tree_a11y_test.dart` |
| Users and roles (RBAC) | `rbac_a11y_test.dart` |
| Dashboard tab | `dashboard_a11y_test.dart` |
| Mongo documents | `documents_a11y_test.dart` |
| Key-value view | `key_value_a11y_test.dart` |
| Query history | `history_a11y_test.dart` |
| Tasks | `tasks_a11y_test.dart` |
| MCP approvals, settings (providers, MCP access, setup, audit) | `mcp_a11y_test.dart` |
| Assistant panel | `assistant_a11y_test.dart` |
| Crash report and keyboard shortcuts dialogs | `dialogs_a11y_test.dart` |
| Command palette | `command_palette_a11y_test.dart` |

Each test checks `textContrastGuideline` and `labeledTapTargetGuideline` in the
light and dark themes, and lays the screen out at 200 % text scale, where any
`RenderFlex` overflow fails.

`androidTapTargetGuideline` is not checked: its 48 px minimum is a touch-screen
rule, and Queravue is a pointer and keyboard desktop app with dense rows.

`textContrastGuideline` only samples text it can match to a semantics node, so
`app/test/shared/theme_contrast_test.dart` also checks the colour tokens.

## Keyboard

| Where | Keys |
|---|---|
| Any code editor | Ctrl+Tab / Ctrl+Shift+Tab leaves it (Tab indents) |
| Schema tree rows, editor tabs | Menu key or Shift+F10 opens the context menu |
| Mongo table view | Up/Down selects a document, Enter edits it |
| Mongo JSON view | Tab moves between documents, Enter edits |
| Dialogs | Esc closes; focus returns to the control that opened them |

Every other action is reachable with Tab, the command palette or its shortcut
(see the Keyboard shortcuts dialog).

## Rules for new UI

- Give an icon-only button a `tooltip`; give a bare `Switch` or `Checkbox` a label.
- Do not set `color:` with reduced alpha on text. Use `ColorScheme` tokens, and
  `success` / `warning` from `shared/theme.dart` for status colours.
- Size rows and toolbars with `scaledExtent`, not a fixed height.
- A `GestureDetector` is not focusable. Use `InkWell`, or add a key path with the
  helpers in `shared/widgets/keyboard_access.dart`.

## Known gaps

- Screens outside the list above (compare, import and export, table designer,
  explain, diagrams, monitoring, mock data) have no guideline tests.
- Pane dividers resize by mouse only.
- The screen-reader run is recorded in
  [iteration-19-a11y-run](perf/iteration-19-a11y-run.md).
