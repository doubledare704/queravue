import 'package:material_ui/material_ui.dart';

const _seed = Colors.indigo;

final lightTheme = _theme(Brightness.light);

final darkTheme = _theme(Brightness.dark);

ThemeData _theme(Brightness brightness) {
  final seeded = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  // Views use outline for muted text too, and M3's default misses 4.5:1.
  final scheme = seeded.copyWith(
    outline: brightness == Brightness.light
        ? const Color(0xFF5E5D67)
        : const Color(0xFFACAAB4),
  );
  final focusRing = ButtonStyle(
    side: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? BorderSide(color: scheme.onSurface, width: 2)
          : null,
    ),
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    focusColor: scheme.primary.withValues(alpha: 0.24),
    textButtonTheme: TextButtonThemeData(style: focusRing),
    filledButtonTheme: FilledButtonThemeData(style: focusRing),
    outlinedButtonTheme: OutlinedButtonThemeData(style: focusRing),
    iconButtonTheme: IconButtonThemeData(style: focusRing),
  );
}

extension StatusColors on ColorScheme {
  Color get success => brightness == Brightness.dark
      ? const Color(0xFF81C784)
      : const Color(0xFF2E7D32);

  Color get warning => brightness == Brightness.dark
      ? const Color(0xFFFFCA28)
      : const Color(0xFF8A5A00);
}

/// A fixed row or toolbar height that grows with the user's text scale.
double scaledExtent(BuildContext context, double extent) =>
    MediaQuery.textScalerOf(context).scale(extent);
