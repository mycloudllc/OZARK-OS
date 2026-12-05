import 'dart:math' as math;

import 'package:flutter/material.dart';

/// One set of the app's colours: dark or light.
class OzarkPalette {
  final Brightness brightness;
  final Color background, card, cardHigh, line, text, muted, accent, accentSoft, onAccentSoft;
  const OzarkPalette({
    required this.brightness,
    required this.background,
    required this.card,
    required this.cardHigh,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentSoft,
    required this.onAccentSoft,
  });
}

/// The app's look: rounded cards, one mint accent, dark or light.
///
/// Screens read colours as `Ozark.card` and so on: those follow the palette in
/// use, which MaterialApp's builder sets from the theme (main.dart) before
/// anything below it builds. Widgets that read them depend on Theme (they call
/// Theme.of), so they rebuild when it changes.
class Ozark {
  static const dark = OzarkPalette(
    brightness: Brightness.dark,
    background: Color(0xFF121418),
    card: Color(0xFF1D2026),
    cardHigh: Color(0xFF272B32),
    line: Color(0xFF30353D),
    text: Color(0xFFF2F4F7),
    muted: Color(0xFF8B919B),
    accent: Color(0xFF3DDC97),  // swap for the brand orange (0xFFC8602B) to taste
    accentSoft: Color(0xFF173B2C),
    onAccentSoft: Color(0xFF3DDC97),
  );
  static const light = OzarkPalette(
    brightness: Brightness.light,
    background: Color(0xFFF2F4F7),
    card: Color(0xFFFFFFFF),
    cardHigh: Color(0xFFE8ECF1),
    line: Color(0xFFD9DEE5),
    text: Color(0xFF12161C),
    muted: Color(0xFF6B7380),
    accent: Color(0xFF12A86B),  // a deeper mint: readable on white
    accentSoft: Color(0xFFD5F3E6),
    onAccentSoft: Color(0xFF0B5E3C),
  );

  static OzarkPalette _p = dark;
  static OzarkPalette get palette => _p;
  /// The palette for [brightness] (MaterialApp's builder calls this)
  static void use(Brightness brightness) => _p = brightness == Brightness.dark ? dark : light;

  static Color get background => _p.background;
  static Color get card => _p.card;
  static Color get cardHigh => _p.cardHigh;
  static Color get line => _p.line;
  static Color get text => _p.text;
  static Color get muted => _p.muted;
  static Color get accent => _p.accent;
  static bool get isDark => _p.brightness == Brightness.dark;

  // The same in both
  static const onAccent = Color(0xFF07150F);
  static const danger = Color(0xFFF04848);
  static const warning = Color(0xFFF2A51A);
  static const radius = 22.0;

  static final ThemeData darkTheme = _build(dark);
  static final ThemeData lightTheme = _build(light);

