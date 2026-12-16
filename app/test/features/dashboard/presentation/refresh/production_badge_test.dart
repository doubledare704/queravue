import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/dashboard/presentation/refresh/production_badge.dart';

void main() {
  testWidgets('renders dashboard production badge with min refresh', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProductionBadge())),
    );

    expect(find.text('Production · 15s min'), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
  });

  testWidgets('renders compact tile production badge', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProductionBadge(compact: true))),
    );

    expect(find.text('Production'), findsOneWidget);
    expect(find.text('Production · 15s min'), findsNothing);
  });
}
