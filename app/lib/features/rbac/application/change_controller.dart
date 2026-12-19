import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/rbac_repository.dart';
import '../domain/rbac_models.dart';
import 'principal_detail_controller.dart';
import 'principals_controller.dart';
import 'rbac_providers.dart';

/// Holds no [RbacChange]: forms pass it in per call so a password is never
/// part of provider state.
@immutable
class ChangeState {
  const ChangeState({
    this.preview,
    this.busy = false,
    this.failure,
    this.staleNotice = false,
  });

  final RbacPreview? preview;
  final bool busy;
  final RbacFailure? failure;
  final bool staleNotice;

  bool get canApply => preview != null && !busy;
}

sealed class ApplyOutcome {
  const ApplyOutcome();
}

class Applied extends ApplyOutcome {
  const Applied(this.script);

  final String script;
}

class NeedsConfirmation extends ApplyOutcome {
  const NeedsConfirmation();
}

class NeedsSelfLockoutConfirmation extends ApplyOutcome {
  const NeedsSelfLockoutConfirmation();
}

class PreviewWentStale extends ApplyOutcome {
  const PreviewWentStale();
}

class ApplyFailed extends ApplyOutcome {
  const ApplyFailed(this.failure);

  final RbacFailure failure;
}

class ChangeController extends Notifier<ChangeState> {
  ChangeController(this.connectionId);

  final String connectionId;

  @override
  ChangeState build() => const ChangeState();

  void reset() => state = const ChangeState();

  void invalidatePreview() {
    if (state.preview != null || state.failure != null || state.staleNotice) {
      state = const ChangeState();
    }
  }

  Future<bool> preview(RbacChange change, {bool afterStale = false}) async {
    final sessionId = ref.read(rbacSessionIdProvider(connectionId));
    if (sessionId == null) return false;
    state = ChangeState(busy: true, staleNotice: afterStale);
    try {
      final preview = await ref
          .read(rbacRepositoryProvider)
          .preview(sessionId, change);
      state = ChangeState(preview: preview, staleNotice: afterStale);
      return true;
    } on RbacFailure catch (f) {
      _noteUnsupported(f);
      state = ChangeState(failure: f);
      return false;
    }
  }

  Future<ApplyOutcome> apply(
    RbacChange change, {
    bool confirmed = false,
    bool confirmedSelfLockout = false,
  }) async {
    final sessionId = ref.read(rbacSessionIdProvider(connectionId));
    final preview = state.preview;
    if (sessionId == null || preview == null) {
      return const ApplyFailed(
        RbacFailure(RbacFailureKind.previewStale, 'Preview the change first.'),
      );
    }
    state = ChangeState(preview: preview, busy: true);
    try {
      final script = await ref
          .read(rbacRepositoryProvider)
          .apply(
            sessionId,
            change,
            previewToken: preview.token,
            confirmed: confirmed,
            confirmedSelfLockout: confirmedSelfLockout,
          );
      state = const ChangeState();
      await _refreshViews();
      return Applied(script);
    } on RbacFailure catch (f) {
      return _applyFailure(change, preview, f);
    }
  }

  Future<ApplyOutcome> _applyFailure(
    RbacChange change,
    RbacPreview preview,
    RbacFailure f,
  ) async {
    switch (f.kind) {
      case RbacFailureKind.confirmationRequired:
        state = ChangeState(preview: preview);
        return const NeedsConfirmation();
      case RbacFailureKind.selfLockoutConfirmationRequired:
        state = ChangeState(preview: preview);
        return const NeedsSelfLockoutConfirmation();
      case RbacFailureKind.previewStale:
        await this.preview(change, afterStale: true);
        return const PreviewWentStale();
      default:
        _noteUnsupported(f);
        state = ChangeState(preview: preview, failure: f);
        return ApplyFailed(f);
    }
  }

  void _noteUnsupported(RbacFailure f) {
    if (f.kind == RbacFailureKind.unsupported) {
      ref.read(rbacReadOnlyProvider(connectionId).notifier).markReadOnly();
    }
  }

  Future<void> _refreshViews() => Future.wait([
    ref.read(principalsControllerProvider(connectionId).notifier).refresh(),
    ref
        .read(principalDetailControllerProvider(connectionId).notifier)
        .refresh(),
  ]);
}

final changeControllerProvider = NotifierProvider.autoDispose
    .family<ChangeController, ChangeState, String>(ChangeController.new);
