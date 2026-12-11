import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'phone_link.dart';
import 'protocol/ble_transport.dart';
import 'protocol/classic_transport.dart';
import 'protocol/client.dart';
import 'protocol/discovery.dart';
import 'protocol/transport.dart';
import 'protocol/ws_transport.dart';
import 'storage.dart';

enum LinkState { disconnected, connecting, needsPairing, pairing, ready }

/// The connected radio and its state (PROTOCOL.md: state.get, then events).
class RadioModel extends ChangeNotifier with WidgetsBindingObserver {
  final store = RadioStore();
  /// The phone's notifications and calls, on to the radio (Android)
  final phone = PhoneLink();
  RemoteClient? _client;
  LinkState link = LinkState.disconnected;
  String radioName = '';
  String? error;
  String? _host, _bleId;
  // The radio's Bluetooth Classic address, from its "info"
  String? _btAddress;

  /// Radios this phone has paired with, the last one used first
  List<SavedRadio> saved = [];
  /// Reading the saved radios and reconnecting to the last one (app start)
  bool starting = false;
  /// Reconnecting to a saved radio; what it's trying, for the screen
  bool autoConnecting = false;
  String autoStatus = '';
  int _attempt = 0;
  /// The first-time setup wizard is showing (no radios yet, or "Add a radio")
  bool setupActive = false;
  /// The person chose to disconnect: coming back to the app doesn't reconnect
  bool _userDisconnected = false;
  /// The app went to the background (not just a permission dialog over it)
  bool _wasBackground = false;
  bool _foreground = true;

  /// After a dropped link or a failed reconnect, the app keeps trying in the
  /// background while it's open: after 3, 5, 10, 20 s, then every 30 s.
  static const _retryDelays = [3, 5, 10, 20, 30];
  Timer? _retryTimer;
  int _retries = 0;
  /// When the next quiet try is due (null: none planned)
  DateTime? retryAt;
  /// A quiet try is running (the connect screen says so; no startup screen)
  bool retrying = false;
  /// The radio those tries are for
  String retryName = '';

  Map<String, dynamic> dash = {};
  Map<String, dynamic> lighting = {};
  Map<String, dynamic> vehicle = {};
  Map<String, dynamic> dtcsCleared = {};
  /// When dash (with media positions) last arrived: positions count on from here
  DateTime dashAt = DateTime.now();
  /// Imperial units (mph, °F, psi) or metric
  bool imperial = true;
  /// Light, dark, or as the phone is set (saved on the phone)
  final appearance = ValueNotifier<ThemeMode>(ThemeMode.system);
  /// How to reach a saved radio: 'auto' (Wi-Fi, then Bluetooth), 'wifi' or 'bluetooth'
  String connection = 'auto';

  String get transportKind => _client?.transport.kind ?? '';
  /// Over Bluetooth, LE or Classic
  bool get onBluetooth => transportKind.startsWith('Bluetooth');
  bool get ready => link == LinkState.ready;

  /// Opens the link, asks who it is, and signs in if this phone knows it.
  /// [expect]: only this radio (looking for a saved one by name): another
  /// radio that answers is let go, and the link stays disconnected.
  Future<void> attach(Transport transport,
      {String? host, String? bleId, bool fromReconnect = false, String? expect}) async {
    if (!fromReconnect) {
      // Picked by hand: any reconnecting in progress gives way
      _attempt++;
      _cancelRetry();
      autoConnecting = false;
      retrying = false;
    }
    await detach();
    _host = host;
    _bleId = bleId;
    error = null;
    link = LinkState.connecting;
    notifyListeners();
    final client = RemoteClient(transport);
    _client = client;
    client.events.listen(_event);
    transport.done.then((_) {
      if (_client == client) {
        _client = null;
        final wasReady = link == LinkState.ready;
        link = LinkState.disconnected;
        error ??= 'Disconnected from the radio';
        notifyListeners();
        // Lost a paired radio (out of range, ignition off): try to get it back
        if (wasReady) _scheduleRetry();
      }
    });
    try {
      final info = await client.call('info') as Map<String, dynamic>;
      if (expect != null && '${info['name']}' != expect) {
        await detach();
        radioName = expect;
        return;
      }
      radioName = '${info['name']}';
      final bt = '${info['bluetooth'] ?? ''}';
      _btAddress = bt.isEmpty ? null : bt;
      final known = await store.find(radioName);
      if (known != null) {
        try {
          await client.call('hello', {'token': known.token});
          await store.save(known.copyWith(host: host, bleId: bleId, btAddress: _btAddress));
          await _ready();
          return;
        } on RemoteError catch (e) {
          if (e.code != 'unauthorized') rethrow;
          await store.forget(radioName);  // removed on the radio: pair again
          saved = await store.load();
        }
      }
      link = LinkState.needsPairing;
      notifyListeners();
    } catch (e) {
      if (_client != client) return;  // cancelled or replaced meanwhile
      error = '$e';
      await detach();
    }
  }

