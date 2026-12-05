import 'dart:async';
import 'dart:io';

import 'client.dart';
import 'ws_transport.dart';

/// A radio that answered on the network.
class FoundRadio {
  final String address;
  final String name;
  final String product;
  const FoundRadio(this.address, this.name, this.product);
}

/// Looks for radios on the Wi-Fi the phone is on: the radio's own hotspot
/// address first, then every address of the phone's local /24 networks, for
/// something listening on the radio's port that answers `info`.
class RadioDiscovery {
  /// The radio's address on its own hotspot
  static const hotspotAddress = '10.42.0.1';

  /// Interfaces that are mobile data or VPNs, never the radio's Wi-Fi
  static final _notWifi = RegExp(r'^(rmnet|ccmni|pdp_ip|v4-|tun|utun|ipsec|ppp|dummy|lo)');

  /// Addresses to try, the hotspot first.
  static Future<List<String>> candidates() async {
    final out = <String>[hotspotAddress];
    final own = <String>{};
    List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    } catch (_) {
      return out;
    }
    for (final i in interfaces) {
      if (_notWifi.hasMatch(i.name)) continue;
      for (final a in i.addresses) {
        final p = a.address.split('.').map(int.parse).toList();
        if (!_private(p)) continue;
        own.add(a.address);
        for (var h = 1; h < 255; h++) {
          final ip = '${p[0]}.${p[1]}.${p[2]}.$h';
          if (!out.contains(ip)) out.add(ip);
        }
      }
    }
    out.removeWhere(own.contains);
    return out;
  }

  static bool _private(List<int> p) =>
      p.length == 4 &&
      (p[0] == 10 || (p[0] == 172 && p[1] >= 16 && p[1] < 32) || (p[0] == 192 && p[1] == 168));

  /// Radios as they answer; done when every address was tried (a few seconds).
  static Stream<FoundRadio> search({int parallel = 48, Duration connectTimeout = const Duration(milliseconds: 600)}) {
    final out = StreamController<FoundRadio>();
    var cancelled = false;
    out.onCancel = () => cancelled = true;

    Future<void> probe(String ip) async {
      // A plain TCP connect first: quick to fail where nothing listens
      try {
        final s = await Socket.connect(ip, WsTransport.port, timeout: connectTimeout);
        s.destroy();
      } catch (_) {
        return;
      }
      if (cancelled) return;
      RemoteClient? client;
      try {
        final t = await WsTransport.connect(ip, timeout: const Duration(seconds: 3));
        client = RemoteClient(t);
        final info = await client.call('info', null, const Duration(seconds: 3));
        if (info is Map && !cancelled) {
          out.add(FoundRadio(ip, '${info['name'] ?? ip}', '${info['product'] ?? ''}'));
        }
      } catch (_) {
        // Something else on that port
      } finally {
        await client?.close();
      }
    }

    () async {
      final queue = await candidates();
      Future<void> worker() async {
        while (queue.isNotEmpty && !cancelled) {
          await probe(queue.removeAt(0));
        }
      }
      await Future.wait([for (var i = 0; i < parallel; i++) worker()]);
      await out.close();
    }();
    return out.stream;
  }
}
