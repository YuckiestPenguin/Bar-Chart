import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Hand-lettered faces offered for the chart itself. Chrome (buttons, labels)
/// always stays in a neutral UI face — marker type is for the music.
///
/// The trade-off to know about: none of these ship tabular figures, so digit
/// widths differ. The chart renderer centres every numeral in a fixed-width
/// slot so bars can't jitter when a 1 becomes a 4.
enum ChartFont {
  justAnotherHand('Just Another Hand', 'Just Another Hand', 1.55,
      'Condensed marker. Narrow — fits four chords in a tight bar.'),
  caveatBrush('Caveat Brush', 'Caveat Brush', 1.00,
      'Round brush marker. Warm, with the most legible digits of the set.'),
  permanentMarker('Permanent Marker', 'Permanent Marker', 0.92,
      'Fat Sharpie. Loudest option; digits are chunky at small sizes.'),
  kalam('Kalam', 'Kalam', 1.00, 'Brush pen with real weights. Calm, very readable.'),
  sriracha('Sriracha', 'Sriracha', 0.96, 'Clean brush marker, slight forward lean.'),
  gochiHand('Gochi Hand', 'Gochi Hand', 1.05,
      'Blunt felt-tip. Rounder and friendlier than Permanent Marker.'),
  rockSalt('Rock Salt', 'Rock Salt', 0.80, 'Scrawled marker. Most "napkin", least legible.'),
  shadowsIntoLight('Shadows Into Light', 'Shadows Into Light', 1.20,
      'Light marker pen. Airy — best on the Paper theme.'),
  nanumPenScript('Nanum Pen Script', 'Nanum Pen Script', 1.30,
      'Thin pen script. Fast and loose, still legible.'),
  marckScript('Marck Script', 'Marck Script', 1.25,
      'Flowing brush script. The most calligraphic option here.'),
  architectsDaughter('Architects Daughter', 'Architects Daughter', 0.92,
      'Draftsman felt-tip. Even and tidy.'),
  amaticSC('Amatic SC', 'Amatic SC', 1.45,
      'Very condensed hand. Great for long section names.'),
  patrickHand('Patrick Hand', 'Patrick Hand', 1.00, 'Neat ballpoint hand. The quiet choice.');

  const ChartFont(this.label, this.family, this.scale, this.note);

  /// Display name in the picker.
  final String label;

  /// Google Fonts family name.
  final String family;

  /// Per-face optical size correction — these faces disagree wildly about
  /// what a given point size looks like.
  final double scale;

  /// One-line character note, shown in the picker.
  final String note;

  TextStyle style({
    required double size,
    Color? color,
    FontWeight? weight,
    double? height,
  }) =>
      GoogleFonts.getFont(
        family,
        fontSize: size * scale,
        color: color,
        fontWeight: weight,
        height: height,
      );
}

TextStyle uiFont({
  required double size,
  Color? color,
  FontWeight weight = FontWeight.w600,
  double letterSpacing = 0,
}) =>
    GoogleFonts.getFont(
      'Inter',
      fontSize: size,
      color: color,
      fontWeight: weight,
      letterSpacing: letterSpacing,
    );

/// Colour set for one look. Two ship: `paper` for daylight and `stage` for a
/// dark room, which is where charts actually get read.
class Palette {
  const Palette({
    required this.name,
    required this.isDark,
    required this.bg,
    required this.bgEdge,
    required this.card,
    required this.cardEdge,
    required this.ink,
    required this.inkSoft,
    required this.accent,
    required this.accentSoft,
    required this.marker,
    required this.warn,
    required this.grain,
  });

  final String name;
  final bool isDark;
  final Color bg;
  final Color bgEdge;
  final Color card;
  final Color cardEdge;
  final Color ink;
  final Color inkSoft;
  final Color accent; // current bar, live state
  final Color accentSoft;
  final Color marker; // section names — a second pen colour
  final Color warn; // bar whose beats don't sum
  final Color grain;

  static const paper = Palette(
    name: 'Paper',
    isDark: false,
    bg: Color(0xFFF4EEE2),
    bgEdge: Color(0xFFE6DCC8),
    card: Color(0xFFFCF9F2),
    cardEdge: Color(0xFFD9CEB8),
    ink: Color(0xFF23201C),
    inkSoft: Color(0xFF8A8071),
    accent: Color(0xFFC0442C),
    accentSoft: Color(0x1AC0442C),
    marker: Color(0xFF1F5F7A),
    warn: Color(0xFFD98A24),
    grain: Color(0x0F3A3226),
  );

  static const stage = Palette(
    name: 'Stage',
    isDark: true,
    bg: Color(0xFF15171B),
    bgEdge: Color(0xFF0C0E11),
    card: Color(0xFF1E2127),
    cardEdge: Color(0xFF2E333B),
    ink: Color(0xFFEFEAE0),
    inkSoft: Color(0xFF8B9099),
    accent: Color(0xFFF0A03A),
    accentSoft: Color(0x1FF0A03A),
    marker: Color(0xFF6FC2D8),
    warn: Color(0xFFE0743C),
    grain: Color(0x0AFFFFFF),
  );
}

/// Inherited access to the active palette + chart face.
class ChartLook extends InheritedWidget {
  const ChartLook({
    super.key,
    required this.palette,
    required this.font,
    required super.child,
  });

  final Palette palette;
  final ChartFont font;

  static ChartLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChartLook>()!;

  @override
  bool updateShouldNotify(ChartLook old) =>
      old.palette != palette || old.font != font;
}