  static ThemeData _build(OzarkPalette p) {
    final isDark = p.brightness == Brightness.dark;
    final scheme = (isDark ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
      primary: p.accent,
      onPrimary: onAccent,
      primaryContainer: p.accentSoft,
      onPrimaryContainer: p.onAccentSoft,
      secondary: p.accent,
      onSecondary: onAccent,
      secondaryContainer: p.cardHigh,
      onSecondaryContainer: p.text,
      surface: p.background,
      onSurface: p.text,
      onSurfaceVariant: p.muted,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.card,
      surfaceContainer: p.card,
      surfaceContainerHigh: p.cardHigh,
      surfaceContainerHighest: p.cardHigh,
      outline: p.line,
      outlineVariant: p.line,
      error: danger,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: p.brightness);
    final type = base.textTheme.apply(bodyColor: p.text, displayColor: p.text);
    const pill = StadiumBorder();
    return base.copyWith(
      scaffoldBackgroundColor: p.background,
      textTheme: type.copyWith(
        displayMedium: type.displayMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -1.5),
        headlineMedium: type.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
        headlineSmall: type.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleLarge: type.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        titleSmall: type.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        labelMedium: type.labelMedium?.copyWith(color: p.muted),
        bodySmall: type.bodySmall?.copyWith(color: p.muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text),
      ),
      cardTheme: CardTheme(
        color: p.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(radius))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: onAccent,
          disabledBackgroundColor: p.cardHigh,
          shape: pill,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.line),
          shape: pill,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.accent, shape: pill)),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: p.text)),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: p.card,
          foregroundColor: p.muted,
          selectedBackgroundColor: p.accent,
          selectedForegroundColor: onAccent,
          side: const BorderSide(color: Colors.transparent),
          shape: pill,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: p.cardHigh,
        selectedColor: p.accent,
        side: BorderSide.none,
        shape: pill,
        labelStyle: TextStyle(color: p.text, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(color: onAccent, fontWeight: FontWeight.w700),
        checkmarkColor: onAccent,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: p.accent,
        inactiveTrackColor: p.cardHigh,
        thumbColor: isDark ? p.text : p.accent,
        overlayColor: p.accent.withValues(alpha: 0.15),
        trackHeight: 6,
        valueIndicatorColor: p.cardHigh,
        valueIndicatorTextStyle: TextStyle(color: p.text),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? onAccent : (isDark ? p.muted : Colors.white)),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.accent : (isDark ? p.cardHigh : p.line)),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent, linearTrackColor: p.cardHigh),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? p.card : p.cardHigh,
        labelStyle: TextStyle(color: p.muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.accent, width: 1.5)),
      ),
      listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.text),
      dividerTheme: DividerThemeData(color: p.line, space: 1),
      dialogTheme: DialogTheme(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(radius))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? p.cardHigh : const Color(0xFF1D2026),
        contentTextStyle: TextStyle(color: isDark ? p.text : Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: s.contains(WidgetState.selected) ? p.text : p.muted,
            )),
        iconTheme: WidgetStateProperty.resolveWith(
            (s) => IconThemeData(color: s.contains(WidgetState.selected) ? onAccent : p.muted)),
      ),
    );
  }
}

/// A round button with an icon (the photo's top-corner buttons).
class IconChip extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? color;
  final double size;
  const IconChip({super.key, required this.icon, this.onTap, this.tooltip, this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    final chip = Material(
      color: Ozark.card,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.45, color: color ?? Ozark.text)),
      ),
    );
    return tooltip == null ? chip : Tooltip(message: tooltip!, child: chip);
  }
}

/// An icon in a rounded square, a big value and a small label under it.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color? color;
  const StatTile({super.key, required this.icon, required this.value, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, size: 20, color: color ?? Ozark.accent),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          Text(label, style: theme.textTheme.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    ]);
  }
}

