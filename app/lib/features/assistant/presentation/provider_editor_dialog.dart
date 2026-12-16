import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/assistant_providers_controller.dart';
import '../domain/assistant_models.dart';

Future<void> showProviderEditor(
  BuildContext context, {
  AssistantProviderConfig? existing,
}) => showDialog<void>(
  context: context,
  builder: (_) => ProviderEditorDialog(existing: existing),
);

class ProviderEditorDialog extends ConsumerStatefulWidget {
  const ProviderEditorDialog({super.key, this.existing});

  final AssistantProviderConfig? existing;

  @override
  ConsumerState<ProviderEditorDialog> createState() => _State();
}

class _State extends ConsumerState<ProviderEditorDialog> {
  late AssistantProviderConfig _saved =
      widget.existing ??
      const AssistantProviderConfig(name: '', kind: ProviderKind.anthropic);
  late ProviderKind _kind = _saved.kind;
  late final _name = TextEditingController(text: _saved.name);
  late final _url = TextEditingController(text: _saved.baseUrl);
  late final _model = TextEditingController(text: _saved.model);
  final _key = TextEditingController();
  List<AssistantModelInfo> _models = const [];
  String? _status;
  bool _statusIsError = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  AssistantProvidersController get _controller =>
      ref.read(assistantProvidersProvider.notifier);

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (!mounted) return;
      setState(() {
        _status = message;
        _statusIsError = false;
      });
    } on AssistantFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.toString();
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _save() async {
    final key = _key.text.trim();
    _saved = await _controller.save(
      _saved.copyWith(
        name: _name.text.trim(),
        kind: _kind,
        baseUrl: _url.text.trim(),
        model: _model.text.trim(),
      ),
      apiKey: key.isEmpty ? null : key,
    );
    _key.clear();
    return 'Saved';
  }

  Future<String> _test() async {
    final outcome = await _controller.test(_saved.id);
    return 'Connected in ${outcome.latency.inMilliseconds} ms';
  }

  Future<String> _loadModels() async {
    final models = await _controller.models(_saved.id);
    setState(() => _models = models);
    return '${models.length} models';
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved.isSaved;
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add provider' : 'Edit provider'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const Key('assistant.name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<ProviderKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'Provider'),
                items: [
                  for (final k in ProviderKind.values)
                    DropdownMenuItem(value: k, child: Text(k.label)),
                ],
                onChanged: (k) => setState(() => _kind = k ?? _kind),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _url,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  hintText: 'Leave empty for the default',
                ),
              ),
              if (_kind.needsKey) ...[
                const SizedBox(height: 8),
                TextField(
                  key: const Key('assistant.apiKey'),
                  controller: _key,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'API key',
                    helperText: _saved.hasApiKey
                        ? 'A key is stored. Type to replace it.'
                        : 'Stored in the OS keychain by the core.',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (_models.isEmpty)
                TextField(
                  controller: _model,
                  decoration: const InputDecoration(labelText: 'Model'),
                )
              else
                DropdownButtonFormField<String>(
                  key: const Key('assistant.modelPick'),
                  initialValue: _models.any((m) => m.id == _model.text)
                      ? _model.text
                      : null,
                  decoration: const InputDecoration(labelText: 'Model'),
                  items: [
                    for (final m in _models)
                      DropdownMenuItem(value: m.id, child: Text(m.label)),
                  ],
                  onChanged: (id) => _model.text = id ?? _model.text,
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: saved && !_busy ? () => _run(_test) : null,
                    child: const Text('Test'),
                  ),
                  OutlinedButton(
                    onPressed: saved && !_busy ? () => _run(_loadModels) : null,
                    child: const Text('Load models'),
                  ),
                ],
              ),
              if (!saved)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Save first to test and pick a model.'),
                ),
              if (_status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _status!,
                    key: const Key('assistant.status'),
                    style: TextStyle(
                      color: _statusIsError
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _run(_save),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
