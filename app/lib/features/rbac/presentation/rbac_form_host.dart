import 'package:material_ui/material_ui.dart';

import '../domain/rbac_models.dart';
import 'attribute_catalog.dart';

/// Lets a form hand the dialog a way to build its change on demand, so the
/// change (and any password in it) is never stored outside the form.
class FormHost {
  FormHost({required this.onEdited});

  final VoidCallback onEdited;
  RbacChange? Function() build = _noChange;
  VoidCallback clearSecrets = _noop;

  static RbacChange? _noChange() => null;
  static void _noop() {}
}

class IdentityFields {
  const IdentityFields({this.host = false, this.database = false});

  final bool host;
  final bool database;
}

class AttributeRow {
  AttributeRow(
    String key,
    String value, {
    this.readOnly = false,
    this.isNew = false,
  }) : key = TextEditingController(text: key),
       value = TextEditingController(text: value),
       initial = value;

  final TextEditingController key;
  final TextEditingController value;
  final String initial;
  final bool readOnly;
  final bool isNew;

  bool get changed =>
      key.text.trim().isNotEmpty &&
      (isNew ? value.text.isNotEmpty : value.text != initial);

  void dispose() {
    key.dispose();
    value.dispose();
  }
}

class AttributeRows {
  AttributeRows([List<PrincipalAttribute> initial = const []])
    : rows = [
        for (final a in initial)
          AttributeRow(a.key, a.value, readOnly: attributeSpec(a.key).readOnly),
      ];

  final List<AttributeRow> rows;

  bool get isNotEmpty => rows.isNotEmpty;

  List<PrincipalAttribute> changedAttributes() => [
    for (final r in rows)
      if (!r.readOnly && r.changed)
        PrincipalAttribute(r.key.text.trim(), r.value.text),
  ];

  void dispose() {
    for (final r in rows) {
      r.dispose();
    }
  }
}
