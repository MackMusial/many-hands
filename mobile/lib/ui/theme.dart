// Colors come from the web app's src/theme.css, so both apps look related.
// Material 3 builds a full light and dark palette from one "seed" color.
import 'package:flutter/material.dart';

const brandGreen = Color(0xFF1F5E4E);
const brandGold = Color(0xFFF2C46B);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  var scheme = ColorScheme.fromSeed(seedColor: brandGreen, brightness: brightness);
  if (!dark) scheme = scheme.copyWith(primary: brandGreen);
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF161618) : const Color(0xFFF5F5F7),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: dark ? const Color(0xFF161618) : const Color(0xFFF5F5F7),
      scrolledUnderElevation: 1,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: dark ? const Color(0xFF242428) : Colors.white,
      shape: rounded,
      clipBehavior: Clip.antiAlias,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF242428) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    // 48 px tall buttons: easy to hit for everyone (accessibility guideline is 44+).
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: const StadiumBorder()),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: const StadiumBorder()),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 44))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// The web app's colored badge tones. Text always says the meaning too,
/// so nothing depends on color alone.
enum Tone { covered, thin, risk, orphan, open, todo, accent }

class ToneColors {
  const ToneColors(this.fg, this.bg);
  final Color fg;
  final Color bg;
}

ToneColors toneColors(BuildContext context, Tone tone) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  return switch (tone) {
    Tone.covered => dark ? const ToneColors(Color(0xFF8BE0B0), Color(0xFF17392A)) : const ToneColors(Color(0xFF1B6B43), Color(0xFFE3F3E8)),
    Tone.thin => dark ? const ToneColors(Color(0xFFF2C46B), Color(0xFF3B2D10)) : const ToneColors(Color(0xFF8A5300), Color(0xFFFDF0D5)),
    Tone.risk => dark ? const ToneColors(Color(0xFFFFA07C), Color(0xFF46200F)) : const ToneColors(Color(0xFFA6370B), Color(0xFFFCE5DA)),
    Tone.orphan => dark ? const ToneColors(Color(0xFFD6B0F2), Color(0xFF33213F)) : const ToneColors(Color(0xFF5E2F80), Color(0xFFF0E7F7)),
    Tone.open => dark ? const ToneColors(Color(0xFFA5C4F7), Color(0xFF1B2B46)) : const ToneColors(Color(0xFF284D8C), Color(0xFFE6EEFA)),
    Tone.todo => ToneColors(theme.colorScheme.onSurface, dark ? const Color(0xFF38383C) : const Color(0xFFECECF0)),
    Tone.accent => ToneColors(theme.colorScheme.onPrimaryContainer, theme.colorScheme.primaryContainer),
  };
}

/// Five avatar color pairs; each member always gets the same one.
ToneColors avatarColors(BuildContext context, String id) {
  const light = [
    ToneColors(Color(0xFF7A3410), Color(0xFFF9E1D0)),
    ToneColors(Color(0xFF1E4A73), Color(0xFFDCEBF7)),
    ToneColors(Color(0xFF2F5A1E), Color(0xFFE5F1DD)),
    ToneColors(Color(0xFF4F2C73), Color(0xFFEDE3F6)),
    ToneColors(Color(0xFF6B4A00), Color(0xFFFCEFC9)),
  ];
  const dark = [
    ToneColors(Color(0xFFF9D2B6), Color(0xFF4A2A17)),
    ToneColors(Color(0xFFC4DDF5), Color(0xFF17324D)),
    ToneColors(Color(0xFFCBE8B8), Color(0xFF1F3A16)),
    ToneColors(Color(0xFFE0CDF3), Color(0xFF35204D)),
    ToneColors(Color(0xFFF6E0A0), Color(0xFF3F3007)),
  ];
  final hash = id.codeUnits.fold<int>(0, (sum, c) => sum + c);
  final palette = Theme.of(context).brightness == Brightness.dark ? dark : light;
  return palette[hash % palette.length];
}
