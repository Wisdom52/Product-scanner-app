import 'package:flutter/material.dart';

/// App color palette — StockPulse unified design system.
/// Primary = Deep Emerald (#0F766E), Accent = Mint (#14B8A6)
class AppColors {
  // ── StockPulse Design System (DESIGN.md) ──────────────────────────────────
  static const Color emeraldPrimary     = Color(0xFF0F766E); // Deep Emerald Primary
  static const Color emeraldDark        = Color(0xFF005C55); // Deep Teal
  static const Color mintAccent         = Color(0xFF14B8A6); // Mint Accent
  static const Color onPrimaryContainer = Color(0xFFA3FAEF); // Mint Light
  static const Color slateCharcoal      = Color(0xFF0F172A);
  static const Color slateBorder        = Color(0xFFCBD5E1);

  // ── Admin (Coral) Brand ──────────────────────────────────────────────────
  static const Color adminPrimary = Color(0xFFFF6B4A);
  static const Color adminDark    = Color(0xFFD94E2E);
  static const Color adminBg      = Color(0xFFFFF5F3);
  static const Color adminBgLight = Color(0xFFFFF1EE);

  // ── Shop (StockPulse Deep Emerald) Brand ─────────────────────────────────
  static const Color shopPrimary  = emeraldPrimary; // Color(0xFF0F766E)
  static const Color shopDark     = emeraldDark;    // Color(0xFF005C55)
  static const Color shopBg       = Color(0xFFF0FDFA);
  static const Color shopBgLight  = Color(0xFFE6FFFA);

  // ── Semantic alias (unified StockPulse Deep Emerald) ────────────────────
  static const Color primary           = emeraldPrimary;
  static const Color primaryDark       = emeraldDark;
  static const Color secondary         = shopPrimary;
  static const Color secondaryContainer = Color(0xFF6063EE);

  // ── Accent ───────────────────────────────────────────────────────────────
  static const Color amber    = Color(0xFFF59E0B);
  static const Color amberDark= Color(0xFFD78900);
  static const Color green    = Color(0xFF059669);
  static const Color greenBg  = Color(0xFFECFDF5);

  // ── Surfaces & Backgrounds ───────────────────────────────────────────────
  static const Color background           = Color(0xFFF8F9FC);
  static const Color surface              = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow  = Color(0xFFF8FAFC);
  static const Color surfaceContainerHigh = Color(0xFFE8ECF4);

  // ── Borders ──────────────────────────────────────────────────────────────
  static const Color borderSubtle  = Color(0xFFF1F5F9);
  static const Color borderDefault = Color(0xFFE2E8F0);
  static const Color borderMedium  = Color(0xFFCBD5E1);

  // ── Typography ───────────────────────────────────────────────────────────
  static const Color textPrimary   = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted     = Color(0xFF94A3B8);

  // ── Status Tags ──────────────────────────────────────────────────────────
  static const Color tagCoralBg   = Color(0xFFFFF1EE);
  static const Color tagCoralText = Color(0xFFFF6B4A);

  static const Color tagAmberBg   = Color(0xFFFEF3C7);
  static const Color tagAmberText = Color(0xFFB45309);

  static const Color tagOrangeBg  = Color(0xFFFFF7ED);
  static const Color tagOrangeText= Color(0xFFC2410C);

  static const Color tagVioletBg  = Color(0xFFEEF2FF);
  static const Color tagVioletText= Color(0xFF4648D4);

  static const Color tagGreenBg   = Color(0xFFECFDF5);
  static const Color tagGreenText = Color(0xFF059669);

  static const Color tagRedBg     = Color(0xFFFFE4E6);
  static const Color tagRedText   = Color(0xFFBE123C);

  // ── Error ────────────────────────────────────────────────────────────────
  static const Color error   = Color(0xFFDC2626);
  static const Color errorBg = Color(0xFFFFE4E6);

  // ── Legacy aliases kept for backward compat ──────────────────────────────
  static const Color tertiary          = amber;
  static const Color tertiaryContainer = amberDark;
}
