import 'package:material_ui/material_ui.dart';

import '../domain/rbac_models.dart';

class RbacFailureBanner extends StatelessWidget {
  const RbacFailureBanner(this.failure, {super.key});

  final RbacFailure failure;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final locked = failure.kind == RbacFailureKind.builtIn;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('rbac-failure'),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              locked ? Icons.lock_outline : Icons.error_outline,
              size: 18,
              color: cs.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    failure.message,
                    style: TextStyle(color: cs.onErrorContainer),
                  ),
                  if (failure.hint.isNotEmpty)
                    Text(
                      key: const Key('rbac-failure-hint'),
                      'Needs: ${failure.hint}',
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
