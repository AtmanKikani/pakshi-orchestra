import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class Pk {
  static const bg = Color(0xFF0F1A16);
  static const bgDeep = Color(0xFF0A120F);
  static const surface = Color(0xFF182722);
  static const surfaceHi = Color(0xFF1D3029);
  static const surfaceLo = Color(0xFF141F1B);
  static const avatar = Color(0xFF2A4038);
  static const border = Color(0xFF22352D);
  static const borderHi = Color(0xFF3A5248);
  static const text = Color(0xFFEAF2EC);
  static const muted = Color(0xFF9FB5AA);
  static const faint = Color(0xFF5E7268);
  static const accent = Color(0xFFF2B84B);
  static const teal = Color(0xFF6FC3B2);
  static const coral = Color(0xFFF0A090);
  static const record = Color(0xFFF07A6A);

  static const roleColors = {
    'percussion': Color(0xFFF2B84B),
    'bass': Color(0xFF8FB2F5),
    'melody': Color(0xFF6FC3B2),
    'texture': Color(0xFFD3A6F0),
  };
  static Color role(String family) => roleColors[family] ?? faint;

  static const fitColors = {
    'Natural fit': Color(0xFF6FC3B2),
    'Works': Color(0xFFC9D8CF),
    'Experimental': Color(0xFFF0A090),
  };

  static TextStyle display(double size) =>
      GoogleFonts.spaceGrotesk(fontSize: size, fontWeight: FontWeight.w700, color: text, height: 1.1);

  static ThemeData theme() {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: accent, secondary: teal, surface: surface, onPrimary: bg),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(bodyColor: text, displayColor: text),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      ),
      sliderTheme: const SliderThemeData(activeTrackColor: accent, thumbColor: accent, inactiveTrackColor: avatar),
      snackBarTheme: const SnackBarThemeData(backgroundColor: surfaceHi, contentTextStyle: TextStyle(color: text)),
    );
  }
}

String familyOfRole(String role) => role.toLowerCase();

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
