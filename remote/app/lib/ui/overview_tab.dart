import 'dart:async';

import 'package:flutter/material.dart';

import '../radio_model.dart';
import 'common.dart';
import 'lights_tab.dart' show zones;
import 'settings_screen.dart';
import 'theme.dart';

/// The first tab: the truck, what's playing, the lights and anything that
/// needs attention, at a glance. Each card opens its full tab.
class OverviewTab extends StatelessWidget {
  /// Opens a tab by its index in the home screen (1 media, 2 lights, 3 vehicle, 4 radio)
  final ValueChanged<int> onOpen;
  const OverviewTab({super.key, required this.onOpen});

  static const media = 1, lights = 2, vehicle = 3;

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    // Not connected: connecting, or "Vehicle not found"
    if (radio.link != LinkState.ready) {
      return ListView(padding: const EdgeInsets.only(bottom: 110), children: const [_NotFound()]);
    }
    final values = asMap(radio.vehicle['values']);
    final tires = asMap(radio.vehicle['tires']);
    final dtcs = asMap(radio.vehicle['dtcs']);
    final codes = [for (final k in ['stored', 'pending', 'permanent']) ...asList(dtcs[k])];
    final lowTires = [
      for (final e in tires.entries)
        if (asMap(e.value)['low'] == true || asMap(e.value)['hot'] == true || asMap(e.value)['alarm'] == true) e.key,
    ];

    return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      _Hero(values: values, imperial: radio.imperial, onTap: () => onOpen(vehicle)),
      // Anything that needs looking at
      if (lowTires.isNotEmpty || codes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(children: [
            if (lowTires.isNotEmpty)
              Expanded(
                child: _Alert(
                  icon: Icons.tire_repair,
                  color: Ozark.danger,
                  title: lowTires.length == 1 ? 'Check ${_tireName(lowTires.first)}' : 'Check ${lowTires.length} tires',
                  onTap: () => onOpen(vehicle),
                ),
              ),
            if (lowTires.isNotEmpty && codes.isNotEmpty) const SizedBox(width: 12),
            if (codes.isNotEmpty)
              Expanded(
                child: _Alert(
                  icon: Icons.warning_amber_rounded,
                  color: Ozark.warning,
                  title: codes.length == 1 ? '${asMap(codes.first)['code']}' : '${codes.length} trouble codes',
                  onTap: () => onOpen(vehicle),
                ),
              ),
          ]),
        ),
      // Two quick numbers
      if (values.containsKey('coolant_c') || values.containsKey('voltage_v'))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(children: [
            Expanded(
              child: _SmallCard(
                onTap: () => onOpen(vehicle),
                child: StatTile(
                  icon: Icons.thermostat,
                  label: 'Coolant',
                  value: values.containsKey('coolant_c')
                      ? (radio.imperial
                          ? '${(asDouble(values['coolant_c']) * 9 / 5 + 32).round()} °F'
                          : '${asDouble(values['coolant_c']).round()} °C')
                      : '–',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SmallCard(
                onTap: () => onOpen(vehicle),
                child: StatTile(
                  icon: Icons.battery_charging_full,
                  label: 'Battery',
                  value: values.containsKey('voltage_v') ? '${asDouble(values['voltage_v']).toStringAsFixed(1)} V' : '–',
                ),
              ),
            ),
          ]),
        ),
      _NowPlaying(onTap: () => onOpen(media)),
      _LightsCard(onTap: () => onOpen(lights)),
      if (tires.isNotEmpty) _TiresCard(tires: tires, imperial: radio.imperial, onTap: () => onOpen(vehicle)),
    ]);
  }

  static String _tireName(String key) => switch (key) {
        'front_left' => 'front left tire',
        'front_right' => 'front right tire',
        'rear_left' => 'rear left tire',
        'rear_right' => 'rear right tire',
        _ => key.replaceAll('_', ' '),
      };
}

