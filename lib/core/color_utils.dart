import 'package:flutter/material.dart';

/// Shared hex color parser (eliminating duplicated `_parseColor` copies across screens).
Color parseHexColor(String? hexString, {Color fallback = const Color(0xFF6366F1)}) {
  if (hexString == null || hexString.trim().isEmpty) return fallback;
  try {
    var clean = hexString.trim().replaceFirst('#', '');
    if (clean.length == 3) {
      clean = clean.split('').map((c) => '$c$c').join();
    }
    if (clean.length == 6) {
      clean = 'FF$clean';
    }
    if (clean.length != 8) return fallback;
    return Color(int.parse(clean, radix: 16));
  } catch (_) {
    return fallback;
  }
}
