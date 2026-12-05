import 'package:flutter/material.dart';

import 'common.dart';

/// App start: reading the saved radios, then reconnecting to the last one.
class StartupScreen extends StatelessWidget {
  const StartupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.radio, size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 24),
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              Text(
                radio.autoConnecting ? radio.autoStatus : 'Starting…',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (radio.autoConnecting) ...[
                const SizedBox(height: 32),
                TextButton(onPressed: radio.cancelReconnect, child: const Text('Choose another way')),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
