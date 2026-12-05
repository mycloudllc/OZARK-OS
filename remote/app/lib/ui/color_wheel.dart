import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';

/// A colour wheel: hue around the circle, saturation from white at the
/// centre to full at the edge (brightness is the light's own slider).
/// Tap or drag anywhere on it.
class ColorWheel extends StatelessWidget {
  final HSVColor color;
  final ValueChanged<HSVColor> onChanged;
  final ValueChanged<HSVColor>? onChangeEnd;
  final double size;
  const ColorWheel({super.key, required this.color, required this.onChanged, this.onChangeEnd, this.size = 260});

  HSVColor _at(Offset p) {
    final r = size / 2;
    final d = p - Offset(r, r);
    final hue = (math.atan2(d.dy, d.dx) * 180 / math.pi + 360) % 360;
    final sat = (d.distance / r).clamp(0.0, 1.0);
    return HSVColor.fromAHSV(1, hue, sat, 1);
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes (the marker's ring)
    final r = size / 2;
    final angle = color.hue * math.pi / 180;
    final marker = Offset(r + math.cos(angle) * color.saturation * r, r + math.sin(angle) * color.saturation * r);
    final shown = HSVColor.fromAHSV(1, color.hue, color.saturation, 1).toColor();
    return GestureDetector(
      onPanDown: (d) => onChanged(_at(d.localPosition)),
      onPanUpdate: (d) => onChanged(_at(d.localPosition)),
      onPanEnd: (_) => onChangeEnd?.call(color),
      onTapUp: (d) => onChangeEnd?.call(_at(d.localPosition)),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: _WheelPainter())),
          Positioned(
            left: marker.dx - 16,
            top: marker.dy - 16,
            child: IgnorePointer(
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: shown,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.shortestSide / 2;
    // Hue around (sweep starts at 3 o'clock, as atan2 does)
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const SweepGradient(colors: [
          Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF),
          Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000),
        ]).createShader(rect),
    );
    // White in the middle, fading out: saturation
    canvas.drawCircle(
      center,
      radius,
      Paint()..shader = const RadialGradient(colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)]).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The sheet with the wheel for one light zone: its main colour and the
/// second colour some patterns use. The lights follow while dragging.
Future<void> showColorSheet(BuildContext context, {required String zone, required String title, required Map<String, dynamic> look}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Ozark.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _ColorSheet(zone: zone, title: title, look: look),
  );
}

class _ColorSheet extends StatefulWidget {
  final String zone;
  final String title;
  final Map<String, dynamic> look;
  const _ColorSheet({required this.zone, required this.title, required this.look});
  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  String _which = 'color';  // or 'color2'
  late HSVColor _color, _color2;
  // While dragging: at most one update this often, and the last one at the end
  static const _every = Duration(milliseconds: 150);
  DateTime _sentAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _pending;

  @override
  void initState() {
    super.initState();
    _color = _hsv(widget.look['color'], Colors.white);
    _color2 = _hsv(widget.look['color2'], const Color(0xFF0078FF));
  }

  /// The wheel shows hue and saturation at full brightness
  static HSVColor _hsv(Object? hex, Color fallback) {
    final c = HSVColor.fromColor(parseColor(hex, fallback));
    return HSVColor.fromAHSV(1, c.hue, c.saturation, 1);
  }

  HSVColor get _current => _which == 'color' ? _color : _color2;

  void _send({bool now = false}) {
    final radio = RadioScope.read(context);
    final key = _which;
    final hex = colorHex(_current.toColor());
    final pattern = asInt(widget.look['pattern']);
    void go() {
      _sentAt = DateTime.now();
      radio.call('lighting.set', {
        'zone': widget.zone,
        // Off: choosing a colour turns the light on (solid)
        'look': {key: hex, if (pattern == 0 && key == 'color') 'pattern': 1},
      }).catchError((_) => null);
    }

    _pending?.cancel();
    final wait = _every - DateTime.now().difference(_sentAt);
    if (now || wait <= Duration.zero) {
      go();
    } else {
      _pending = Timer(wait, go);
    }
  }

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }

  void _pick(HSVColor c, {bool end = false}) {
    setState(() {
      if (_which == 'color') {
        _color = c;
      } else {
        _color2 = c;
      }
    });
    _send(now: end);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = _current.toColor();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Grab handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Ozark.line, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: current,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: current.withValues(alpha: 0.6), blurRadius: 16)],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, style: theme.textTheme.titleMedium),
                Text(colorHex(current).toUpperCase(), style: theme.textTheme.labelMedium),
              ]),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
          ]),
          const SizedBox(height: 14),
          ChoiceTiles<String>(
            options: const [('color', Icons.circle, 'Main colour'), ('color2', Icons.contrast, 'Second colour')],
            selected: _which,
            onChanged: (v) => setState(() => _which = v),
          ),
          const SizedBox(height: 6),
          Text(
            _which == 'color2' ? 'Used by patterns that mix two colours (Gradient, Chase, Wave…).' : ' ',
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Center(
            child: ColorWheel(
              color: _current,
              onChanged: (c) => _pick(c),
              onChangeEnd: (c) => _pick(c, end: true),
            ),
          ),
          const SizedBox(height: 18),
          // Whites: the wheel's middle is pure white; these are the usual warm ones
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final w in const [Color(0xFFFFFFFF), Color(0xFFFFE4C2), Color(0xFFFFC98A), Color(0xFFFF9E4F)])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    final h = HSVColor.fromColor(w);
                    _pick(HSVColor.fromAHSV(1, h.hue, h.saturation, 1), end: true);
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: w, shape: BoxShape.circle, border: Border.all(color: Ozark.line)),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
