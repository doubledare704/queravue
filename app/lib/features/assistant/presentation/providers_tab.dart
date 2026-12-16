import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/assistant_providers_controller.dart';
import 'provider_editor_dialog.dart';

class ProvidersTab extends ConsumerWidget {
  const ProvidersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(assistantProvidersProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: () => showProviderEditor(context),
            icon: const Icon(Icons.add),
            label: const Text('Add provider'),
          ),
        ),
        Expanded(
          child: providers.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (list) => list.isEmpty
                ? const Center(child: Text('No providers yet.'))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final p = list[i];
                      return ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                          [
                            p.kind.label,
                            if (p.model.isNotEmpty) p.model,
                            if (p.local) 'local, nothing leaves this machine',
                            if (p.kind.needsKey && !p.hasApiKey) 'no key',
                          ].join(' · '),
                        ),
                        onTap: () => showProviderEditor(context, existing: p),
                        trailing: IconButton(
                          tooltip: 'Delete ${p.name}',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => ref
                              .read(assistantProvidersProvider.notifier)
                              .delete(p.id),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}
