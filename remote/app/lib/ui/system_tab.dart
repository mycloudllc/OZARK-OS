import 'package:flutter/material.dart';

import 'common.dart';
import 'network_section.dart';
import 'update_section.dart';

class SystemTab extends StatefulWidget {
  const SystemTab({super.key});
  @override
  State<SystemTab> createState() => _SystemTabState();
}

class _SystemTabState extends State<SystemTab> {
  Map<String, dynamic> _info = {}, _net = {}, _update = {};
  List<dynamic> _phones = [];
  String _you = '';
  double? _brightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final radio = RadioScope.read(context);
    Future<Map<String, dynamic>> get(String m) async {
      try {
        return asMap(await radio.call(m));
      } catch (_) {
        return {};
      }
    }
    final info = await get('system.info');
    final net = await get('system.network');
    final update = await get('system.update.status');
    final phones = await get('clients.list');
    if (!mounted) return;
    setState(() {
      _info = info;
      _net = net;
      _update = update;
      _phones = asList(phones['clients']);
      _you = '${phones['you'] ?? ''}';
    });
  }

  Future<void> _hotspot() async {
    // ozark-net status calls the hotspot's name hotspot.ssid
    final name = TextEditingController(text: '${_net['hotspot.ssid'] ?? ''}');
    final pass = TextEditingController(text: '${_net['hotspot.password'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Radio Wi-Fi'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Name')),
          TextField(controller: pass, decoration: const InputDecoration(labelText: 'Password (8 or more characters)')),
          const SizedBox(height: 12),
          const Text('Phones on the radio\'s Wi-Fi, this one too, will need to join again.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await act(context, () => RadioScope.read(context).call('system.hotspot.set', {'name': name.text, 'password': pass.text}),
          done: 'Saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final dark = radio.dash['mode'] == 'dark';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.only(bottom: 110), children: [
        // The radio's own screen
        SectionCard(
          title: 'Radio screen',
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark mode on the radio'),
              value: dark,
              onChanged: (v) => act(context, () => radio.call('dash.theme', {'mode': v ? 'dark' : 'light'})),
            ),
            Row(children: [
              const Icon(Icons.brightness_6),
              Expanded(
                child: Slider(
                  value: (_brightness ?? asDouble(radio.dash['brightness'], 255)).clamp(0, 255),
                  max: 255,
                  onChanged: (v) => setState(() => _brightness = v),
                  onChangeEnd: (v) {
                    act(context, () => radio.call('dash.brightness', {'value': v.round()}));
                    setState(() => _brightness = null);
                  },
                ),
              ),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
          child: Text('Software', style: theme.textTheme.titleMedium),
        ),
        UpdateSection(status: _update, info: _info, onRefresh: _load),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
          child: Text('Network', style: theme.textTheme.titleMedium),
        ),
        NetworkSection(net: _net, onChangeWifi: _hotspot),
        SectionCard(
          title: 'Phones that control this radio',
          child: Column(children: [
            for (final p in _phones.map(asMap))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smartphone),
                title: Text('${p['name']}${p['id'] == _you ? ' (this phone)' : ''}'),
                subtitle: Text(p['connected'] == true ? 'Connected' : 'Last used ${p['last_seen']}'),
                trailing: p['id'] == _you
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await act(context, () => radio.call('clients.revoke', {'id': p['id']}));
                          _load();
                        },
                        child: const Text('Remove'),
                      ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 12, runSpacing: 8, children: [
            OutlinedButton.icon(icon: const Icon(Icons.link_off), label: const Text('Disconnect'), onPressed: radio.disconnect),
            OutlinedButton.icon(
              icon: const Icon(Icons.delete_outline),
              label: const Text('Forget this radio'),
              onPressed: () async {
                await act(context, () => radio.call('clients.revoke', {'id': _you}));
                await radio.forgetRadio();
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.restart_alt),
              label: const Text('Restart radio'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Restart the radio?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Restart')),
                    ],
                  ),
                );
                if (ok == true && context.mounted) act(context, () => radio.call('system.reboot', {'confirm': true}));
              },
            ),
          ]),
        ),
      ]),
    );
  }
}
