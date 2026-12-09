import '../../connections/domain/models.dart';

const syncEngineIds = {'postgres', 'mongodb'};

List<ConnectionProfile> syncSourceChoices(List<ConnectionProfile> all) => [
  for (final c in all)
    if (syncEngineIds.contains(c.engineId)) c,
];

List<ConnectionProfile> syncTargetChoices(
  List<ConnectionProfile> all,
  String sourceId,
) {
  final sourceEngine = all.where((c) => c.id == sourceId).firstOrNull?.engineId;
  return [
    for (final c in syncSourceChoices(all))
      if (c.id != sourceId &&
          (sourceEngine == null || c.engineId == sourceEngine))
        c,
  ];
}