/// The big card: greeting, speed, fuel, and the truck.
class _Hero extends StatelessWidget {
  final Map<String, dynamic> values;
  final bool imperial;
  final VoidCallback onTap;
  const _Hero({required this.values, required this.imperial, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour = DateTime.now().hour;
    final greeting = hour < 5
        ? 'Late night'
        : hour < 12
            ? 'Good morning'
            : hour < 17
                ? 'Good afternoon'
                : 'Good evening';
    final hasSpeed = values.containsKey('speed_kmh');
    final kmh = asDouble(values['speed_kmh']);
    final speed = imperial ? kmh / 1.609344 : kmh;
    final fuel = values.containsKey('fuel_pct') ? asDouble(values['fuel_pct']).clamp(0.0, 100.0) : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Material(
        color: Ozark.card,
        borderRadius: BorderRadius.circular(Ozark.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            // Mint glow behind the truck
            Positioned(
              right: -40,
              top: -20,
              bottom: -20,
              width: 220,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [Ozark.accent.withValues(alpha: 0.16), Colors.transparent]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(greeting, style: theme.textTheme.labelMedium),
                    const SizedBox(height: 12),
                    if (hasSpeed) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('${speed.round()}', style: theme.textTheme.displayMedium?.copyWith(fontSize: 56)),
                          const SizedBox(width: 6),
                          Text(imperial ? 'mph' : 'km/h', style: theme.textTheme.titleMedium?.copyWith(color: Ozark.muted)),
                        ],
                      ),
                      Pill(
                        icon: kmh < 1 ? Icons.local_parking : Icons.navigation,
                        text: kmh < 1 ? 'Parked' : 'Driving',
                        color: kmh < 1 ? Ozark.muted : Ozark.accent,
                      ),
                    ] else
                      Text('No live values yet', style: theme.textTheme.titleMedium),
                    if (fuel != null) ...[
                      const SizedBox(height: 18),
                      Row(children: [
                        Icon(Icons.local_gas_station, size: 16, color: Ozark.muted),
                        const SizedBox(width: 6),
                        Text('Fuel ${fuel.round()} %', style: theme.textTheme.labelMedium),
                      ]),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: fuel / 100,
                          minHeight: 6,
                          color: fuel < 15 ? Ozark.warning : Ozark.accent,
                        ),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(width: 16),
                const TruckTopView(width: 74),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SmallCard extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  const _SmallCard({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    return Material(
      color: Ozark.card,
      borderRadius: BorderRadius.circular(Ozark.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(Ozark.radius),
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    );
  }
}

class _Alert extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;
  const _Alert({required this.icon, required this.color, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ),
              Icon(Icons.chevron_right, color: color, size: 20),
            ]),
          ),
        ),
      );
}

/// A card header: title, and "See all" that opens the tab.
class _Header extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  const _Header(this.title, this.onTap);

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        TextButton(onPressed: onTap, child: const Text('See all')),
      ]);
}

/// What's playing, with play/pause and next.
class _NowPlaying extends StatelessWidget {
  final VoidCallback onTap;
  const _NowPlaying({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final media = asMap(radio.dash['media']);
    final source = '${media['active'] ?? 'radio'}';
    final s = asMap(media[source]);
    final playing = s['playing'] == true;
    final available = s['available'] == true;
    final isRadio = source == 'radio';
    final title = isRadio
        ? '${s['label'] ?? ''} ${s['unit'] ?? ''}'.trim()
        : '${s['title'] ?? ''}'.isNotEmpty
            ? '${s['title']}'
            : 'Nothing playing';
    final subtitle = isRadio
        ? (s['band'] == 'am' ? 'AM radio' : 'FM radio')
        : [s['artist'], if (source == 'bluetooth') s['device']].where((v) => v != null && '$v'.isNotEmpty).join(' · ');

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Header('Now playing', onTap),
        Row(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Ozark.accent.withValues(alpha: 0.35), Ozark.cardHigh],
              ),
            ),
            child: Icon(
              isRadio ? Icons.radio : (source == 'bluetooth' ? Icons.bluetooth_audio : Icons.music_note),
              color: Ozark.text,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title.isEmpty ? 'Radio' : title,
                  style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (subtitle.isNotEmpty)
                Text(subtitle, style: theme.textTheme.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          Material(
            color: available ? Ozark.accent : Ozark.cardHigh,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: available
                  ? () => act(context, () => isRadio
                      ? radio.call(playing ? 'radio.stop' : 'radio.play')
                      : radio.call('media.toggle', {'source': source}))
                  : null,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  playing ? (isRadio ? Icons.stop : Icons.pause) : Icons.play_arrow,
                  color: available ? Ozark.onAccent : Ozark.muted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconChip(
            icon: Icons.skip_next,
            tooltip: 'Next',
            onTap: available ? () => act(context, () => radio.call('media.next', {'source': source})) : null,
          ),
        ]),
      ]),
    );
  }
}

