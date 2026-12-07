import 'package:material_ui/material_ui.dart';

ThemeData remoteTheme(Brightness brightness) {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF24665B),
      brightness: brightness,
    ),
  );
}
