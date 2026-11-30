import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/data/workspace_repository.dart';
import '../../workspace/domain/workspace_models.dart';
import '../domain/plan_file.dart';

const plansDir = 'plans';

final planFilesProvider = Provider<PlanFiles>(
  (ref) => PlanFiles(ref.watch(workspaceRepositoryProvider)),
);

sealed class PlanSaveOutcome {
  const PlanSaveOutcome();
}

final class PlanSaved extends PlanSaveOutcome {
  const PlanSaved(this.file);
  final FilePath file;
}

final class PlanFileExists extends PlanSaveOutcome {
  const PlanFileExists(this.file);
  final FilePath file;
}

final class PlanSaveFailed extends PlanSaveOutcome {
  const PlanSaveFailed(this.message);
  final String message;
}

class PlanFiles {
  PlanFiles(this._repo);

  final WorkspaceRepository _repo;

  Future<FilePath?> suggestedPath(String name) async {
    final roots = await _repo.roots();
    if (roots.isEmpty) return null;
    return FilePath(roots.first.id, '$plansDir/$name$planFileExtension');
  }

  Future<List<FilePath>> listSaved() async {
    final found = <FilePath>[];
    for (final root in await _repo.roots()) {
      final dir = FilePath(root.id, plansDir);
      final List<TreeEntry> entries;
      try {
        entries = await _repo.listTree(dir);
      } on WorkspaceFailure catch (e) {
        if (e.kind == WorkspaceErrorKind.notFound) continue;
        rethrow;
      }
      found.addAll([
        for (final e in entries)
          if (!e.isDir && isPlanFileName(e.name)) dir.child(e.name),
      ]);
    }
    return found..sort((a, b) => a.path.compareTo(b.path));
  }

  Future<PlanFile> read(FilePath file) async {
    final WorkspaceFile content;
    try {
      content = await _repo.read(file);
    } on WorkspaceFailure catch (e) {
      throw PlanFileFailure(
        e.kind == WorkspaceErrorKind.notFound
            ? '${file.name} does not exist.'
            : e.message,
      );
    }
    return PlanFile.decode(content.content, name: file.name);
  }

  Future<PlanSaveOutcome> save(
    FilePath file,
    PlanFile plan, {
    bool overwrite = false,
  }) async {
    final target = FilePath(file.root, withPlanFileExtension(file.path));
    final content = plan.encode();
    try {
      if (overwrite) {
        await _repo.write(target, content, force: true);
      } else {
        await _repo.create(target, content: content);
      }
      return PlanSaved(target);
    } on WorkspaceFailure catch (e) {
      return e.kind == WorkspaceErrorKind.alreadyExists
          ? PlanFileExists(target)
          : PlanSaveFailed(e.message);
    } catch (e) {
      return PlanSaveFailed('$e');
    }
  }
}
