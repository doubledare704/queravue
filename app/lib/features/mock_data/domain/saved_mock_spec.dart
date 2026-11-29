import 'dart:convert';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;

const savedMockSpecVersion = 1;

String encodeSavedMockSpec(pb.MockSpec spec) => const JsonEncoder.withIndent(
  '  ',
).convert({'version': savedMockSpecVersion, 'spec': spec.toProto3Json()});

/// The spec in [text], or null if it is not a saved mock spec.
pb.MockSpec? decodeSavedMockSpec(String text) {
  try {
    final json = jsonDecode(text);
    if (json is! Map<String, Object?> ||
        json['version'] != savedMockSpecVersion ||
        json['spec'] == null) {
      return null;
    }
    return pb.MockSpec()
      ..mergeFromProto3Json(json['spec'], ignoreUnknownFields: true);
  } on Object {
    return null;
  }
}
