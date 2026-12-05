import 'package:flutter/material.dart';

import '../radio_model.dart';
import 'common.dart';
import 'radio_finder.dart';

/// Find a radio nearby: over Bluetooth, or on the Wi-Fi the phone is on.
/// Opened from Settings (it closes by itself once a radio connects); also the
/// first screen when no radio is saved and setup was closed.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  bool _closing = false;

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    // Connected: back to where it was opened from
    if (radio.link == LinkState.ready && navigator.canPop() && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && navigator.canPop()) navigator.pop();
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Find a radio'),
        actions: [
          IconButton(icon: const Icon(Icons.add), tooltip: 'Set up a new radio', onPressed: radio.beginSetup),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (radio.error != null && radio.link == LinkState.disconnected)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Text(radio.error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const BluetoothFinder(title: 'Nearby radios (Bluetooth)'),
          const SectionCard(
            title: 'On the radio\'s Wi-Fi',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Join the radio\'s hotspot in your phone\'s Wi-Fi settings (with wireless Android Auto on, '
                  'the phone is on it already), then search or connect.'),
              SizedBox(height: 12),
              WifiFinder(autoSearch: true),
            ]),
          ),
        ],
      ),
    );
  }
}