/// A small rounded label: status, a warning, a count.
class Pill extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;  // the accent if not given
  const Pill({super.key, required this.text, this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    final color = this.color ?? Ozark.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(100)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 6)],
        Flexible(
          child: Text(text,
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12.5),
              overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

/// A ring that fills with [value] (0 to 1), whatever is given as [child] in the middle.
class Ring extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Widget? child;
  const Ring({super.key, required this.value, this.size = 180, this.stroke = 14, this.child});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        // Colours passed in: a light/dark change repaints it
        painter: _RingPainter(value.clamp(0, 1), stroke, Ozark.accent, Ozark.cardHigh),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final double stroke;
  final Color accent, track;
  _RingPainter(this.value, this.stroke, this.accent, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2 + 6);
    // Soft glow behind
    canvas.drawCircle(
      rect.center,
      size.width / 2 - stroke,
      Paint()
        ..shader = RadialGradient(colors: [accent.withValues(alpha: 0.18 * value + 0.04), Colors.transparent])
            .createShader(rect),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(arc, math.pi * 0.75, math.pi * 1.5, false, line);
    if (value > 0) {
      canvas.drawArc(arc, math.pi * 0.75, math.pi * 1.5 * value, false, line..color = accent);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.stroke != stroke || old.accent != accent || old.track != track;
}

/// A truck from above (a generic SUV outline, drawn: no picture).
class TruckTopView extends StatelessWidget {
  final double width;
  const TruckTopView({super.key, this.width = 150});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(width, width * 2.15),
        painter: _TruckPainter(Theme.of(context).brightness == Brightness.dark),
      );
}

class _TruckPainter extends CustomPainter {
  /// On a dark card: a deep shadow; on a light one, a soft shadow and an outline
  final bool dark;
  _TruckPainter(this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    RRect r(double l, double t, double rr, double b, double rad) =>
        RRect.fromLTRBR(l * w, t * h, rr * w, b * h, Radius.circular(rad * w));

    // Shadow
    canvas.drawRRect(
      r(0.06, 0.02, 0.94, 0.99, 0.28),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.45 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    // Wheels, peeking out at the sides
    final tire = Paint()..color = const Color(0xFF0B0C0E);
    for (final top in [0.15, 0.71]) {
      canvas.drawRRect(r(0.0, top, 0.14, top + 0.14, 0.06), tire);
      canvas.drawRRect(r(0.86, top, 1.0, top + 0.14, 0.06), tire);
    }
    // Mirrors
    final body = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFFBFC4CB), Color(0xFFF4F6F8), Color(0xFFF4F6F8), Color(0xFFBFC4CB)],
        stops: [0, 0.3, 0.7, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(r(0.0, 0.34, 0.12, 0.38, 0.03), body);
    canvas.drawRRect(r(0.88, 0.34, 1.0, 0.38, 0.03), body);
    // Body
    canvas.drawRRect(r(0.08, 0.02, 0.92, 0.98, 0.26), body);
    if (!dark) {
      canvas.drawRRect(
        r(0.08, 0.02, 0.92, 0.98, 0.26),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFAEB4BC),
      );
    }
    // Hood line
    final crease = Paint()
      ..color = const Color(0xFF9EA4AC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(0.32 * w, 0.06 * h), Offset(0.3 * w, 0.27 * h), crease);
    canvas.drawLine(Offset(0.68 * w, 0.06 * h), Offset(0.7 * w, 0.27 * h), crease);
    // Glass: windshield, roof, back window
    final glass = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A2F37), Color(0xFF13161A)],
      ).createShader(Offset.zero & size);
    final windshield = Path()
      ..moveTo(0.2 * w, 0.37 * h)
      ..quadraticBezierTo(0.5 * w, 0.27 * h, 0.8 * w, 0.37 * h)
      ..lineTo(0.74 * w, 0.44 * h)
      ..quadraticBezierTo(0.5 * w, 0.4 * h, 0.26 * w, 0.44 * h)
      ..close();
    canvas.drawPath(windshield, glass);
    canvas.drawRRect(r(0.24, 0.46, 0.76, 0.78, 0.1), glass);
    // Roof panel over the glass (a lighter centre: the roof seen from above)
    canvas.drawRRect(r(0.28, 0.47, 0.72, 0.76, 0.08), Paint()..color = const Color(0xFFE3E6EA));
    final back = Path()
      ..moveTo(0.26 * w, 0.8 * h)
      ..quadraticBezierTo(0.5 * w, 0.78 * h, 0.74 * w, 0.8 * h)
      ..lineTo(0.78 * w, 0.88 * h)
      ..quadraticBezierTo(0.5 * w, 0.91 * h, 0.22 * w, 0.88 * h)
      ..close();
    canvas.drawPath(back, glass);
    // Lights
    canvas.drawRRect(r(0.14, 0.025, 0.3, 0.04, 0.02), Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRRect(r(0.7, 0.025, 0.86, 0.04, 0.02), Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRRect(r(0.13, 0.955, 0.3, 0.97, 0.02), Paint()..color = const Color(0xFFE53935));
    canvas.drawRRect(r(0.7, 0.955, 0.87, 0.97, 0.02), Paint()..color = const Color(0xFFE53935));
  }

  @override
  bool shouldRepaint(_TruckPainter old) => old.dark != dark;
}

/// A row of 2–4 big options, one chosen: icon over label, so they fit side by
/// side on a phone (a segmented button with icons and labels doesn't).
class ChoiceTiles<T> extends StatelessWidget {
  final List<(T, IconData, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  const ChoiceTiles({super.key, required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    return Row(children: [
      for (var i = 0; i < options.length; i++) ...[
        if (i > 0) const SizedBox(width: 10),
        Expanded(
          child: () {
            final (value, icon, label) = options[i];
            final on = value == selected;
            return Semantics(
              selected: on,
              button: true,
              label: label,
              child: Material(
                color: on ? Ozark.accent : Ozark.cardHigh,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: on ? null : () => onChanged(value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 22, color: on ? Ozark.onAccent : Ozark.muted),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: on ? Ozark.onAccent : Ozark.text,
                            fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          }(),
        ),
      ],
    ]);
  }
}
