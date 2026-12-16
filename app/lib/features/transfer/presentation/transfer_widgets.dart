import 'package:material_ui/material_ui.dart';

import '../domain/transfer_models.dart';

String formatTransferBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
}

String formatRowCount(int rows) => rows == 1 ? '1 row' : '$rows rows';

class TransferProgressBar extends StatelessWidget {
  const TransferProgressBar({
    super.key,
    required this.label,
    required this.cancelVisible,
    required this.onCancel,
  });

  final String label;
  final bool cancelVisible;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const LinearProgressIndicator(key: Key('transfer-progress')),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: Text(label, key: const Key('transfer-progress-label')),
          ),
          if (cancelVisible)
            OutlinedButton(
              key: const Key('transfer-cancel'),
              onPressed: onCancel,
              child: const Text('Cancel'),
            ),
        ],
      ),
    ],
  );
}

class TransferFailureBanner extends StatelessWidget {
  const TransferFailureBanner(this.failure, {super.key});

  final TransferFailure failure;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('transfer-failure'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: SelectableText(
        failure.message,
        style: TextStyle(color: scheme.onErrorContainer),
      ),
    );
  }
}

class TransferTextField extends StatefulWidget {
  const TransferTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
    this.width,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;
  final double? width;

  @override
  State<TransferTextField> createState() => _TransferTextFieldState();
}

class _TransferTextFieldState extends State<TransferTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();

  @override
  void didUpdateWidget(TransferTextField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      onChanged: widget.onChanged,
    );
    final width = widget.width;
    return width == null ? field : SizedBox(width: width, child: field);
  }
}
