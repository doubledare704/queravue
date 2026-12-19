import 'package:material_ui/material_ui.dart';

class ConfirmApplyDialog extends StatefulWidget {
  const ConfirmApplyDialog({
    super.key,
    required this.targetName,
    required this.production,
    required this.summaryLine,
    this.destructiveLine,
  });

  final String targetName;
  final bool production;
  final String summaryLine;
  final String? destructiveLine;

  @override
  State<ConfirmApplyDialog> createState() => _ConfirmApplyDialogState();
}

class _ConfirmApplyDialogState extends State<ConfirmApplyDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _ready =>
      !widget.production || _typed.text.trim() == widget.targetName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      key: const Key('apply-dialog'),
      title: Text('Apply to ${widget.targetName}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.summaryLine),
            if (widget.destructiveLine != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  widget.destructiveLine!,
                  key: const Key('apply-destructive'),
                  style: TextStyle(color: cs.error),
                ),
              ),
            if (widget.production) ...[
              const SizedBox(height: 12),
              Text(
                'This is a production connection. Type its name to continue.',
                key: const Key('apply-production'),
                style: TextStyle(color: cs.error),
              ),
              TextField(
                key: const Key('apply-type-name'),
                controller: _typed,
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('apply-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('apply-confirm'),
          onPressed: _ready ? () => Navigator.pop(context, true) : null,
          child: Text('Apply to ${widget.targetName}'),
        ),
      ],
    );
  }
}
