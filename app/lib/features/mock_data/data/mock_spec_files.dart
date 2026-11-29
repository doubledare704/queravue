import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../workspace/data/workspace_repository.dart';
import '../../workspace/domain/workspace_models.dart';
import '../domain/saved_mock_spec.dart';

const mockSpecsDir = '.queravue/mock';
const _extension = '.mock.json';
const _maxNameLength = 80;
final _validName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 _.\-]*$');

class MockSpecFailure implements Exception {
  const MockSpecFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

String mockSpecNameOf(FilePath file) =>
    file.name.substring(0, file.name.length - _extension.length);

/// The name the user typed, trimmed, or null if it cannot be a file name.
String? validMockSpecName(String typed) {
  final name = typed.trim();
  if (name.toLowerCase().endsWith(_extension)) {
    return validMockSpecName(
      name.substring(0, name.length - _extension.length),
    );
  }
  if (name.isEmpty || name.length > _maxNameLength) return null;
  return _validName.hasMatch(name) ? name : null;
}

final mockSpecFilesProvider = Provider<MockSpecFiles>(
  (ref) => MockSpecFiles(ref.watch(workspaceRepositoryProvider)),
);

/// Saved mock specs in the first workspace root, through the core.
class MockSpecFiles {
  MockSpecFiles(this._repo);

  final WorkspaceRepository _repo;

  Future<FilePath?> pathFor(String name) async {
    final roots = await _repo.roots();
    if (roots.isEmpty) return null;
    return FilePath(roots.first.id, '$mockSpecsDir/$name$_extension');
  }

  Future<List<FilePath>> list() async {
    final roots = await _repo.roots();
    if (roots.isEmpty) return const [];
    final dir = FilePath(roots.first.id, mockSpecsDir);
    final List<TreeEntry> entries;
    try {
      entries = await _repo.listTree(dir);
    } on WorkspaceFailure catch (e) {
      if (e.kind == WorkspaceErrorKind.notFound) return const [];
      rethrow;
    }
    final files = [
      for (final e in entries)
        if (!e.isDir && e.name.endsWith(_extension))
          FilePath(dir.root, '$mockSpecsDir/${e.name}'),
    ];
    return files..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<bool> exists(FilePath file) async {
    try {
      await _repo.read(file);
      return true;
    } on WorkspaceFailure catch (e) {
      if (e.kind == WorkspaceErrorKind.notFound) return false;
      rethrow;
    }
  }

  Future<pb.MockSpec> read(FilePath file) async {
    final WorkspaceFile content;
    try {
      content = await _repo.read(file);
    } on WorkspaceFailure catch (e) {
      throw MockSpecFailure(
        e.kind == WorkspaceErrorKind.notFound
            ? '${file.name} does not exist'
            : e.message,
      );
    }
    final spec = decodeSavedMockSpec(content.content);
    if (spec == null) {
      throw MockSpecFailure('${file.name} is not a Queravue mock spec');
    }
    return spec;
  }

  Future<void> write(FilePath file, pb.MockSpec spec) async {
    final content = encodeSavedMockSpec(spec);
    try {
      if (await exists(file)) {
        await _repo.write(file, content, force: true);
        return;
      }
      for (final dir in ['.queravue', mockSpecsDir]) {
        try {
          await _repo.create(FilePath(file.root, dir), isDir: true);
        } on WorkspaceFailure catch (e) {
          if (e.kind != WorkspaceErrorKind.alreadyExists) rethrow;
        }
      }
      await _repo.create(file, content: content);
    } on WorkspaceFailure catch (e) {
      throw MockSpecFailure(e.message);
    }
  }
}
