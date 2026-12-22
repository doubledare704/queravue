import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Code editors consume Tab, so Ctrl+Tab is the keyboard way out of them.
class EditorFocusExit extends StatelessWidget {
  const EditorFocusExit({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            FocusManager.instance.primaryFocus?.nextFocus(),
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () =>
            FocusManager.instance.primaryFocus?.previousFocus(),
      },
      child: Semantics(
        container: true,
        label: '$label. Control Tab leaves the editor.',
        child: child,
      ),
    );
  }
}

/// Opens a right-click menu with the Menu key or Shift+F10 while [child] has
/// focus.
class ContextMenuKeys extends StatelessWidget {
  const ContextMenuKeys({super.key, required this.onOpen, required this.child});

  final void Function(Offset globalPosition) onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    void open() {
      final box = context.findRenderObject()! as RenderBox;
      onOpen(box.localToGlobal(box.size.center(Offset.zero)));
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): open,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): open,
      },
      child: child,
    );
  }
}

/// Arrow keys move the selected row and Enter opens it, for virtualized views
/// whose cells are not focusable.
class RowSelectionKeys extends StatefulWidget {
  const RowSelectionKeys({
    super.key,
    required this.rowCount,
    required this.selected,
    required this.child,
    this.onSelect,
    this.onActivate,
  });

  final int rowCount;
  final int? selected;
  final void Function(int row)? onSelect;
  final void Function(int row)? onActivate;
  final Widget child;

  @override
  State<RowSelectionKeys> createState() => _RowSelectionKeysState();
}

class _RowSelectionKeysState extends State<RowSelectionKeys> {
  bool _focused = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || widget.rowCount == 0) {
      return KeyEventResult.ignored;
    }
    final current = widget.selected;
    final last = widget.rowCount - 1;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        widget.onSelect?.call(
          current == null ? 0 : (current + 1).clamp(0, last),
        );
      case LogicalKeyboardKey.arrowUp:
        widget.onSelect?.call(
          current == null ? 0 : (current - 1).clamp(0, last),
        );
      case LogicalKeyboardKey.enter when current != null:
        widget.onActivate?.call(current);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: _onKey,
    onFocusChange: (focused) => setState(() => _focused = focused),
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: _focused
            ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2)
            : null,
      ),
      child: widget.child,
    ),
  );
}
