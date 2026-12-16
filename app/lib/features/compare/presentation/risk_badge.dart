import 'package:material_ui/material_ui.dart';

import '../domain/compare_models.dart';

String riskLabel(ChangeRisk risk) => switch (risk) {
  ChangeRisk.safe => 'Safe',
  ChangeRisk.destructive => 'Destructive',
  ChangeRisk.lossy => 'Lossy',
  ChangeRisk.unsupported => 'Unsupported',
};

Color riskColor(ColorScheme cs, ChangeRisk risk) => switch (risk) {
  ChangeRisk.safe => Colors.green.shade700,
  ChangeRisk.destructive => cs.error,
  ChangeRisk.lossy => Colors.orange.shade800,
  ChangeRisk.unsupported => cs.outline,
};

class RiskBadge extends StatelessWidget {
  const RiskBadge(this.risk, {super.key});

  final ChangeRisk risk;

  @override
  Widget build(BuildContext context) {
    final color = riskColor(Theme.of(context).colorScheme, risk);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        riskLabel(risk),
        style: TextStyle(fontSize: 11, color: color),
      ),
    );
  }
}
