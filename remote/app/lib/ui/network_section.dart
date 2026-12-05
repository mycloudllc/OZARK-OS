import 'package:flutter/material.dart';

import 'common.dart';
import 'theme.dart';

/// The radio's network (system.network: `ozark-net status`): how it reaches
/// the internet, its hotspot, LTE and Ethernet.
class NetworkSection extends StatefulWidget {
  final Map<String, dynamic> net;
  final VoidCallback onChangeWifi;
  const NetworkSection({super.key, required this.net, required this.onChangeWifi});
  @override
  State<NetworkSection> createState() => _NetworkSectionState();
}

class _NetworkSectionState extends State<NetworkSection> {
  bool _showPassword = false;

  String _s(String key) => '${widget.net[key] ?? ''}'.trim();

  /// What the default route's interface is, in words
  (String, IconData) _via(String iface) {
    if (iface.isEmpty) return ('Offline', Icons.cloud_off);
    if (iface.startsWith('wwan') || iface.startsWith('usb') || iface.startsWith('ppp') || iface.startsWith('rmnet')) {
      return ('LTE', Icons.signal_cellular_alt);
    }
    if (iface.startsWith('eth') || iface.startsWith('en')) return ('Ethernet', Icons.settings_ethernet);
    if (iface.startsWith('wl')) return ('Wi-Fi', Icons.wifi);
    return (iface, Icons.public);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final net = widget.net;
    if (net.isEmpty) {
      return SectionCard(
        title: 'Network',
        child: Text('Not available', style: theme.textTheme.bodySmall),
      );
    }

    final (via, viaIcon) = _via(_s('internet.via'));
    final online = _s('internet.via').isNotEmpty;

    final ssid = _s('hotspot.ssid');
    final running = _s('hotspot.running') == 'active';
    final clients = asInt(net['hotspot.clients']);
    final bands = _s('hotspot.bands');
    final channel = _s('hotspot.channel');
    final sharing = _s('hotspot.share') == 'yes' || _s('hotspot.share') == '1' || _s('hotspot.share') == 'true';
    final password = _s('hotspot.password');

    final lteOn = _s('lte.enabled') != 'no' && _s('lte.enabled') != '0' && _s('lte.state') != 'off';
    final lteState = _s('lte.state');
    final signal = asInt(net['lte.signal'], -1);

    final ethLink = _s('ethernet.link');

    return Column(children: [
      // Internet: one line, big
      SectionCard(
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: (online ? Ozark.accent : Ozark.muted).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(viaIcon, color: online ? Ozark.accent : Ozark.muted),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Internet', style: theme.textTheme.labelMedium),
              Text(online ? 'Online via $via' : 'Offline', style: theme.textTheme.titleLarge),
            ]),
          ),
          Pill(text: online ? 'Connected' : 'No route', color: online ? Ozark.accent : Ozark.muted),
        ]),
      ),

      // Hotspot
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: running ? Ozark.accent : Ozark.cardHigh,
                boxShadow: running ? [BoxShadow(color: Ozark.accent.withValues(alpha: 0.4), blurRadius: 18)] : null,
              ),
              child: Icon(running ? Icons.wifi_tethering : Icons.wifi_tethering_off,
                  color: running ? Ozark.onAccent : Ozark.muted),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Hotspot', style: theme.textTheme.labelMedium),
                Text(ssid.isEmpty ? 'Not set up' : ssid,
                    style: theme.textTheme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            Pill(text: running ? 'On' : 'Off', color: running ? Ozark.accent : Ozark.muted),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: StatTile(icon: Icons.devices, value: '$clients', label: clients == 1 ? 'Device' : 'Devices')),
            Expanded(child: StatTile(icon: Icons.wifi, value: bands.isEmpty ? '–' : bands, label: 'Band')),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: StatTile(icon: Icons.tag, value: channel.isEmpty ? 'Auto' : channel, label: 'Channel')),
            Expanded(
              child: StatTile(
                icon: Icons.share,
                value: sharing ? 'Yes' : 'No',
                label: 'Shares internet',
                color: sharing ? Ozark.accent : Ozark.muted,
              ),
            ),
          ]),
          if (password.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Icon(Icons.key, size: 18, color: Ozark.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _showPassword ? password : '•' * password.length.clamp(8, 16),
                    style: theme.textTheme.bodyLarge?.copyWith(letterSpacing: _showPassword ? 0 : 2),
                  ),
                ),
                IconButton(
                  icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility, size: 20),
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  onPressed: () => setState(() => _showPassword = !_showPassword),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit, size: 18),
            label: const Text('Change name or password'),
            onPressed: widget.onChangeWifi,
          ),
        ]),
      ),

      // LTE
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
              child: Center(child: _SignalBars(level: lteOn ? signal : -1)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LTE', style: theme.textTheme.labelMedium),
                Text(
                  !lteOn
                      ? 'Off'
                      : [_s('lte.operator'), _s('lte.technology').toUpperCase()].where((v) => v.isNotEmpty).join(' · ').ifEmpty(_cap(lteState)),
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ]),
            ),
            if (lteOn && lteState.isNotEmpty)
              Pill(text: _cap(lteState), color: lteState == 'connected' ? Ozark.accent : Ozark.warning),
          ]),
          if (lteOn && (signal >= 0 || _s('lte.modem').isNotEmpty || _s('lte.address').isNotEmpty)) ...[
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: StatTile(icon: Icons.network_cell, value: signal >= 0 ? '$signal %' : '–', label: 'Signal'),
              ),
              Expanded(
                child: StatTile(
                  icon: Icons.lan_outlined,
                  value: _s('lte.address').isEmpty ? '–' : _s('lte.address').split('/').first,
                  label: 'Address',
                ),
              ),
            ]),
            if (_s('lte.modem').isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_s('lte.modem'), style: theme.textTheme.bodySmall),
            ],
          ],
          if (_s('lte.message').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_s('lte.message'), style: theme.textTheme.bodySmall),
          ],
        ]),
      ),

      // Ethernet, when there's a port
      if (ethLink.isNotEmpty && ethLink != 'none')
        SectionCard(
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.settings_ethernet, color: ethLink == 'up' ? Ozark.accent : Ozark.muted),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ethernet', style: theme.textTheme.labelMedium),
                Text(
                  ethLink == 'up'
                      ? (_s('ethernet.address').isEmpty ? 'Cable in' : _s('ethernet.address').split('/').first)
                      : 'No cable',
                  style: theme.textTheme.titleLarge,
                ),
                if (_s('ethernet.mode').isNotEmpty)
                  Text(_s('ethernet.mode') == 'static' ? 'Fixed address' : 'Automatic address (DHCP)',
                      style: theme.textTheme.labelMedium),
              ]),
            ),
            Pill(text: ethLink == 'up' ? 'Up' : 'Down', color: ethLink == 'up' ? Ozark.accent : Ozark.muted),
          ]),
        ),
    ]);
  }

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Four bars, filled by signal quality 0–100 (below 0: none, greyed).
class _SignalBars extends StatelessWidget {
  final int level;
  const _SignalBars({required this.level});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);  // rebuild when light/dark changes
    final lit = level < 0 ? 0 : (level / 25).ceil().clamp(0, 4);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 5,
            height: 7.0 + i * 5,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: i < lit ? Ozark.accent : Ozark.line,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}
