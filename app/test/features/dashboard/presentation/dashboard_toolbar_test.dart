import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/dashboard/application/dashboard_controller.dart';
import 'package:queravue/features/dashboard/application/refresh_scheduler.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/presentation/dashboard_toolbar.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';

void main() {
  testWidgets('shows the production floor instead of a lower saved interval', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: DashboardToolbar(
              tab: EditorTab(id: 'd', connectionId: '', title: 'Dash'),
              state: DashboardState(
                dashboard: Dashboard(refreshIntervalSeconds: 5),
              ),
              refresh: RefreshSchedulerState(
                hasProductionTiles: true,
                minRefreshSeconds: 15,
              ),
              onAddTile: () {},
              onRefreshAll: () {},
              onSave: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('Production · 15s min'), findsOneWidget);
    final picker = tester.widget<DropdownButton<int>>(
      find.byKey(const Key('dashboard-refresh-interval')),
    );
    expect(picker.value, 15);
    expect(picker.items!.map((i) => i.value), isNot(contains(5)));
  });
}
