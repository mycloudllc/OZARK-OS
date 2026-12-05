import 'package:flutter/material.dart';

import '../radio_model.dart';
import 'common.dart';
import 'pair_screen.dart';
import 'radio_finder.dart';

enum _Method { bluetooth, wifi }

/// First-time setup, and "Add a radio": welcome, how to reach the radio,
/// find it, pair, done. Finding and pairing follow the radio's link state.
class SetupWizard extends StatefulWidget {
  const SetupWizard({super.key});
  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends State<SetupWizard> {
  static const _steps = ['Connect', 'Find', 'Pair', 'Done'];

  // 0 welcome, 1 how to connect, 2 find; pair (3) and done (4) come from the link
  late int _page;
  _Method _method = _Method.bluetooth;

  @override
  void initState() {
    super.initState();
    // Adding another radio: skip the welcome
    _page = RadioScope.read(context).saved.isEmpty ? 0 : 1;
  }

  int _step(RadioModel radio) => switch (radio.link) {
        LinkState.ready => 4,
        LinkState.needsPairing || LinkState.pairing => 3,
        _ => _page,
      };

  void _back(RadioModel radio, int step) {
    if (step == 3) {
      radio.detach();  // back to finding
    } else if (step > 0) {
      setState(() => _page = step - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final step = _step(radio);
    final adding = radio.saved.isNotEmpty && step != 4;
    final firstPage = adding ? 1 : 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(adding ? 'Add a radio' : 'Set up Ozark Remote'),
        leading: step > firstPage && step < 4
            ? IconButton(icon: const Icon(Icons.arrow_back), tooltip: 'Back', onPressed: () => _back(radio, step))
            : adding
                ? IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cancel',
                    onPressed: () async {
                      await radio.detach();
                      radio.finishSetup();
                    })
                : null,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (step > 0) _StepBar(steps: _steps, current: step - 1),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(key: ValueKey('$step-$_method'), child: _content(radio, step)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _content(RadioModel radio, int step) => switch (step) {
        0 => _welcome(),
        1 => _how(),
        2 => _find(radio),
        3 => ListView(padding: const EdgeInsets.all(24), children: const [PairingForm()]),
        _ => _done(radio),
      };

  Widget _welcome() {
    final theme = Theme.of(context);
    return _Page(
      icon: Icons.radio,
      title: 'Welcome to Ozark Remote',
      body: 'Control your Ozark radio from your phone: media, lights, vehicle data and settings. '
          'Let\'s add your radio. It takes about a minute.',
      action: FilledButton(onPressed: () => setState(() => _page = 1), child: const Text('Get started')),
      children: [
        Card(
          child: Column(children: [
            ListTile(
              leading: Icon(Icons.power_settings_new, color: theme.colorScheme.primary),
              title: const Text('Turn the radio on'),
              subtitle: const Text('Ignition or accessory on'),
            ),
            ListTile(
              leading: Icon(Icons.directions_car, color: theme.colorScheme.primary),
              title: const Text('Stay near the vehicle'),
              subtitle: const Text('Within Bluetooth or Wi-Fi range'),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _how() {
    void pick(_Method m) => setState(() {
          _method = m;
          _page = 2;
        });
    return _Page(
      icon: Icons.settings_input_antenna,
      title: 'How should this phone reach the radio?',
      body: 'The app remembers how it reached the radio and reconnects that way each time it opens.',
      children: [
        _Choice(
          icon: Icons.bluetooth,
          title: 'Bluetooth',
          subtitle: 'Recommended. Works near the vehicle, no Wi-Fi needed.',
          onTap: () => pick(_Method.bluetooth),
        ),
        const SizedBox(height: 12),
        _Choice(
          icon: Icons.wifi,
          title: 'Radio\'s Wi-Fi',
          subtitle: 'Join the radio\'s hotspot first. Faster, but your phone may lose mobile data while joined.',
          onTap: () => pick(_Method.wifi),
        ),
      ],
    );
  }

  Widget _find(RadioModel radio) {
    final theme = Theme.of(context);
    final bt = _method == _Method.bluetooth;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text(bt ? 'Find your radio' : 'Join the radio\'s Wi-Fi', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 8),
      Text(bt
          ? 'Radios nearby show up here. Tap yours to connect.'
          : '1. Open your phone\'s Wi-Fi settings.\n'
              '2. Join the radio\'s hotspot (Settings > Network on the radio shows its name and password).\n'
              '3. Come back here: the app looks for the radio, or type its address.'),
      const SizedBox(height: 16),
      if (radio.error != null && radio.link == LinkState.disconnected)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(radio.error!, style: TextStyle(color: theme.colorScheme.error)),
        ),
      if (bt)
        const Card(child: BluetoothFinder())
      else
        const WifiFinder(autoSearch: true),
      const SizedBox(height: 16),
      TextButton.icon(
        icon: Icon(bt ? Icons.wifi : Icons.bluetooth),
        label: Text(bt ? 'Use the radio\'s Wi-Fi instead' : 'Use Bluetooth instead'),
        onPressed: () => setState(() => _method = bt ? _Method.wifi : _Method.bluetooth),
      ),
    ]);
  }

  Widget _done(RadioModel radio) {
    return _Page(
      icon: Icons.check_circle,
      title: 'You\'re all set',
      body: '${radio.radioName} is paired with this phone over ${radio.transportKind}. '
          'From now on the app connects to it by itself when it opens.',
      action: FilledButton(onPressed: radio.finishSetup, child: const Text('Start using Ozark Remote')),
    );
  }
}

/// A centred wizard page: icon, title, text, extra content, and a button at the bottom.
class _Page extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> children;
  final Widget? action;
  const _Page({required this.icon, required this.title, required this.body, this.children = const [], this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 16),
          Icon(icon, size: 72, color: theme.colorScheme.primary),
          const SizedBox(height: 24),
          Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Text(body, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          ...children,
        ]),
      ),
      if (action != null) Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: action),
    ]);
  }
}

/// A big tappable option card.
class _Choice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _Choice({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(icon, color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(subtitle, style: theme.textTheme.bodyMedium),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}

/// Which of the setup steps this is: Connect · Find · Pair · Done.
class _StepBar extends StatelessWidget {
  final List<String> steps;
  final int current;
  const _StepBar({required this.steps, required this.current});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      child: Row(children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: Column(children: [
              Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i <= current ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                steps[i],
                style: theme.textTheme.labelSmall?.copyWith(
                  color: i == current ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