/// Each light zone as a round button: tap to switch it on or off.
class _LightsCard extends StatelessWidget {
  final VoidCallback onTap;
  const _LightsCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final looks = asMap(radio.lighting['zones']);
    if (looks.isEmpty) return const SizedBox.shrink();

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Header('Lights', onTap),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          for (final z in zones.keys)
            if (looks.containsKey(z))
              () {
                final look = asMap(looks[z]);
                final on = asInt(look['pattern']) != 0;
                final color = parseColor(look['color']);
                return Column(children: [
                  Material(
                    color: on ? color : Ozark.cardHigh,
                    shape: const CircleBorder(),
                    elevation: 0,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => act(
                        context,
                        () => radio.call('lighting.set', {
                          'zone': z,
                          'look': {'pattern': on ? 0 : 1},
                        }),
                      ),
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: on ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 16)] : null,
                        ),
                        child: Icon(
                          Icons.power_settings_new,
                          color: on ? (color.computeLuminance() > 0.5 ? Ozark.onAccent : Colors.white) : Ozark.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_short(z), style: theme.textTheme.labelMedium),
                ]);
              }(),
        ]),
      ]),
    );
  }

  static String _short(String zone) => switch (zone) {
        'F' => 'Front',
        'R' => 'Rear',
        'E' => 'Outside',
        _ => zones[zone] ?? zone,
      };
}

/// The four tires in a row.
class _TiresCard extends StatelessWidget {
  final Map<String, dynamic> tires;
  final bool imperial;
  final VoidCallback onTap;
  const _TiresCard({required this.tires, required this.imperial, required this.onTap});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    const order = [('front_left', 'FL'), ('front_right', 'FR'), ('rear_left', 'RL'), ('rear_right', 'RR')];
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(18, 8, 12, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Header('Tires', onTap),
        Row(children: [
          for (final (key, label) in order)
            Expanded(
              child: () {
                final t = asMap(tires[key]);
                final warn = t['low'] == true || t['hot'] == true || t['alarm'] == true;
                final color = t.isEmpty ? Ozark.muted : (warn ? Ozark.danger : Ozark.accent);
                final kpa = asDouble(t['pressure_kpa']);
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(children: [
                    Text(label, style: TextStyle(color: Ozark.muted, fontSize: 11, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      t.isEmpty ? '–' : (imperial ? (kpa / 6.89476).toStringAsFixed(0) : '${kpa.round()}'),
                      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 17),
                    ),
                    Text(imperial ? 'psi' : 'kPa', style: TextStyle(color: Ozark.muted, fontSize: 10)),
                  ]),
                );
              }(),
            ),
        ]),
      ]),
    );
  }
}

/// Overview while the radio isn't connected: connecting (with what it's
/// trying), or "Vehicle not found" with Try again and Settings.
class _NotFound extends StatefulWidget {
  const _NotFound();
  @override
  State<_NotFound> createState() => _NotFoundState();
}

class _NotFoundState extends State<_NotFound> {
  // The retry countdown
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final busy = radio.autoConnecting || radio.retrying || radio.link == LinkState.connecting;
    final name = radio.radioName.isNotEmpty ? radio.radioName : (radio.saved.isEmpty ? 'the radio' : radio.saved.first.name);
    final at = radio.retryAt;
    final secs = at == null ? null : at.difference(DateTime.now()).inSeconds.clamp(0, 999) + 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Material(
        color: Ozark.card,
        borderRadius: BorderRadius.circular(Ozark.radius),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          child: Column(children: [
            // The truck, dimmed while it isn't there
            Stack(alignment: Alignment.center, children: [
              Opacity(opacity: busy ? 0.8 : 0.35, child: const TruckTopView(width: 84)),
              if (busy)
                const SizedBox(width: 120, height: 120, child: CircularProgressIndicator(strokeWidth: 3))
              else
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Ozark.card, shape: BoxShape.circle),
                  child: Icon(Icons.link_off, size: 30, color: Ozark.muted),
                ),
            ]),
            const SizedBox(height: 22),
            Text(busy ? 'Connecting…' : 'Vehicle not found',
                style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              busy
                  ? (radio.autoStatus.isNotEmpty ? radio.autoStatus : 'Looking for $name')
                  : radio.error ?? 'Couldn\'t reach $name. Make sure the radio is on and the phone is nearby.',
              style: theme.textTheme.bodyMedium?.copyWith(color: Ozark.muted),
              textAlign: TextAlign.center,
            ),
            if (!busy && secs != null) ...[
              const SizedBox(height: 10),
              Pill(icon: Icons.schedule, text: 'Trying again in $secs s', color: Ozark.muted),
            ],
            const SizedBox(height: 22),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Settings'),
                  onPressed: () => SettingsScreen.open(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: busy
                    ? OutlinedButton(onPressed: radio.cancelReconnect, child: const Text('Stop'))
                    : FilledButton.icon(
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Try again'),
                        onPressed: radio.saved.isEmpty ? null : () => radio.reconnect(radio.saved.first),
                      ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
