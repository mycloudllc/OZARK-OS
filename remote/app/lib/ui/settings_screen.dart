import 'package:flutter/material.dart';

import '../radio_model.dart';
import '../storage.dart';
import 'common.dart';
import 'connect_screen.dart';
import 'phone_section.dart';
import 'theme.dart';

/// The app's settings: the connection (how, which radio), the saved radios,
/// and this app's look and units. Works connected or not.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  static String _how(SavedRadio r) => [
        if (r.host != null) 'Wi-Fi ${r.host}',
        if (r.btAddress != null) 'Bluetooth Classic' else if (r.bleId != null) 'Bluetooth',
      ].join(' · ');

  Future<void> _remove(BuildContext context, SavedRadio r) async {
    final radio = RadioScope.read(context);
    final connected = r.name == radio.radioName && radio.link == LinkState.ready;
    final last = radio.saved.length == 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${r.name}?'),
        content: Text([
          connected
              ? 'This phone disconnects, and the radio forgets it.'
              : 'This phone forgets the radio. To remove the phone on the radio too: Settings > Bluetooth > Phone app.',
          if (last) 'It\'s the only radio saved: setup starts again.',
          'To use it again, pair with a new code.',
        ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Ozark.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) await radio.removeSaved(r.name);
  }

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final ready = radio.link == LinkState.ready;
    final busy = radio.autoConnecting || radio.retrying || radio.link == LinkState.connecting;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        // Now
        SectionCard(
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (ready ? Ozark.accent : Ozark.muted).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: busy
                  ? const Padding(padding: EdgeInsets.all(15), child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Icon(
                      ready
                          ? (radio.onBluetooth ? Icons.bluetooth_connected : Icons.wifi)
                          : Icons.link_off,
                      color: ready ? Ozark.accent : Ozark.muted,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  busy ? 'Connecting' : (ready ? 'Connected' : 'Not connected'),
                  style: theme.textTheme.labelMedium,
                ),
                Text(
                  ready
                      ? '${radio.radioName} · ${radio.transportKind}'
                      : busy
                          ? (radio.autoStatus.isNotEmpty ? radio.autoStatus : 'Connecting…')
                          : (radio.saved.isEmpty ? 'No radio set up' : 'Vehicle not found'),
                  style: theme.textTheme.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ]),
            ),
            if (ready)
              TextButton(onPressed: radio.disconnect, child: const Text('Disconnect'))
            else if (busy)
              TextButton(onPressed: radio.cancelReconnect, child: const Text('Stop'))
            else if (radio.saved.isNotEmpty)
              TextButton(onPressed: () => radio.reconnect(radio.saved.first), child: const Text('Connect')),
          ]),
        ),
        if (!ready && !busy && radio.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Text(radio.error!, style: theme.textTheme.bodySmall),
          ),

        // How
        SectionCard(
          title: 'Connect using',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ChoiceTiles<String>(
              options: const [
                ('auto', Icons.auto_mode, 'Auto'),
                ('wifi', Icons.wifi, 'Wi-Fi'),
                ('bluetooth', Icons.bluetooth, 'Bluetooth'),
              ],
              selected: radio.connection,
              onChanged: radio.setConnection,
            ),
            const SizedBox(height: 10),
            Text(
              switch (radio.connection) {
                'wifi' => 'Only over the radio\'s Wi-Fi: fastest, best for sending update files. While wireless '
                    'Android Auto runs it has the radio\'s Wi-Fi to itself: use Auto or Bluetooth then.',
                'bluetooth' => 'Only over Bluetooth: works alongside wireless Android Auto. On Android, Bluetooth '
                    'Classic (faster) when the phone is paired with the radio, otherwise Bluetooth LE.',
                _ => 'Tries the radio\'s Wi-Fi first, then Bluetooth.',
              },
              style: theme.textTheme.bodySmall,
            ),
          ]),
        ),

        // Which
        SectionCard(
          title: radio.saved.length == 1 ? 'Your radio' : 'Your radios',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (radio.saved.isEmpty) Text('None yet.', style: theme.textTheme.bodySmall),
            for (final r in radio.saved)
              () {
                final current = ready && r.name == radio.radioName;
                final connecting = busy && r.name == radio.radioName;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                    decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      Icon(Icons.radio, color: current ? Ozark.accent : Ozark.muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.name, style: theme.textTheme.titleMedium),
                          Text(_how(r), style: theme.textTheme.labelMedium),
                        ]),
                      ),
                      if (current)
                        const Pill(text: 'Connected')
                      else if (connecting)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      else
                        FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            minimumSize: const Size(0, 36),
                          ),
                          onPressed: () => radio.reconnect(r),
                          child: const Text('Connect'),
                        ),
                      PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: Icon(Icons.more_vert, color: Ozark.muted),
                        onSelected: (v) {
                          if (v == 'remove') _remove(context, r);
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'remove',
                            child: Text('Remove', style: TextStyle(color: Ozark.danger)),
                          ),
                        ],
                      ),
                    ]),
                  ),
                );
              }(),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('Find nearby'),
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConnectScreen())),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add a radio'),
                  onPressed: radio.beginSetup,
                ),
              ),
            ]),
          ]),
        ),

        // The phone's notifications and calls on the radio (Android)
        const PhoneSection(),

        // This app
        SectionCard(
          title: 'This app',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Appearance', style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            ChoiceTiles<ThemeMode>(
              options: const [
                (ThemeMode.system, Icons.brightness_auto, 'Auto'),
                (ThemeMode.light, Icons.light_mode, 'Light'),
                (ThemeMode.dark, Icons.dark_mode, 'Dark'),
              ],
              selected: radio.appearance.value,
              onChanged: radio.setAppearance,
            ),
            if (radio.appearance.value == ThemeMode.system)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Follows the phone\'s light or dark setting.', style: theme.textTheme.bodySmall),
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Imperial units'),
              subtitle: const Text('mph, °F, psi'),
              value: radio.imperial,
              onChanged: radio.setImperial,
            ),
          ]),
        ),
      ]),
    );
  }
}
