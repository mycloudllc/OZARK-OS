import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';

class VehicleTab extends StatelessWidget {
  const VehicleTab({super.key});

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final status = asMap(radio.vehicle['status']);
    final obd = asMap(status['obd']);
    final values = asMap(radio.vehicle['values']);
    final tires = asMap(radio.vehicle['tires']);
    final dtcs = asMap(radio.vehicle['dtcs']);
    final imp = radio.imperial;
    final connected = obd['state'] == 'connected';

    String temp(Object? c) => imp ? '${(asDouble(c) * 9 / 5 + 32).round()} °F' : '${asDouble(c).round()} °C';
    final stats = <(String, String, IconData)>[
      if (values.containsKey('speed_kmh'))
        ('Speed', imp ? '${(asDouble(values['speed_kmh']) / 1.609344).round()} mph' : '${asDouble(values['speed_kmh']).round()} km/h', Icons.speed),
      if (values.containsKey('rpm')) ('Engine', '${asDouble(values['rpm']).round()} rpm', Icons.settings_suggest),
      if (values.containsKey('coolant_c')) ('Coolant', temp(values['coolant_c']), Icons.thermostat),
      if (values.containsKey('voltage_v')) ('Battery', '${asDouble(values['voltage_v']).toStringAsFixed(1)} V', Icons.battery_charging_full),
      if (values.containsKey('fuel_pct')) ('Fuel', '${asDouble(values['fuel_pct']).round()} %', Icons.local_gas_station),
      if (values.containsKey('oil_c')) ('Oil', temp(values['oil_c']), Icons.oil_barrel),
      if (values.containsKey('intake_c')) ('Intake', temp(values['intake_c']), Icons.air),
      if (values.containsKey('ambient_c')) ('Outside', temp(values['ambient_c']), Icons.wb_sunny_outlined),
      if (values.containsKey('load_pct')) ('Load', '${asDouble(values['load_pct']).round()} %', Icons.fitness_center),
      if (values.containsKey('throttle_pct')) ('Throttle', '${asDouble(values['throttle_pct']).round()} %', Icons.unfold_more),
    ];
    // Beside the truck: the first five; the rest in a grid below
    final side = stats.take(5).toList();
    final more = stats.skip(5).toList();

    final codes = [
      for (final kind in ['stored', 'pending', 'permanent'])
        for (final c in asList(dtcs[kind])) (kind, asMap(c)),
    ];

    return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      // OBD link
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Pill(
            icon: connected ? Icons.check_circle : Icons.info_outline,
            color: connected ? Ozark.accent : Ozark.muted,
            text: '${obd['message'] ?? (status.isEmpty ? 'The vehicle service isn\'t running' : 'Not connected')}',
          ),
        ),
      ),
      // Values beside the truck, tires at its wheels
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Column(children: [
              if (side.isEmpty) Text('No live values yet', style: theme.textTheme.bodySmall),
              for (final s in side)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: StatTile(icon: s.$3, value: s.$2, label: s.$1),
                ),
            ]),
          ),
          const SizedBox(width: 8),
          _TruckWithTires(tires: tires, imperial: imp),
        ]),
      ),
      if (more.isNotEmpty)
        SectionCard(
          child: Wrap(runSpacing: 16, children: [
            for (final s in more)
              FractionallySizedBox(widthFactor: 0.5, child: StatTile(icon: s.$3, value: s.$2, label: s.$1)),
          ]),
        ),
      if (tires.isEmpty)
        SectionCard(
          child: Text('No tire sensors reporting. Set them up in Settings > Bluetooth on the radio.',
              style: theme.textTheme.bodySmall),
        ),
      // Trouble codes
      SectionCard(
        title: 'Trouble codes',
        trailing: codes.isNotEmpty ? Pill(text: '${codes.length}', color: Ozark.warning) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (radio.dtcsCleared.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('${radio.dtcsCleared['message'] ?? ''}', style: theme.textTheme.bodySmall),
            ),
          if (dtcs.isEmpty) Text('Not read yet.', style: theme.textTheme.bodySmall),
          if (dtcs.isNotEmpty && codes.isEmpty)
            Text(dtcs['ok'] == false ? '${dtcs['message']}' : 'No trouble codes.', style: theme.textTheme.bodySmall),
          for (final (kind, c) in codes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Ozark.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('${c['code']}',
                      style: const TextStyle(color: Ozark.warning, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c['description'] ?? ''}', style: theme.textTheme.bodyMedium),
                    Text(kind, style: theme.textTheme.labelMedium),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Clear trouble codes?'),
                      content: const Text(
                          'This turns the check-engine light off and erases stored and pending codes. The engine should be off, ignition on.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted) act(context, () => radio.call('vehicle.dtcs.clear'));
                },
                child: const Text('Clear'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () => act(context, () => radio.call('vehicle.dtcs.read'), done: 'Reading codes…'),
                child: const Text('Read codes'),
              ),
            ),
          ]),
        ]),
      ),
    ]);
  }
}

/// The truck from above with each tire's pressure at its wheel.
class _TruckWithTires extends StatelessWidget {
  final Map<String, dynamic> tires;
  final bool imperial;
  const _TruckWithTires({required this.tires, required this.imperial});

  Widget _tire(String key) {
    final t = asMap(tires[key]);
    if (t.isEmpty) return const SizedBox(width: 64);
    final kpa = asDouble(t['pressure_kpa']);
    final warn = t['low'] == true || t['hot'] == true || t['alarm'] == true;
    final color = warn ? Ozark.danger : Ozark.accent;
    return Container(
      width: 64,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Ozark.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 12)],
      ),
      child: Column(children: [
        Text(imperial ? (kpa / 6.89476).toStringAsFixed(0) : '${kpa.round()}',
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16)),
        Text(imperial ? 'psi' : 'kPa', style: TextStyle(color: Ozark.muted, fontSize: 11)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    const truckWidth = 120.0;
    const height = truckWidth * 2.15;
    return SizedBox(
      width: truckWidth + 64,
      height: height,
      child: Stack(clipBehavior: Clip.none, children: [
        // Glow under the truck
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.6,
                colors: [Ozark.accent.withValues(alpha: 0.12), Colors.transparent],
              ),
            ),
          ),
        ),
        const Positioned(left: 32, top: 0, child: TruckTopView(width: truckWidth)),
        // Wheels at about 22% and 78% of the length
        Positioned(left: 0, top: height * 0.17, child: _tire('front_left')),
        Positioned(right: 0, top: height * 0.17, child: _tire('front_right')),
        Positioned(left: 0, top: height * 0.73, child: _tire('rear_left')),
        Positioned(right: 0, top: height * 0.73, child: _tire('rear_right')),
      ]),
    );
  }
}
