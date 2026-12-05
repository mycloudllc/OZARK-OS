import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../protocol/ble_transport.dart';
import '../protocol/discovery.dart';
import '../protocol/ws_transport.dart';
import 'common.dart';

/// Radios advertising nearby over Bluetooth LE, each with a Connect button.
/// Used by the setup wizard and the connect screen.
class BluetoothFinder extends StatefulWidget {
  /// Shown as a card with this title; without one, just the list (the wizard).
  final String? title;
  const BluetoothFinder({super.key, this.title});
  @override
  State<BluetoothFinder> createState() => _BluetoothFinderState();
}

class _BluetoothFinderState extends State<BluetoothFinder> {
  List<ScanResult> _found = [];
  StreamSubscription? _scan, _adapter;
  BluetoothAdapterState _bt = BluetoothAdapterState.unknown;
  bool _scanning = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _adapter = FlutterBluePlus.adapterState.listen((s) {
      if (!mounted) return;
      setState(() => _bt = s);
      if (s == BluetoothAdapterState.on && _found.isEmpty && !_scanning) _startScan();
    });
  }

  void _startScan() {
    _scan?.cancel();
    setState(() {
      _scanning = true;
      _found = [];
    });
    _scan = BleTransport.scan().listen((r) {
      if (mounted) setState(() => _found = r);
    });
    Future.delayed(const Duration(seconds: 15), () {
      if (mounted) setState(() => _scanning = false);
    });
  }

  Future<void> _connect(ScanResult r) async {
    setState(() => _busy = true);
    final radio = RadioScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final t = await BleTransport.connect(r.device);
      await radio.attach(t, bleId: r.device.remoteId.str);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Couldn\'t connect: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _scan?.cancel();
    _adapter?.cancel();
    BleTransport.stopScan();
    super.dispose();
  }

  Widget _refresh() => _scanning
      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
      : IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Look again',
          onPressed: _bt == BluetoothAdapterState.on && !_busy ? _startScan : null,
        );

  @override
  Widget build(BuildContext context) {
    final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_bt != BluetoothAdapterState.on)
        const ListTile(leading: Icon(Icons.bluetooth_disabled), title: Text('Turn on Bluetooth to find the radio')),
      if (_bt == BluetoothAdapterState.on && _found.isEmpty)
        ListTile(
          leading: const Icon(Icons.bluetooth_searching),
          title: Text(_scanning ? 'Looking for radios…' : 'No radio found'),
          subtitle: const Text('Stay close to the vehicle with the radio on'),
          trailing: widget.title == null ? _refresh() : null,
        ),
      for (final r in _found)
        ListTile(
          leading: const Icon(Icons.radio),
          title: Text(r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.remoteId.str),
          subtitle: Text('Signal ${r.rssi} dBm'),
          trailing: FilledButton(onPressed: _busy ? null : () => _connect(r), child: const Text('Connect')),
        ),
      if (widget.title == null && _found.isNotEmpty) Align(alignment: Alignment.centerRight, child: _refresh()),
      if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
    ]);
    if (widget.title == null) return list;
    return SectionCard(title: widget.title, trailing: _refresh(), child: list);
  }
}

/// Radios on the Wi-Fi the phone is on: found by searching the network, or
/// at an address typed in (10.42.0.1 on the radio's hotspot unless changed).
class WifiFinder extends StatefulWidget {
  /// Start searching as soon as it shows (the setup wizard)
  final bool autoSearch;
  const WifiFinder({super.key, this.autoSearch = false});
  @override
  State<WifiFinder> createState() => _WifiFinderState();
}

class _WifiFinderState extends State<WifiFinder> with WidgetsBindingObserver {
  final _host = TextEditingController(text: RadioDiscovery.hotspotAddress);
  final _found = <FoundRadio>[];
  StreamSubscription<FoundRadio>? _search;
  bool _searching = false;
  bool _searched = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The address the last radio was reached at, if any
    final saved = RadioScope.read(context).saved;
    final host = saved.isEmpty ? null : saved.first.host;
    if (host != null) _host.text = host;
    if (widget.autoSearch) {
      WidgetsBinding.instance.addObserver(this);
      _startSearch();
    }
  }

  /// Back from the phone's Wi-Fi settings (joined the hotspot): look again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_searching && !_busy && _found.isEmpty) _startSearch();
  }

  void _startSearch() {
    _search?.cancel();
    setState(() {
      _found.clear();
      _searching = true;
    });
    _search = RadioDiscovery.search().listen(
      (r) {
        if (mounted && !_found.any((f) => f.address == r.address)) setState(() => _found.add(r));
      },
      onDone: () {
        if (mounted) {
          setState(() {
            _searching = false;
            _searched = true;
          });
        }
      },
    );
  }

  Future<void> _connect(String host) async {
    _search?.cancel();
    setState(() {
      _busy = true;
      _searching = false;
    });
    final radio = RadioScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final t = await WsTransport.connect(host);
      await radio.attach(t, host: host);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('No radio at $host. Join the radio\'s Wi-Fi first (Settings > Network on the radio shows its name).')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search?.cancel();
    _host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Search
      Row(children: [
        Expanded(
          child: Text(
            _searching
                ? 'Searching this Wi-Fi for radios…'
                : _found.isNotEmpty
                    ? '${_found.length == 1 ? 'Radio' : 'Radios'} on this Wi-Fi'
                    : _searched
                        ? 'No radio found on this Wi-Fi'
                        : 'Find the radio on this Wi-Fi',
            style: theme.textTheme.titleSmall,
          ),
        ),
        if (_searching)
          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
        else
          TextButton.icon(
            icon: const Icon(Icons.wifi_find),
            label: Text(_searched ? 'Search again' : 'Search'),
            onPressed: _busy ? null : _startSearch,
          ),
      ]),
      for (final r in _found)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.radio),
          title: Text(r.name),
          subtitle: Text([r.address, if (r.product.isNotEmpty) r.product].join(' · ')),
          trailing: FilledButton(onPressed: _busy ? null : () => _connect(r.address), child: const Text('Connect')),
        ),
      if (_searched && !_searching && _found.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Make sure this phone is on the radio\'s Wi-Fi, or type its address below.',
              style: theme.textTheme.bodySmall),
        ),
      const SizedBox(height: 12),
      // Or by address
      Row(children: [
        Expanded(
          child: TextField(
            controller: _host,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Or the radio\'s address', border: OutlineInputBorder()),
            onSubmitted: (_) {
              if (!_busy) _connect(_host.text.trim());
            },
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(onPressed: _busy ? null : () => _connect(_host.text.trim()), child: const Text('Connect')),
      ]),
      if (_busy) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
    ]);
  }
}
