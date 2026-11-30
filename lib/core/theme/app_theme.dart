import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import 'design_tokens.dart';

abstract final class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: AppColors.cardBg,
      surface: AppColors.cardBg,
      onSurface: AppColors.textPrimary,
      primaryContainer: DesignColors.primaryLight,
      onPrimaryContainer: DesignColors.darkBg,
      error: DesignColors.hardRed,
      outlineVariant: DesignColors.border,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.lightBg,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DesignColors.cardBg,
        contentPadding: const EdgeInsets.all(DesignSpace.lg),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DesignRadius.control)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DesignRadius.control),
            borderSide: const BorderSide(color: DesignColors.border)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DesignRadius.control),
            borderSide:
                const BorderSide(color: DesignColors.primary, width: 2)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size(
                  DesignLayout.touchTarget, DesignLayout.touchTarget),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(DesignRadius.control)))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              minimumSize: const Size(
                  DesignLayout.touchTarget, DesignLayout.touchTarget))),
      dividerTheme: const DividerThemeData(
          color: DesignColors.border, space: DesignSpace.xl),
      textTheme: base.textTheme.copyWith(
        headlineLarge: const TextStyle(
            fontSize: DesignType.display,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary),
        headlineSmall: const TextStyle(
            fontSize: DesignType.heading,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary),
        titleLarge: const TextStyle(
            fontSize: DesignType.title,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary),
        titleMedium: const TextStyle(
            fontSize: DesignType.label,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary),
        bodyMedium: const TextStyle(
            fontSize: DesignType.body,
            height: 1.5,
            color: AppColors.textSecondary),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBg,
        foregroundColor: AppColors.textPrimary,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: DesignElevation.card,
        shadowColor: const Color(0x18000000),
        margin: EdgeInsets.zero,
        color: AppColors.cardBg,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignRadius.card)),
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize:
              const Size(DesignLayout.touchTarget, DesignLayout.touchTarget),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignRadius.control)),
          textStyle: const TextStyle(
              fontSize: DesignType.label, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: AppColors.cardBg,
        indicatorColor: AppColors.primaryLight,
        surfaceTintColor: AppColors.cardBg,
      ),
    );
  }
}
