import 'package:flutter/material.dart';

/// A dark "dashboard at night" palette. The product is a car DRL strip that
/// crossfades between cool white and amber, so those two are the accent poles;
/// everything else stays near-black and quiet so the live light preview reads.
class AppTheme {
  static const Color bg = Color(0xFF0B0D10);
  static const Color surface = Color(0xFF15181D);
  static const Color surfaceHigh = Color(0xFF1E232A);
  static const Color hairline = Color(0xFF2A3038);
  static const Color textPrimary = Color(0xFFF2F4F7);
  static const Color textMuted = Color(0xFF8A929C);

  // The two channels of the strip.
  static const Color white = Color(0xFFFFFFFF);
  static const Color amber = Color(0xFFFEDD08);
  static const Color warm = Color(0xFFFFF2A3);

  static const Color danger = Color(0xFFEA7588); // flow-active accent in original
  static const Color ok = Color(0xFF38D39F);

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(
        surface: surface,
        primary: amber,
        secondary: white,
        error: danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
        fontFamily: 'Roboto',
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: false,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        trackHeight: 6,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
    );
  }
}
