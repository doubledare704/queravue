import 'package:flutter/material.dart';

import 'app.dart';

const _variant = String.fromEnvironment('VARIANT', defaultValue: 'own');
const _kind = String.fromEnvironment('KIND', defaultValue: 'line');

void main() {
  runApp(SpikeApp(controller: SpikeController(Variant.values.byName(_variant), ChartKind.values.byName(_kind))));
}
