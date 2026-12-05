import 'package:flutter/material.dart';

import '../radio_model.dart';
import 'common.dart';
import 'lights_tab.dart';
import 'media_tab.dart';
import 'overview_tab.dart';
import 'settings_screen.dart';
import 'system_tab.dart';
import 'theme.dart';
import 'vehicle_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  static const _titles = ['Overview', 'Media', 'Lights', 'Vehicle', 'Radio'];

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final ready = radio.link == LinkState.ready;
    final busy = radio.autoConnecting || radio.retrying || radio.link == LinkState.connecting;
    final name = radio.radioName.isNotEmpty ? radio.radioName : (radio.saved.isEmpty ? 'Ozark' : radio.saved.first.name);
    final status = ready ? '$name · ${radio.transportKind}' : (busy ? 'Connecting to $name…' : '$name · not connected');
    final dot = ready ? Ozark.accent : (busy ? Ozark.warning : Ozark.muted);

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Header: which radio and how it's connected, the tab's name, settings
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Flexible(child: Text(status, style: theme.textTheme.labelMedium, overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 2),
                  Text(_titles[_tab], style: theme.textTheme.headlineMedium),
                ]),
              ),
              IconChip(icon: Icons.settings_outlined, tooltip: 'Settings', onTap: () => SettingsScreen.open(context)),
            ]),
          ),
          Expanded(
            child: IndexedStack(index: _tab, children: [
              OverviewTab(onOpen: (i) => setState(() => _tab = i)),
              // The rest need the radio
              if (ready) const MediaTab() else const _NotConnected(),
              if (ready) const LightsTab() else const _NotConnected(),
              if (ready) const VehicleTab() else const _NotConnected(),
              if (ready) const SystemTab() else const _NotConnected(),
            ]),
          ),
        ]),
      ),
      // A floating rounded bar
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.space_dashboard_outlined), selectedIcon: Icon(Icons.space_dashboard), label: 'Overview'),
                NavigationDestination(icon: Icon(Icons.music_note_outlined), selectedIcon: Icon(Icons.music_note), label: 'Media'),
                NavigationDestination(icon: Icon(Icons.lightbulb_outline), selectedIcon: Icon(Icons.lightbulb), label: 'Lights'),
                NavigationDestination(
                    icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Vehicle'),
                NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Radio'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tab that needs the radio, while it isn't connected.
class _NotConnected extends StatelessWidget {
  const _NotConnected();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radio = RadioScope.of(context);
    final busy = radio.autoConnecting || radio.retrying || radio.link == LinkState.connecting;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 110),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(busy ? Icons.sync : Icons.link_off, size: 48, color: Ozark.muted),
          const SizedBox(height: 16),
          Text(busy ? 'Connecting to the radio…' : 'Not connected to the radio',
              style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text('This page shows once the radio is connected.', style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: const Text('Settings'),
            onPressed: () => SettingsScreen.open(context),
          ),
        ]),
      ),
    );
  }
}
