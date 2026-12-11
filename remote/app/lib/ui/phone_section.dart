import 'package:flutter/material.dart';

import '../phone_link.dart';
import '../radio_model.dart';
import 'common.dart';
import 'theme.dart';

/// Settings > Phone (Android): the phone's notifications, calls and heading
/// on the radio, and staying connected with the app closed so they get there.
class PhoneSection extends StatelessWidget {
  const PhoneSection({super.key});

  @override
  Widget build(BuildContext context) {
    if (!PhoneLink.supported) return const SizedBox.shrink();
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final phone = radio.phone;
    final apps = phone.apps;

    return SectionCard(
      title: 'Phone',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Shows this phone\'s notifications and calls on the radio, over any page.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Stay connected'),
          subtitle: const Text('Keeps the link to the radio up with the app closed, so notifications and calls '
              'reach it while you drive. Android shows a "Connected" notification.'),
          value: phone.background,
          onChanged: radio.setStayConnected,
        ),
        const Divider(),
        // Notifications: Android's access first, then which apps
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.notifications_outlined, color: Ozark.muted),
          title: const Text('Notifications'),
          subtitle: Text(!phone.notificationAccess
              ? 'Needs Notification access for Ozark Remote'
              : apps.isEmpty
                  ? 'No apps chosen'
                  : apps.length == 1
                      ? '1 app'
                      : '${apps.length} apps'),
          trailing: !phone.notificationAccess
              ? FilledButton(onPressed: phone.openNotificationAccess, child: const Text('Allow'))
              : const Icon(Icons.chevron_right),
          onTap: phone.notificationAccess
              ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationAppsScreen()))
              : phone.openNotificationAccess,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(Icons.call_outlined, color: Ozark.muted),
          title: const Text('Calls'),
          subtitle: const Text('Who\'s calling on the radio, with Answer and Decline there'),
          value: phone.calls,
          onChanged: radio.setPhoneCalls,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Icon(Icons.explore_outlined, color: Ozark.muted),
          title: const Text('Heading'),
          subtitle: const Text('Which way you\'re driving, from the phone\'s GPS, for the compass on the radio\'s '
              'Overview when Android Auto isn\'t navigating'),
          value: phone.heading,
          onChanged: radio.setPhoneHeading,
        ),
        if (!phone.background && (phone.calls || phone.heading || apps.isNotEmpty))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Pill(
              icon: Icons.info_outline,
              text: 'Sent only while the app is open: turn on Stay connected',
              color: Ozark.warning,
            ),
          ),
      ]),
    );
  }
}

/// The apps whose notifications go to the radio
class NotificationAppsScreen extends StatefulWidget {
  const NotificationAppsScreen({super.key});

  @override
  State<NotificationAppsScreen> createState() => _NotificationAppsScreenState();
}

class _NotificationAppsScreenState extends State<NotificationAppsScreen> {
  List<(String, String)>? _all;
  Set<String> _chosen = {};
  String _filter = '';

  @override
  void initState() {
    super.initState();
    final radio = RadioScope.read(context);
    _chosen = radio.phone.apps.toSet();
    radio.phone.installedApps().then((apps) {
      if (mounted) setState(() => _all = apps);
    });
  }

  void _toggle(String package, bool on) {
    setState(() => on ? _chosen.add(package) : _chosen.remove(package));
    RadioScope.read(context).setNotificationApps(_chosen.toList());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = _all;
    final shown = all == null
        ? <(String, String)>[]
        : [
            // The chosen ones first
            for (final a in all)
              if (_chosen.contains(a.$1) && a.$2.toLowerCase().contains(_filter)) a,
            for (final a in all)
              if (!_chosen.contains(a.$1) && a.$2.toLowerCase().contains(_filter)) a,
          ];

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications on the radio')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Find an app'),
            onChanged: (v) => setState(() => _filter = v.trim().toLowerCase()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            'New notifications from these apps show on the radio. Ongoing ones (music, navigation, downloads) don\'t.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final (package, name) = shown[i];
                    return CheckboxListTile(
                      title: Text(name),
                      subtitle: Text(package, style: theme.textTheme.bodySmall),
                      value: _chosen.contains(package),
                      onChanged: (v) => _toggle(package, v == true),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
