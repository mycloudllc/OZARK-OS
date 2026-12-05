import 'dart:async';

import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';

class MediaTab extends StatefulWidget {
  const MediaTab({super.key});
  @override
  State<MediaTab> createState() => _MediaTabState();
}

class _MediaTabState extends State<MediaTab> {
  double? _volume;  // while dragging
  double? _dial;
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    // Song positions count on between updates
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  String _time(int ms) {
    final s = ms ~/ 1000;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// A big round mint button (play / pause)
  Widget _bigButton(IconData icon, VoidCallback? onTap) => Material(
        color: onTap == null ? Ozark.cardHigh : Ozark.accent,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 72, height: 72, child: Icon(icon, size: 38, color: onTap == null ? Ozark.muted : Ozark.onAccent)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final media = asMap(radio.dash['media']);
    final active = '${media['active'] ?? 'radio'}';
    final theme = Theme.of(context);
    final volume = (_volume ?? asDouble(radio.dash['volume'])).clamp(0.0, 100.0);

    return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'radio', icon: Icon(Icons.radio), label: Text('Radio')),
            ButtonSegment(value: 'bluetooth', icon: Icon(Icons.bluetooth_audio), label: Text('Bluetooth')),
            ButtonSegment(value: 'local', icon: Icon(Icons.folder), label: Text('Local')),
          ],
          selected: {active},
          onSelectionChanged: (s) => act(context, () => radio.call('media.source', {'source': s.first})),
        ),
      ),
      if (active == 'radio') _radioCard(context, asMap(media['radio'])) else _playerCard(context, active, asMap(media[active])),
      if (active == 'radio' && media['radio'] is Map && asMap(media['radio'])['available'] != true)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text('The radio has no tuner loaded (Media > Radio > ⚙ on the radio).', style: theme.textTheme.bodySmall),
        ),
      // Volume: a ring, like a gauge
      SectionCard(
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            IconChip(
              icon: Icons.remove,
              tooltip: 'Quieter',
              onTap: () => act(context, () => radio.call('dash.volume_step', {'delta': -5})),
            ),
            Ring(
              value: volume / 100,
              size: 150,
              stroke: 12,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${volume.round()}', style: theme.textTheme.displayMedium?.copyWith(fontSize: 40)),
                Text('Volume', style: theme.textTheme.labelMedium),
              ]),
            ),
            IconChip(
              icon: Icons.add,
              tooltip: 'Louder',
              onTap: () => act(context, () => radio.call('dash.volume_step', {'delta': 5})),
            ),
          ]),
          Slider(
            value: volume,
            max: 100,
            divisions: 100,
            label: '${volume.round()}',
            onChanged: (v) => setState(() => _volume = v),
            onChangeEnd: (v) {
              act(context, () => radio.call('dash.volume', {'value': v.round()}));
              setState(() => _volume = null);
            },
          ),
        ]),
      ),
    ]);
  }

  Widget _playerCard(BuildContext context, String source, Map<String, dynamic> s) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final playing = s['playing'] == true;
    final duration = asInt(s['duration_ms']);
    var position = asInt(s['position_ms']);
    if (playing) position += DateTime.now().difference(radio.dashAt).inMilliseconds;
    if (duration > 0 && position > duration) position = duration;
    final title = '${s['title'] ?? ''}';
    final subtitle = [s['artist'], s['album']].where((v) => v != null && '$v'.isNotEmpty).join(' · ');
    final available = s['available'] == true;

    return SectionCard(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        // Cover: no artwork over the protocol, so a tile with the source's icon
        Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Ozark.accent.withValues(alpha: 0.35), Ozark.cardHigh],
            ),
          ),
          child: Icon(source == 'bluetooth' ? Icons.bluetooth_audio : Icons.music_note, size: 64, color: Ozark.text),
        ),
        const SizedBox(height: 18),
        Text(
          title.isNotEmpty
              ? title
              : available
                  ? 'Nothing playing'
                  : source == 'bluetooth'
                      ? 'No phone playing over Bluetooth'
                      : 'No music on the radio',
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: Ozark.muted), textAlign: TextAlign.center),
        ],
        if (source == 'bluetooth' && '${s['device'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 10),
          Pill(icon: Icons.phone_android, text: '${s['device']}'),
        ],
        const SizedBox(height: 18),
        if (duration > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: position / duration, minHeight: 6),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Text(_time(position), style: theme.textTheme.labelMedium),
            const Spacer(),
            Text(_time(duration), style: theme.textTheme.labelMedium),
          ]),
        ],
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          IconChip(
            icon: Icons.skip_previous,
            size: 52,
            onTap: available ? () => act(context, () => radio.call('media.previous', {'source': source})) : null,
          ),
          _bigButton(playing ? Icons.pause : Icons.play_arrow,
              available ? () => act(context, () => radio.call('media.toggle', {'source': source})) : null),
          IconChip(
            icon: Icons.skip_next,
            size: 52,
            onTap: available ? () => act(context, () => radio.call('media.next', {'source': source})) : null,
          ),
        ]),
      ]),
    );
  }

  Widget _radioCard(BuildContext context, Map<String, dynamic> r) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final band = '${r['band'] ?? 'fm'}';
    final min = asDouble(r['min'], 880), max = asDouble(r['max'], 1080);
    final value = (_dial ?? asDouble(r['value'], min)).clamp(min, max);
    final playing = r['playing'] == true;
    String label(double v) => band == 'am' ? '${(v * 10).round()}' : (v / 10).toStringAsFixed(1);
    final presets = asList(r['presets']);

    return SectionCard(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        Row(children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [ButtonSegment(value: 'fm', label: Text('FM')), ButtonSegment(value: 'am', label: Text('AM'))],
            selected: {band},
            onSelectionChanged: (s) => act(context, () => radio.call('radio.band', {'band': s.first})),
          ),
          const Spacer(),
          if (playing) const Pill(icon: Icons.graphic_eq, text: 'On air'),
        ]),
        const SizedBox(height: 20),
        // The frequency, big
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(label(value), style: theme.textTheme.displayMedium?.copyWith(fontSize: 64)),
            const SizedBox(width: 8),
            Text('${r['unit'] ?? 'MHz'}', style: theme.textTheme.titleMedium?.copyWith(color: Ozark.muted)),
          ],
        ),
        const SizedBox(height: 8),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: (max - min).round().clamp(1, 1000),
          label: label(value),
          onChanged: (v) => setState(() => _dial = v),
          onChangeEnd: (v) {
            act(context, () => radio.call('radio.tune', {'value': v.round()}));
            setState(() => _dial = null);
          },
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          IconChip(
            icon: Icons.chevron_left,
            size: 52,
            tooltip: 'Step down',
            onTap: () => act(context, () => radio.call('radio.step', {'delta': -1})),
          ),
          _bigButton(playing ? Icons.stop : Icons.play_arrow,
              r['available'] == true ? () => act(context, () => radio.call(playing ? 'radio.stop' : 'radio.play')) : null),
          IconChip(
            icon: Icons.chevron_right,
            size: 52,
            tooltip: 'Step up',
            onTap: () => act(context, () => radio.call('radio.step', {'delta': 1})),
          ),
        ]),
        const SizedBox(height: 22),
        Row(children: [
          Text('Presets', style: theme.textTheme.titleSmall),
          const Spacer(),
          Text('Hold to save', style: theme.textTheme.labelMedium),
        ]),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.1,
          children: [
            for (final p in presets)
              () {
                final m = asMap(p);
                final i = asInt(m['index']);
                final saved = asInt(m['value']) > 0;
                final on = saved && asInt(m['value']) == asInt(r['value']);
                void save() => act(context, () => radio.call('radio.save_preset', {'index': i}),
                    done: 'Saved ${label(value)} as preset ${i + 1}');
                return Material(
                  color: on ? Ozark.accent : Ozark.cardHigh,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: saved ? () => act(context, () => radio.call('radio.preset', {'index': i})) : save,
                    onLongPress: save,
                    child: Center(
                      child: Text(
                        saved ? '${m['label']}' : '+',
                        style: TextStyle(
                          color: on ? Ozark.onAccent : (saved ? Ozark.text : Ozark.muted),
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                );
              }(),
          ],
        ),
      ]),
    );
  }
}
