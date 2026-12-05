import 'package:flutter/material.dart';

import 'radio_model.dart';
import 'ui/common.dart';
import 'ui/connect_screen.dart';
import 'ui/home_screen.dart';
import 'ui/pair_screen.dart';
import 'ui/setup_wizard.dart';
import 'ui/startup_screen.dart';
import 'ui/theme.dart';

void main() {
  // The saved radios are in the Keychain / Keystore: platform channels before runApp
  WidgetsFlutterBinding.ensureInitialized();
  // First run: the setup wizard; after that, straight back to the last radio
  final model = RadioModel()..start();
  runApp(OzarkRemoteApp(model: model));
}

class OzarkRemoteApp extends StatelessWidget {
  final RadioModel model;
  /// Overrides the saved light/dark choice (the screenshot tests)
  final ThemeMode? themeMode;
  const OzarkRemoteApp({super.key, required this.model, this.themeMode});

  @override
  Widget build(BuildContext context) {
    return RadioScope(
      notifier: model,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: model.appearance,
        builder: (context, mode, _) => MaterialApp(
          title: 'Ozark Remote',
          debugShowCheckedModeBanner: false,
          theme: Ozark.lightTheme,
          darkTheme: Ozark.darkTheme,
          themeMode: themeMode ?? mode,
          // The colours screens read (Ozark.card, ...) follow the theme in use:
          // set here, above every screen, whenever it changes
          builder: (context, child) {
            Ozark.use(Theme.of(context).brightness);
            return child!;
          },
          home: const _Root(),
        ),
      ),
    );
  }
}

class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  String _kind = '';

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    // With a radio saved, the app lands on Overview whether or not it's
    // connected (Overview says "Vehicle not found" and links to Settings)
    final kind = radio.starting
        ? 'startup'
        : radio.setupActive
            ? 'setup'
            : radio.link == LinkState.needsPairing || radio.link == LinkState.pairing
                ? 'pair'
                : radio.saved.isNotEmpty || radio.link == LinkState.ready
                    ? 'home'
                    : 'connect';
    if (kind != _kind) {
      // Pairing or setup takes over: close Settings and anything else on top
      if (_kind.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
      }
      _kind = kind;
    }
    return switch (kind) {
      'startup' => const StartupScreen(),
      'setup' => const SetupWizard(),
      'pair' => const PairScreen(),
      'home' => const HomeScreen(),
      _ => const ConnectScreen(),
    };
  }
}
