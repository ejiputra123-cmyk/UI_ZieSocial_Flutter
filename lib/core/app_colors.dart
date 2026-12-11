import 'package:flutter/material.dart';

abstract final class AppColors {
  // Surface tiers
  static const Color surface = Color(0xFFFCF9F8);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF6F3F2);
  static const Color surfaceContainer = Color(0xFFF0EDED);
  static const Color surfaceContainerHighest = Color(0xFFE5E2E1);

  // Brand primary
  static const Color primary = Color(0xFF4D3BCE);
  static const Color primaryContainer = Color(0xFF6657E8);
  static const Color primaryFixed = Color(0xFFE4DFFF);
  static const Color onPrimary = Color(0xFFFFFFFF);

  // Text & neutral
  static const Color onSurface = Color(0xFF1C1B1B);
  static const Color onSurfaceVariant = Color(0xFF474554);
  static const Color secondary = Color(0xFF5E5D6C);

  // Status / semantic
  static const Color error = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color warning = Color(0xFFB45309);
  static const Color success = Color(0xFF15803D);
  static const Color successDeep = Color(0xFF006245);
}
