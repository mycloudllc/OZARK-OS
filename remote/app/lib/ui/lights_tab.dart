import 'package:flutter/material.dart';

import 'color_wheel.dart';
import 'common.dart';
import 'theme.dart';

/// lighting/PROTOCOL.md: pattern ids, in the radio's order
const patterns = [
  'Off', 'Solid', 'Rainbow', 'Chase', 'Breathe', 'Gradient', 'Twinkle', 'Comet', 'VU Meter (music)',
  'Spectrum (music)', 'Beat Pulse (music)', 'Fire', 'Sparkle', 'Scanner', 'Wipe', 'Wave', 'Fade', 'Strobe',
  'Theater', 'Rainbow Runner', 'Candy Cane',
];

const zones = {'F': 'Interior front', 'R': 'Interior rear', 'E': 'Exterior'};

const swatches = [
  Color(0xFFFFFFFF), Color(0xFFFF0000), Color(0xFFFF7A00), Color(0xFFFFD000), Color(0xFF00FF40),
  Color(0xFF00E5FF), Color(0xFF0050FF), Color(0xFF9000FF), Color(0xFFFF00A0),
];

class LightsTab extends StatelessWidget {
  const LightsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final status = asMap(radio.lighting['status']);
    final looks = asMap(radio.lighting['zones']);
    return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      if (status.isNotEmpty && status['connected'] != true)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Card(child: ListTile(leading: Icon(Icons.link_off), title: Text('The light controller isn\'t connected to the radio'))),
        ),
      if (looks.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Text('The radio\'s lighting service isn\'t running.')),
      for (final z in zones.keys)
        if (looks.containsKey(z)) _Zone(zone: z, look: asMap(looks[z])),
    ]);
  }
}

class _Zone extends StatefulWidget {
  final String zone;
  final Map<String, dynamic> look;
  const _Zone({required this.zone, required this.look});
  @override
  State<_Zone> createState() => _ZoneState();
}

class _ZoneState extends State<_Zone> {
  double? _brightness, _speed;
  int _lastPattern = 1;

  void _set(Map<String, dynamic> look) {
    final radio = RadioScope.read(context);
    act(context, () => radio.call('lighting.set', {'zone': widget.zone, 'look': look}));
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final pattern = asInt(look['pattern']);
    if (pattern != 0) _lastPattern = pattern;
    final color = parseColor(look['color']);
    final on = pattern != 0;
    final theme = Theme.of(context);
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The zone, its colour glowing while on, and the switch
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? color : Ozark.cardHigh,
              boxShadow: on ? [BoxShadow(color: color.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: 1)] : null,
            ),
            child: Icon(widget.zone == 'E' ? Icons.highlight : Icons.light,
                size: 22, color: on ? (color.computeLuminance() > 0.5 ? Ozark.onAccent : Colors.white) : Ozark.muted),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(zones[widget.zone] ?? widget.zone, style: theme.textTheme.titleMedium),
              Text(on ? patterns[pattern.clamp(0, patterns.length - 1)] : 'Off', style: theme.textTheme.labelMedium),
            ]),
          ),
          Switch(value: on, onChanged: (v) => _set({'pattern': v ? _lastPattern : 0})),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final c in swatches)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _set({'color': colorHex(c), if (!on) 'pattern': 1}),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(
                    width: colorHex(c) == colorHex(color) ? 3 : 1,
                    color: colorHex(c) == colorHex(color) ? Ozark.text : Ozark.line,
                  ),
                ),
              ),
            ),
          // Any colour: the wheel
          Tooltip(
            message: 'Colour wheel',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showColorSheet(context, zone: widget.zone, title: zones[widget.zone] ?? widget.zone, look: look),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const SweepGradient(colors: [
                    Color(0xFFFF0000), Color(0xFFFFFF00), Color(0xFF00FF00), Color(0xFF00FFFF),
                    Color(0xFF0000FF), Color(0xFFFF00FF), Color(0xFFFF0000),
                  ]),
                  // A colour from the wheel (none of the swatches): ringed like a chosen swatch
                  border: Border.all(
                    width: swatches.any((c) => colorHex(c) == colorHex(color)) ? 1 : 3,
                    color: swatches.any((c) => colorHex(c) == colorHex(color)) ? Ozark.line : Ozark.text,
                  ),
                ),
                child: Icon(Icons.add, size: 18, color: Colors.white.withValues(alpha: 0.9)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.brightness_6_outlined),
          Expanded(
            child: Slider(
              value: (_brightness ?? asDouble(look['brightness'], 255)).clamp(0, 255),
              max: 255,
              onChanged: (v) => setState(() => _brightness = v),
              onChangeEnd: (v) {
                _set({'brightness': v.round()});
                setState(() => _brightness = null);
              },
            ),
          ),
        ]),
        Row(children: [
          const Icon(Icons.speed),
          Expanded(
            child: Slider(
              value: (_speed ?? asDouble(look['speed'], 128)).clamp(0, 255),
              max: 255,
              onChanged: (v) => setState(() => _speed = v),
              onChangeEnd: (v) {
                _set({'speed': v.round()});
                setState(() => _speed = null);
              },
            ),
          ),
        ]),
        DropdownButtonFormField<int>(
          value: pattern.clamp(0, patterns.length - 1),
          decoration: const InputDecoration(labelText: 'Pattern'),
          dropdownColor: Ozark.cardHigh,
          borderRadius: BorderRadius.circular(16),
          items: [for (var i = 0; i < patterns.length; i++) DropdownMenuItem(value: i, child: Text(patterns[i]))],
          onChanged: (v) => v == null ? null : _set({'pattern': v}),
        ),
      ]),
    );
  }
}