  /// App start: no radios yet -> the setup wizard; otherwise straight back to the last one.
  Future<void> start() async {
    WidgetsBinding.instance.addObserver(this);
    _startPhone();
    starting = true;
    notifyListeners();
    appearance.value = switch (await store.setting('appearance')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    // Not set yet: imperial (the default before it was saved)
    imperial = await store.setting('imperial') != 'no';
    final how = await store.setting('connection');
    connection = how == 'wifi' || how == 'bluetooth' ? how! : 'auto';
    saved = await store.load();
    starting = false;
    if (saved.isEmpty) {
      setupActive = true;
      notifyListeners();
      return;
    }
    notifyListeners();
    await reconnect(saved.first);
  }

  /// A paired radio, by the way it was last reached: Wi-Fi first (quick to
  /// fail when the phone isn't on its hotspot), then Bluetooth.
  /// [quiet]: a background retry, shown on the connect screen rather than
  /// the startup screen.
  Future<bool> reconnect(SavedRadio r, {bool quiet = false}) async {
    final attempt = ++_attempt;
    _cancelRetry();
    if (!quiet) _retries = 0;
    _userDisconnected = false;
    // Before detach(), so the screen doesn't flash
    if (quiet) {
      retrying = true;
    } else {
      autoConnecting = true;
    }
    await detach();
    error = null;
    radioName = r.name;
    try {
      bool cancelled() => attempt != _attempt;
      final wifiOk = connection != 'bluetooth';
      final bleOk = connection != 'wifi';

      // 1. Where it was last reached
      if (wifiOk && r.host != null) {
        autoStatus = 'Connecting to ${r.name} over Wi-Fi…';
        notifyListeners();
        if (await _tryWifi(r.host!, r.name, attempt)) return true;
      }
      if (cancelled()) return false;
      // Bluetooth Classic first where it can be had (Android, the radio's
      // address known): several times faster than LE
      if (bleOk && r.btAddress != null && ClassicTransport.supported && await _bluetoothOn()) {
        autoStatus = 'Connecting to ${r.name} over Bluetooth…';
        notifyListeners();
        if (await _tryClassic(r.btAddress!, r.name, attempt)) return true;
      }
      if (cancelled()) return false;
      // A quiet try leaves Bluetooth alone while the person is scanning for radios
      if (bleOk && r.bleId != null && !(quiet && FlutterBluePlus.isScanningNow) && await _bluetoothOn()) {
        autoStatus = 'Connecting to ${r.name} over Bluetooth…';
        notifyListeners();
        if (await _tryBle(BluetoothDevice.fromId(r.bleId!), r.name, attempt)) return true;
      }
      if (cancelled()) return false;

      // 2. Never reached this way, or not where it was: look for it by name.
      // With Wi-Fi or Bluetooth chosen, always; on Auto, only the way it was
      // never reached. Quiet retries only look when there's nothing saved.
      final searchWifi = wifiOk && (connection == 'wifi' ? (!quiet || r.host == null) : r.host == null);
      final searchBle = bleOk && (connection == 'bluetooth' ? (!quiet || r.bleId == null) : r.bleId == null);
      if (searchWifi) {
        autoStatus = 'Looking for ${r.name} on this Wi-Fi…';
        notifyListeners();
        String? address;
        await for (final f in RadioDiscovery.search()) {
          if (cancelled()) break;
          if (f.name == r.name) {
            address = f.address;
            break;
          }
        }
        if (cancelled()) return false;
        if (address != null && await _tryWifi(address, r.name, attempt)) return true;
      }
      if (cancelled()) return false;
      if (searchBle && !FlutterBluePlus.isScanningNow && await _bluetoothOn()) {
        autoStatus = 'Looking for ${r.name} over Bluetooth…';
        notifyListeners();
        for (final device in await _scanRadios()) {
          if (cancelled()) return false;
          if (device.remoteId.str == r.bleId) continue;  // tried above
          if (await _tryBle(device, r.name, attempt)) return true;
        }
      }

      if (!cancelled()) {
        final how = switch (connection) { 'wifi' => ' over Wi-Fi', 'bluetooth' => ' over Bluetooth', _ => '' };
        error = connection == 'wifi'
            ? 'Couldn\'t find ${r.name} over Wi-Fi. Is the phone on the radio\'s Wi-Fi?'
            : 'Couldn\'t reach ${r.name}$how. Is the radio on and nearby?';
      }
      return false;
    } finally {
      if (attempt == _attempt) {
        autoConnecting = false;
        retrying = false;
        if (link == LinkState.disconnected) _scheduleRetry(r.name);
        notifyListeners();
      }
    }
  }

  /// Plans the next quiet try, unless the person disconnected, is setting up,
  /// or the app is in the background (coming back reconnects anyway).
  void _scheduleRetry([String? name]) {
    _cancelRetry();
    final target = _savedNamed(name ?? radioName);
    // In the background only while staying connected (the background service)
    if (target == null ||
        _userDisconnected ||
        setupActive ||
        (!_foreground && !phone.background) ||
        link != LinkState.disconnected) return;
    final delay = Duration(seconds: _retryDelays[min(_retries, _retryDelays.length - 1)]);
    retryName = target.name;
    retryAt = DateTime.now().add(delay);
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      retryAt = null;
      _retries++;
      final r = _savedNamed(retryName);
      if (r != null) reconnect(r, quiet: true);
    });
    notifyListeners();
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    retryAt = null;
  }

  SavedRadio? _savedNamed(String name) {
    for (final r in saved) {
      if (r.name == name) return r;
    }
    return null;
  }

  /// "Try now" on the connect screen.
  void retryNow() {
    final r = _savedNamed(retryName);
    if (r != null) reconnect(r, quiet: true);
  }

  /// "Stop" on the connect screen: no more tries until the person connects.
  void stopRetrying() {
    _attempt++;
    _cancelRetry();
    retrying = false;
    _userDisconnected = true;
    detach();
  }

  /// Back in the app after it was in the background: the radio again if the
  /// link dropped meanwhile (the phone sleeps, walking away from the vehicle).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _wasBackground = true;
        _foreground = false;
        // No tries while away (unless staying connected); coming back reconnects
        if (_retryTimer != null && !phone.background) {
          _cancelRetry();
          notifyListeners();
        }
      case AppLifecycleState.resumed:
        // Back from Android's settings (Notification access, permissions)
        if (PhoneLink.supported) unawaited(refreshPhone());
        final wasBackground = _wasBackground;
        _wasBackground = false;
        _foreground = true;
        if (wasBackground &&
            link == LinkState.disconnected &&
            !starting &&
            !autoConnecting &&
            !retrying &&
            !setupActive &&
            !_userDisconnected &&
            saved.isNotEmpty) {
          reconnect(saved.first);
        }
      default:
        break;
    }
  }

  /// The person's Disconnect: stays disconnected until they connect again.
  Future<void> disconnect() async {
    _attempt++;
    _cancelRetry();
    retrying = false;
    _userDisconnected = true;
    await detach();
  }

  /// One try over Wi-Fi at [address], for the radio called [name] only.
  Future<bool> _tryWifi(String address, String name, int attempt) async {
    try {
      final t = await WsTransport.connect(address, timeout: const Duration(seconds: 4));
      if (attempt != _attempt) {
        await t.close();
        return false;
      }
      await attach(t, host: address, fromReconnect: true, expect: name);
      return link != LinkState.disconnected;
    } catch (_) {
      return false;
    }
  }

  /// One try over Bluetooth Classic to [address], for the radio called [name] only.
  Future<bool> _tryClassic(String address, String name, int attempt) async {
    try {
      final t = await ClassicTransport.connect(address);
      if (attempt != _attempt) {
        await t.close();
        return false;
      }
      await attach(t, fromReconnect: true, expect: name);
      return link != LinkState.disconnected;
    } catch (_) {
      return false;
    }
  }

  /// The radio connected over Bluetooth LE: over Classic instead, which is
  /// faster (update files). False if it can't be had; LE stays then.
  Future<bool> switchToClassic() async {
    final r = _savedNamed(radioName);
    final address = r?.btAddress ?? _btAddress;
    if (r == null || address == null || !ClassicTransport.supported || transportKind != 'Bluetooth') return false;
    final attempt = ++_attempt;
    try {
      final t = await ClassicTransport.connect(address);
      if (attempt != _attempt) {
        await t.close();
        return false;
      }
      await attach(t, fromReconnect: true, expect: r.name);
      if (link == LinkState.disconnected) {
        reconnect(r);  // didn't take: back the usual way
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Classic could be had right now (connected over LE, Android, address known)
  bool get classicAvailable =>
      ClassicTransport.supported && transportKind == 'Bluetooth' && (_savedNamed(radioName)?.btAddress ?? _btAddress) != null;

  /// One try over Bluetooth to [device], for the radio called [name] only.
  Future<bool> _tryBle(BluetoothDevice device, String name, int attempt) async {
    try {
      final t = await BleTransport.connect(device);
      if (attempt != _attempt) {
        await t.close();
        return false;
      }
      await attach(t, bleId: device.remoteId.str, fromReconnect: true, expect: name);
      return link != LinkState.disconnected;
    } catch (_) {
      return false;
    }
  }

  /// Ozark radios advertising nearby, the strongest signal first (a few seconds).
  Future<List<BluetoothDevice>> _scanRadios() async {
    final found = <String, ScanResult>{};
    final sub = BleTransport.scan(timeout: const Duration(seconds: 6)).listen((results) {
      for (final r in results) {
        found[r.device.remoteId.str] = r;
      }
    });
    await Future.delayed(const Duration(seconds: 6));
    await sub.cancel();
    await BleTransport.stopScan();
    final list = found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    return [for (final r in list) r.device];
  }

  /// Stops reconnecting (the person wants to pick the radio themselves).
  Future<void> cancelReconnect() async {
    _userDisconnected = true;
    _attempt++;
    _cancelRetry();
    retrying = false;
    autoConnecting = false;
    error = null;
    await detach();
  }

  Future<bool> _bluetoothOn() async {
    try {
      if (!await FlutterBluePlus.isSupported) return false;
      // iOS reports "unknown" for a moment after start
      final s = await FlutterBluePlus.adapterState
          .firstWhere((s) => s != BluetoothAdapterState.unknown)
          .timeout(const Duration(seconds: 3));
      return s == BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  /// "Add a radio": the wizard again, with radios already saved.
  Future<void> beginSetup() async {
    await cancelReconnect();
    setupActive = true;
    notifyListeners();
  }

  /// Leaves the wizard: after "Done", or closed with radios already saved.
  void finishSetup() {
    setupActive = false;
    notifyListeners();
  }

  /// Puts a code on the radio's screen.
  Future<void> requestPairing(String phoneName) async {
    error = null;
    await _client!.call('pair.request', {
      'name': phoneName,
      'platform': Platform.isIOS ? 'ios' : Platform.isAndroid ? 'android' : Platform.operatingSystem,
    });
    link = LinkState.pairing;
    notifyListeners();
  }

  /// Back to asking for a code (the radio ended the last attempt).
  void restartPairing() {
    link = LinkState.needsPairing;
    notifyListeners();
  }

  /// Sends the code from the screen; throws RemoteError (wrong_code ...) if refused.
  Future<void> confirmPairing(String code) async {
    final r = await _client!.call('pair.confirm', {'code': code}) as Map<String, dynamic>;
    await store.save(
        SavedRadio(name: radioName, token: r['token'] as String, host: _host, bleId: _bleId, btAddress: _btAddress));
    await _ready();
  }

  Future<void> _ready() async {
    final s = await _client!.call('state.get') as Map<String, dynamic>;
    dash = Map<String, dynamic>.from(s['dash'] ?? {});
    dashAt = DateTime.now();
    lighting = Map<String, dynamic>.from(s['lighting'] ?? {});
    vehicle = Map<String, dynamic>.from(s['vehicle'] ?? {});
    saved = await store.load();
    _userDisconnected = false;
    _cancelRetry();
    _retries = 0;
    link = LinkState.ready;
    notifyListeners();
    unawaited(_sendClock());
  }

  static const _system = MethodChannel('ozark/system');

  /// The radio has no clock of its own that keeps time while it's off, and
  /// starts in UTC: give it the phone's time and time zone on every connect.
  /// It only changes its clock if it's 2 s or more off and has no internet
  /// time. Radios from before this answer unknown_method: ignored.
  Future<void> _sendClock() async {
    String? zone;
    try {
      zone = await _system.invokeMethod<String>('timezone');
    } catch (_) {
      // No native side (tests, desktop): the time alone
    }
    try {
      await call('system.time.set', {
        'time_ms': DateTime.now().millisecondsSinceEpoch,
        if (zone != null && zone.isNotEmpty) 'timezone': zone,
      });
    } catch (_) {}
  }

  void _event(MapEntry<String, dynamic> e) {
    final data = e.value;
    switch (e.key) {
      case 'dash.state':
        dash = Map<String, dynamic>.from(data);
        dashAt = DateTime.now();
      case 'lighting.status':
        lighting = {...lighting, 'status': data};
      case 'lighting.look':
        final zones = Map<String, dynamic>.from(lighting['zones'] ?? {});
        zones['${data['zone']}'] = data['look'];
        lighting = {...lighting, 'zones': zones};
      case 'vehicle.status':
        vehicle = {...vehicle, 'status': data};
      case 'vehicle.values':
        vehicle = {...vehicle, 'values': data};
      case 'vehicle.tires':
        vehicle = {...vehicle, 'tires': data};
      case 'vehicle.dtcs':
        vehicle = {...vehicle, 'dtcs': data};
      case 'vehicle.dtcs_cleared':
        dtcsCleared = Map<String, dynamic>.from(data);
      case 'phone.action':
        // Answer, Decline or End tapped on the radio (ignored without a call)
        unawaited(phone.act('${(data as Map)['action']}'));
        return;
      default:
        return;
    }
    notifyListeners();
  }

  // ---- the phone's notifications and calls (Settings > Phone)

  void _startPhone() {
    if (!PhoneLink.supported) return;
    phone.onNotification = (n) => _forward('phone.notify', n);
    phone.onNotificationRemoved = (id) => _forward('phone.notify.remove', {'id': id});
    phone.onCall = (c) => _forward('phone.call', c);
    phone.onHeading = (h) => _forward('phone.heading', {'heading': h});
    unawaited(() async {
      await phone.refresh();
      // Stay connected was on: the service again (after the phone restarted, say)
      if (await store.setting('background') == 'yes' && !phone.background) {
        await phone.setBackground(true, saved.isNotEmpty ? saved.first.name : radioName);
      }
      notifyListeners();
    }());
  }

  /// To the radio if it's connected; otherwise it isn't kept (the phone still shows it)
  void _forward(String method, Map<String, dynamic> params) {
    if (!ready) return;
    call(method, params).catchError((_) => null);
  }

  Future<void> setStayConnected(bool on) async {
    await store.setSetting('background', on ? 'yes' : 'no');
    await phone.setBackground(on, radioName.isNotEmpty ? radioName : (saved.isNotEmpty ? saved.first.name : ''));
    notifyListeners();
  }

  Future<void> setPhoneCalls(bool on) async {
    await phone.setCalls(on);
    notifyListeners();
  }

  Future<void> setPhoneHeading(bool on) async {
    await phone.setHeading(on);
    notifyListeners();
  }

  Future<void> setNotificationApps(List<String> packages) async {
    await phone.setApps(packages);
    notifyListeners();
  }

  Future<void> refreshPhone() async {
    await phone.refresh();
    notifyListeners();
  }

  /// A method call; the error's message is readable (shown in a snackbar).
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) {
    final c = _client;
    if (c == null) return Future.error(RemoteError('closed', 'Not connected to the radio'));
    // Asking the update feed, and checking an uploaded update file, take a
    // while; so does a piece of an update file over Bluetooth
    final slow = method == 'system.update.check' || method == 'system.update.upload.finish';
    final piece = method == 'system.update.upload.chunk';
    return c.call(
        method,
        params,
        slow
            ? const Duration(minutes: 3)
            : piece
                ? const Duration(seconds: 90)
                : const Duration(seconds: 20));
  }

  @override
  void dispose() {
    _cancelRetry();
    appearance.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> detach() async {
    final c = _client;
    _client = null;
    if (c != null) await c.close();
    link = LinkState.disconnected;
    notifyListeners();
  }

  void setAppearance(ThemeMode mode) {
    appearance.value = mode;
    notifyListeners();
    store.setSetting('appearance', switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  /// Settings > Connect using. Applies it now: connected the other way (on
  /// Bluetooth with Wi-Fi chosen, or the reverse), it switches; not connected,
  /// it tries the radio again the new way.
  void setConnection(String how) {
    if (how == connection) return;
    connection = how;
    notifyListeners();
    store.setSetting('connection', how);

    final target = _savedNamed(radioName) ?? (saved.isEmpty ? null : saved.first);
    if (target == null || setupActive) return;
    final kind = transportKind;  // 'Wi-Fi', 'Bluetooth' or '' (not connected)
    final wrongWay = link == LinkState.ready &&
        ((how == 'wifi' && kind.startsWith('Bluetooth')) || (how == 'bluetooth' && kind == 'Wi-Fi'));
    // Not connected, connecting or waiting to retry: start over the new way
    final notConnected = link != LinkState.ready && link != LinkState.needsPairing && link != LinkState.pairing;
    if (wrongWay || notConnected) reconnect(target);
  }

  /// Settings > Remove: forgets a saved radio on this phone. The one connected
  /// is also asked to forget this phone, as "Forget this radio" does.
  Future<void> removeSaved(String name) async {
    if (name == radioName && link == LinkState.ready) {
      try {
        final me = await call('clients.list');
        if (me is Map && me['you'] != null) await call('clients.revoke', {'id': me['you']});
      } catch (_) {}
      await forgetRadio();
      return;
    }
    await store.forget(name);
    saved = await store.load();
    if (retryName == name) _cancelRetry();
    if (saved.isEmpty) {
      _attempt++;
      _cancelRetry();
      setupActive = true;
    }
    notifyListeners();
  }

  void setImperial(bool v) {
    imperial = v;
    notifyListeners();
    store.setSetting('imperial', v ? 'yes' : 'no');
  }

  Future<void> forgetRadio() async {
    _userDisconnected = true;
    _attempt++;
    _cancelRetry();
    retrying = false;
    await store.forget(radioName);
    saved = await store.load();
    await detach();
    // The last radio gone: back to first-time setup
    if (saved.isEmpty) {
      setupActive = true;
      notifyListeners();
    }
  }
}
