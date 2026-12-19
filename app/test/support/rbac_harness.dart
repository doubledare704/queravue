import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/monitor/application/monitor_capabilities.dart';
import 'package:queravue/features/rbac/application/rbac_providers.dart';
import 'package:queravue/features/rbac/data/rbac_repository.dart';
import 'package:queravue/features/rbac/presentation/rbac_tab_view.dart';

import 'fake_rbac_repository.dart';

const rbacConnection = 'c1';

List<Override> rbacOverrides(
  FakeRbacRepository repo, {
  bool production = false,
  Set<String>? capabilities = const {'user_manager'},
}) => [
  rbacRepositoryProvider.overrideWithValue(repo),
  connectionCapabilitiesProvider(rbacConnection)
      .overrideWithValue(capabilities),
  connectionIsProductionProvider(rbacConnection).overrideWithValue(production),
];

ProviderContainer makeRbacContainer(
  FakeRbacRepository repo, {
  bool production = false,
  Set<String>? capabilities = const {'user_manager'},
  List<Override> extra = const [],
}) {
  final c = ProviderContainer(
    overrides: [
      ...rbacOverrides(
        repo,
        production: production,
        capabilities: capabilities,
      ),
      ...extra,
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Widget rbacApp(ProviderContainer container, {ThemeData? theme}) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: theme,
        home: const Scaffold(body: RbacTabView(connectionId: rbacConnection)),
      ),
    );

Future<ProviderContainer> pumpRbac(
  WidgetTester tester,
  FakeRbacRepository repo, {
  bool production = false,
  ThemeData? theme,
  Size size = const Size(1200, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = makeRbacContainer(
    repo,
    production: production,
    extra: [rbacSessionIdProvider(rbacConnection).overrideWithValue('s1')],
  );
  await tester.pumpWidget(rbacApp(container, theme: theme));
  await tester.pumpAndSettle();
  return container;
}
