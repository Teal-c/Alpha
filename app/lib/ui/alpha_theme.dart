import 'package:material_ui/material_ui.dart';

/// Black, white and one colour, with greys in between. The colour is that of
/// the open profile, coral before one opens: it is for what plays and what is
/// chosen, and a shape or a word always says which.
abstract final class Tone {
  static const ground = Color(0xFF0E1013);
  static const panel = Color(0xFF181B1F);
  static const raised = Color(0xFF25292F);
  static const line = Color(0xFF3A4048);
  static const coral = Color(0xFFFF3355);
  static const text = Color(0xFFECE9E4);
  static const soft = Color(0xFF9BA2AC);

  /// Where the arrows are: always the same, on every screen.
  static const lit = text;
  static const onLit = ground;

  /// What went wrong, whatever the colour of the profile.
  static const wrong = coral;

  static Color _accent = coral;
  static Color get accent => _accent;
  static Color get onAccent => over(_accent);

  /// What can be read over [color]: coral is the only dark one.
  static Color over(Color color) =>
      color == coral ? const Color(0xFFFFFFFF) : onLit;

  /// The profile [tone] colours all of Alpha. Null when none is open.
  ///
  /// The colour is read all over the pages, constant ones included: all that
  /// is on the screen is drawn again, and nothing is closed. Not [drawn] yet,
  /// there is nothing to draw again.
  static void wear(int? tone, {bool drawn = true}) {
    final color = tone == null ? coral : profileTone(tone);
    if (color == _accent) return;
    _accent = color;
    if (!drawn) return;
    void draw(Element element) {
      element
        ..markNeedsBuild()
        ..visitChildren(draw);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(draw);
  }
}

/// The colours of the profiles, the same in the pages of the account.
const profileTones = [
  (name: 'Corail', color: Tone.coral),
  (name: 'Bleu', color: Color(0xFF7FB4E6)),
  (name: 'Vert', color: Color(0xFF8FCF9B)),
  (name: 'Rose', color: Color(0xFFE59AB5)),
  (name: 'Violet', color: Color(0xFFB9A5EE)),
  (name: 'Jaune', color: Color(0xFFE3CD6B)),
];

/// A newer version may know more of them.
Color profileTone(int tone) => profileTones[tone % profileTones.length].color;

/// Every panel slides at the same pace, the picture included.
const slideTime = Duration(milliseconds: 200);
const slideCurve = Curves.easeOutCubic;

ThemeData alphaTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Tone.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: Tone.accent,
    onPrimary: Tone.onAccent,
    surface: Tone.panel,
    onSurface: Tone.text,
    onSurfaceVariant: Tone.soft,
    outline: Tone.line,
    error: Tone.wrong,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Tone.ground,
    fontFamily: 'Segoe UI',
    focusColor: Tone.lit.withValues(alpha: 0.2),
    filledButtonTheme: FilledButtonThemeData(style: _chosen),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _chosen),
    textButtonTheme: TextButtonThemeData(style: _chosen),
    segmentedButtonTheme: SegmentedButtonThemeData(style: _segments),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: Tone.raised,
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
      textStyle: TextStyle(fontSize: 14, color: Tone.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Tone.raised,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Tone.lit, width: 2),
      ),
    ),
  );
}

/// Without a mouse, the button that will answer must stand out from afar. Any
/// other state keeps the look of its kind.
final _chosen = ButtonStyle(
  backgroundColor: _whenChosen(Tone.lit),
  foregroundColor: _whenChosen(Tone.onLit),
);

final _segments = ButtonStyle(
  backgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.focused)
        ? Tone.lit
        : states.contains(WidgetState.selected)
            ? Tone.accent.withValues(alpha: 0.3)
            : null,
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (states) =>
        states.contains(WidgetState.focused) ? Tone.onLit : Tone.text,
  ),
);

WidgetStateProperty<Color?> _whenChosen(Color color) =>
    WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused) ? color : null,
    );
