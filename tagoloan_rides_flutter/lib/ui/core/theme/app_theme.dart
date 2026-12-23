import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../data/models/models.dart';
import '../../../data/services/server_config.dart';

class BrandColors {
  BrandColors._();

  static const Color primary = Color(0xFF1438F5);
  static const Color primaryGlow = Color(0xFF3B82F6);
  static const Color navy = Color(0xFF071138);
  static const Color deepSpace = Color(0xFF04091E);
  static const Color sky = Color(0xFF38BDF8);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFEF4444);
  static const Color violet = Color(0xFF7C3AED);
  static const Color lightBg = Color(0xFFF3F6FC);
  static const Color darkBg = Color(0xFF04091A);
  static const Color darkSurface = Color(0xFF0C1530);
  static const Color darkElevated = Color(0xFF132046);
  static const Color darkBorder = Color(0xFF1E2D56);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [deepSpace, navy, Color(0xFF102A9C)],
  );

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, Color(0xFF2563EB)],
  );
}

class AppTheme {
  AppTheme._();

  /// Font fallback chain backed by Plus Jakarta Sans + system sans-serif so `₱` (U+20B1)
  /// NEVER renders as a missing-glyph `[X]` box on any Android OEM (Xiaomi, Samsung, Oppo, etc.).
  static const List<String> pesoFontFallback = [
    'Roboto',
    'Noto Sans',
    'Segoe UI',
    'Arial',
    'sans-serif',
  ];

  static TextStyle? _withPeso(TextStyle? style) =>
      style?.copyWith(fontFamilyFallback: pesoFontFallback);

  /// Tabular numeric style using Plus Jakarta Sans (which natively includes `₱` U+20B1)
  /// so prices, balances, and receipt numbers align cleanly with zero missing-glyph boxes.
  static TextStyle monoStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ).copyWith(fontFamilyFallback: pesoFontFallback);
  }

  static TextStyle displayStyle({
    double fontSize = 24,
    FontWeight fontWeight = FontWeight.w800,
    Color? color,
    double letterSpacing = -0.5,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
    ).copyWith(fontFamilyFallback: pesoFontFallback);
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: BrandColors.primary,
        primary: BrandColors.primary,
        secondary: BrandColors.navy,
        surface: Colors.white,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: BrandColors.lightBg,
    );
    return _customize(base, isDark: false);
  }

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: BrandColors.primary,
        primary: BrandColors.primaryGlow,
        secondary: BrandColors.sky,
        surface: BrandColors.darkSurface,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: BrandColors.darkBg,
    );
    return _customize(base, isDark: true);
  }

  static ThemeData _customize(ThemeData base, {required bool isDark}) {
    final borderColor = isDark
        ? BrandColors.darkBorder
        : const Color(0xFFE2E8F5);
    // Use Plus Jakarta Sans across the entire TextTheme because it natively contains
    // the Philippine Peso glyph (`₱`, U+20B1), preventing missing-glyph boxes on Android.
    final rawTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).copyWith(
      headlineLarge: GoogleFonts.plusJakartaSans(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        color: isDark ? Colors.white : BrandColors.navy,
      ),
      headlineMedium: GoogleFonts.plusJakartaSans(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: isDark ? Colors.white : BrandColors.navy,
      ),
      titleLarge: GoogleFonts.plusJakartaSans(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: isDark ? Colors.white : BrandColors.navy,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontWeight: FontWeight.w700,
        color: isDark ? Colors.white : BrandColors.navy,
      ),
    );
    final textTheme = TextTheme(
      displayLarge: _withPeso(rawTheme.displayLarge),
      displayMedium: _withPeso(rawTheme.displayMedium),
      displaySmall: _withPeso(rawTheme.displaySmall),
      headlineLarge: _withPeso(rawTheme.headlineLarge),
      headlineMedium: _withPeso(rawTheme.headlineMedium),
      headlineSmall: _withPeso(rawTheme.headlineSmall),
      titleLarge: _withPeso(rawTheme.titleLarge),
      titleMedium: _withPeso(rawTheme.titleMedium),
      titleSmall: _withPeso(rawTheme.titleSmall),
      bodyLarge: _withPeso(rawTheme.bodyLarge),
      bodyMedium: _withPeso(rawTheme.bodyMedium),
      bodySmall: _withPeso(rawTheme.bodySmall),
      labelLarge: _withPeso(rawTheme.labelLarge),
      labelMedium: _withPeso(rawTheme.labelMedium),
      labelSmall: _withPeso(rawTheme.labelSmall),
    );

    return base.copyWith(
      textTheme: textTheme,
      cardTheme: CardThemeData(
        color: isDark ? BrandColors.darkSurface : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: borderColor),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? BrandColors.darkElevated : const Color(0xFFF6F8FD),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: BrandColors.primary, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BrandColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ).copyWith(fontFamilyFallback: pesoFontFallback),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: BorderSide(color: borderColor),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ).copyWith(fontFamilyFallback: pesoFontFallback),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark
            ? BrandColors.darkSurface.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.94),
        foregroundColor: isDark ? Colors.white : BrandColors.navy,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
    );
  }
}

/// Renders either a bundled Flutter asset (mapped from backend seed URLs) or a network image.
class BrandImage extends StatelessWidget {
  const BrandImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallbackIcon = Icons.directions_car_rounded,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final resolved = resolveLocalAssetPath(url);
    Widget child;
    if (resolved.startsWith('assets/')) {
      child = Image.asset(
        resolved,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    } else if (url.startsWith('data:image/')) {
      try {
        final base64Part = url.split(',').last;
        child = Image.memory(
          base64Decode(base64Part),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => _fallback(context),
        );
      } catch (_) {
        child = _fallback(context);
      }
    } else if (url.startsWith('/uploads/')) {
      final fullUrl = '${ServerConfig.defaultBaseUrl()}$url';
      child = Image.network(
        fullUrl,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    } else if (resolved.startsWith('http://') ||
        resolved.startsWith('https://')) {
      child = Image.network(
        resolved,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(context),
      );
    } else {
      child = _fallback(context);
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: child);
    }
    return child;
  }

  Widget _fallback(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.primaryContainer,
      alignment: Alignment.center,
      child: Icon(
        fallbackIcon,
        size: (height ?? 40) * 0.45,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  static Color colorForStatus(String raw) {
    final s = raw.toLowerCase();
    if (s == 'completed' ||
        s == 'approved' ||
        s == 'paid' ||
        s == 'active' ||
        s == 'resolved' ||
        s == 'online' ||
        s == 'booked' ||
        s == 'delivered' ||
        s == 'verified' ||
        s == 'official_rider') {
      return BrandColors.emerald;
    }
    if (s == 'cancelled' ||
        s == 'rejected' ||
        s == 'suspended' ||
        s == 'failed' ||
        s == 'failed_purchase' ||
        s == 'unable_to_complete' ||
        s == 'refunded' ||
        s == 'sos') {
      return BrandColors.rose;
    }
    if (s == 'searching' ||
        s == 'searching_for_rider' ||
        s == 'waiting_for_customer_approval' ||
        s == 'pending' ||
        s == 'pending_request' ||
        s == 'pending_gateway' ||
        s == 'needs_documents' ||
        s == 'investigating' ||
        s == 'open') {
      return BrandColors.amber;
    }
    return BrandColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final c = color ?? colorForStatus(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.34)),
      ),
      child: Text(
        label.replaceAll('_', ' ').toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: c,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.45,
        ),
      ),
    );
  }
}
