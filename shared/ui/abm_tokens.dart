import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ABM redesign tokens — the ONE visual language (Phase 2+).
///
/// This is the single place raw colour/size values are allowed to live. Every
/// redesigned widget and screen reads from here instead of hard-coding values,
/// so the look stays consistent and a future dark mode only has to swap this file.
///
/// It is intentionally independent of the legacy `core/theme` (ColorPalette /
/// DM Sans), which stays untouched until the final phase so screens not yet
/// redesigned keep rendering correctly.
class AbmTokens {
  AbmTokens._();

  // ── Colour ────────────────────────────────────────────────────────────────
  /// Every screen background.
  static const Color canvas = Color(0xFFFFFFFF);

  /// Soft fill for search, chips, inputs, skeleton blocks.
  static const Color fill = Color(0xFFF2F4F3);

  /// 1px line that separates rows/sections instead of boxes.
  static const Color hairline = Color(0xFFE6E8E7);

  /// Primary / secondary text.
  static const Color ink = Color(0xFF0F1412);
  static const Color muted = Color(0xFF6B7280);

  /// Brand green — brand surfaces and the primary action.
  static const Color brand = Color(0xFF1B3D2F);

  /// Gold — rings, unread dots, highlight icons. Never small text on white.
  static const Color gold = Color(0xFFB8860B);

  /// Status.
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFB45309);
  static const Color danger = Color(0xFFD32F2F);

  /// Subtle brand/gold fills (chips, selected states) — used sparingly.
  static const Color brandSoft = Color(0x1A1B3D2F); // brand @ ~10%
  static const Color goldSoft = Color(0x1AB8860B); // gold @ ~10%
  static const Color successSoft = Color(0x1A2E7D32);
  static const Color warningSoft = Color(0x1AB45309);
  static const Color dangerSoft = Color(0x1AD32F2F);

  /// White used on brand surfaces.
  static const Color onBrand = Color(0xFFFFFFFF);

  // ── Spacing (screen edge = s16) ─────────────────────────────────────────────
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s24 = 24;
  static const double s32 = 32;

  /// Standard screen horizontal padding.
  static const EdgeInsets screenPad = EdgeInsets.symmetric(horizontal: s16);

  // ── Radius ──────────────────────────────────────────────────────────────────
  static const double r8 = 8; // buttons, inputs, images
  static const double r12 = 12; // rare cards
  static const double r20 = 20; // sheet top
  static const double rFull = 999; // avatars, chips

  static const BorderRadius br8 = BorderRadius.all(Radius.circular(r8));
  static const BorderRadius br12 = BorderRadius.all(Radius.circular(r12));
  static const BorderRadius brFull = BorderRadius.all(Radius.circular(rFull));

  // ── Layout rails ────────────────────────────────────────────────────────────
  static const double topBar = 52; // mobile top bar height
  static const double desktopTopBar = 56;
  static const double sidebar = 240; // desktop sidebar
  static const double rail = 72; // tablet icon rail / collapsed sidebar
  static const double rowMin = 48; // minimum touch target / table row base
  static const double tableRow = 44; // dense desktop table row
  static const double contentWide = 1200; // dashboards / tables
  static const double contentForm = 720; // forms / reading

  // ── Motion ──────────────────────────────────────────────────────────────────
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration med = Duration(milliseconds: 220);
  static const Curve ease = Curves.easeOut;

  // ── Hairline helpers ──────────────────────────────────────────────────────────
  static const BorderSide hairSide = BorderSide(color: hairline, width: 1);
  static const Border hairTop = Border(top: hairSide);
  static const Border hairBottom = Border(bottom: hairSide);
  static Border hairAll = Border.all(color: hairline, width: 1);

  /// The only allowed shadow — sheets and menus.
  static List<BoxShadow> get sheetShadow => const [
        BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, -4)),
      ];
}

/// Type scale — Inter for UI, Amiri as fallback for Arabic glyphs. DM Sans dropped.
///
/// Styles default to [AbmTokens.ink]; use `.copyWith(color: …)` to recolour.
class AbmType {
  AbmType._();

  static const List<String> _arabicFallback = ['Amiri'];

  static TextStyle _inter(double size, FontWeight weight, Color color) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.3,
      ).copyWith(fontFamilyFallback: _arabicFallback);

  /// 22/700 — screen titles.
  static TextStyle get title => _inter(22, FontWeight.w700, AbmTokens.ink);

  /// 16/700 — section headings.
  static TextStyle get section => _inter(16, FontWeight.w700, AbmTokens.ink);

  /// 15/600 — names, list titles, emphasis.
  static TextStyle get name => _inter(15, FontWeight.w600, AbmTokens.ink);

  /// 15/400 — body.
  static TextStyle get body => _inter(15, FontWeight.w400, AbmTokens.ink);

  /// 13/400 — secondary text (defaults to muted).
  static TextStyle get secondary => _inter(13, FontWeight.w400, AbmTokens.muted);

  /// 12/500 — tiny labels / captions.
  static TextStyle get tiny => _inter(12, FontWeight.w500, AbmTokens.muted);

  /// 11/700 — badge numbers only.
  static TextStyle get badge => _inter(11, FontWeight.w700, AbmTokens.onBrand);

  /// Large number for dashboard/profile stats (28/700).
  static TextStyle get stat => _inter(28, FontWeight.w700, AbmTokens.ink);

  /// Pure Amiri, for large Arabic display (e.g. a Quran line) if needed later.
  static TextStyle amiri(double size, {FontWeight weight = FontWeight.w400, Color color = AbmTokens.ink}) =>
      TextStyle(fontFamily: 'Amiri', fontSize: size, fontWeight: weight, color: color, height: 1.4);
}
