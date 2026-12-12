// A pretend Ozark radio for testing the app without the vehicle: the Wi-Fi
// side of ozark-remoted (PROTOCOL.md), with made-up media, lights and
// vehicle data that change like the real thing.
//
//   dart run tool/mock_radio.dart [--port 54546] [--name ozark-mock] [--forget]
//
// Then, in the app, pick the radio's Wi-Fi and enter this PC's address (printed
// at start). The phone and the PC must be on the same network. The pairing code
// shows here, as it would on the radio's screen. Paired phones are kept in
// tool/.mock_radio_clients.json (--forget starts over).
//
// Keys (then Enter): d drop every connection, o go offline 30 s, r remove every
// phone, c show the code again, s status, q quit.
// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

Future<void> main(List<String> args) async {
  String opt(String name, String fallback) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  final clientsFile = File('tool/.mock_radio_clients.json');
  if (args.contains('--forget') && clientsFile.existsSync()) clientsFile.deleteSync();
  final radio = MockRadio(
    name: opt('name', 'ozark-mock'),
    port: int.parse(opt('port', '${MockRadio.defaultPort}')),
    clientsFile: clientsFile,
  );
  await radio.start();

  print('');
  print('Mock Ozark radio "${radio.name}" on port ${radio.port}');
  for (final ip in await MockRadio.localAddresses()) {
    print('  In the app: Radio\'s Wi-Fi > Radio address: $ip');
  }
  print('  Paired phones: ${radio.clientCount}');
  print('Keys: d drop connections · o offline 30 s · r remove phones · c code · s status · q quit');
  print('');

  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) async {
    switch (line.trim().toLowerCase()) {
      case 'd':
        radio.dropAll();
      case 'o':
        await radio.goOffline(const Duration(seconds: 30));
      case 'r':
        radio.revokeAll();
      case 'c':
        radio.showCode();
      case 's':
        radio.printStatus();
      case 'q':
        await radio.stop();
        exit(0);
      case '':
        break;
      default:
        print('Keys: d drop · o offline 30 s · r remove phones · c code · s status · q quit');
    }
  });
}

class RemoteException implements Exception {
  final String code;
  final String message;
  RemoteException(this.code, this.message);
}

class _Session {
  final WebSocket socket;
  final String from;
  String? clientId;
  _Session(this.socket, this.from);
  void send(Map<String, dynamic> m) {
    try {
      socket.add(jsonEncode(m));
    } catch (_) {}
  }
}

class _Pairing {
  final String code;
  final String name;
  final String platform;
  final DateTime expires;
  final _Session session;
  int wrong = 0;
  _Pairing(this.code, this.name, this.platform, this.expires, this.session);
}

/// The radio's side. Also used by test/mock_radio_test.dart (port 0: any free port;
/// [onCode] gets each pairing code instead of reading it off the console).
class MockRadio {
  static const defaultPort = 54546;
  static const pairSeconds = 120;
  static const _open = {'info', 'ping', 'pair.request', 'pair.confirm', 'hello'};

  final String name;
  int port;
  final File? clientsFile;
  final void Function(String code)? onCode;
  final bool quiet;

  HttpServer? _server;
  final _sessions = <_Session>{};
  final _clients = <String, Map<String, dynamic>>{};  // id -> {token, name, platform, created, last_seen}
  _Pairing? _pairing;
  DateTime _lastPairRequest = DateTime.fromMillisecondsSinceEpoch(0);
  final _rand = Random.secure();
  final _started = DateTime.now();
  String timezone = 'UTC';  // set by system.time.set
  Timer? _tick, _values, _offline;
  // An update file coming in (system.update.upload.*): who, how big, how much so far
  _Session? _uploadFrom;
  String _uploadName = '';
  int _uploadSize = 0, _uploadReceived = 0;

  MockRadio({this.name = 'ozark-mock', this.port = defaultPort, this.clientsFile, this.onCode, this.quiet = false}) {
    _loadClients();
    _initState();
  }

  int get clientCount => _clients.length;

  void _log(String s) {
    if (!quiet) print('[${DateTime.now().toIso8601String().substring(11, 19)}] $s');
  }

  // --- Server ------------------------------------------------------------

  Future<void> start() async {
    final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
    _server = server;
    port = server.port;
    server.listen(_onRequest, onError: (_) {});
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _values ??= Timer.periodic(const Duration(seconds: 1), (_) => _driveVehicle());
  }

  Future<void> stop() async {
    _offline?.cancel();
    _tick?.cancel();
    _values?.cancel();
    _tick = _values = null;
    dropAll(log: false);
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _onRequest(HttpRequest req) async {
    if (!WebSocketTransformer.isUpgradeRequest(req)) {
      req.response
        ..statusCode = HttpStatus.ok
        ..write('Mock Ozark radio "$name": connect with WebSocket (ws://<this PC>:$port/)\n');
      await req.response.close();
      return;
    }
    final from = req.connectionInfo?.remoteAddress.address ?? '?';
    final socket = await WebSocketTransformer.upgrade(req);
    socket.pingInterval = const Duration(seconds: 15);
    final s = _Session(socket, from);
    _sessions.add(s);
    _log('[session] Connected: wifi $from');
    socket.listen(
      (data) => _onMessage(s, data is String ? data : utf8.decode(data as List<int>)),
      onDone: () {
        _sessions.remove(s);
        if (_uploadFrom == s) _uploadFrom = null;
        _log('[session] Disconnected: $from');
      },
      onError: (_) => _sessions.remove(s),
      cancelOnError: true,
    );
  }

  /// "d": as if the radio went out of range.
  void dropAll({bool log = true}) {
    if (log) _log('Dropping ${_sessions.length} connection(s)');
    for (final s in _sessions.toList()) {
      s.socket.close(WebSocketStatus.goingAway);
    }
    _sessions.clear();
  }

  /// "o": as if the radio were switched off for a while.
  Future<void> goOffline(Duration d) async {
    _log('Offline for ${d.inSeconds} s');
    dropAll(log: false);
    await _server?.close(force: true);
    _server = null;
    _offline?.cancel();
    _offline = Timer(d, () async {
      try {
        final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
        _server = server;
        server.listen(_onRequest, onError: (_) {});
        _log('Back online');
      } catch (e) {
        _log('Couldn\'t listen again: $e');
      }
    });
  }

  /// "r": as if every phone were removed in Settings > Bluetooth > Phone app.
  void revokeAll() {
    _log('Removing ${_clients.length} phone(s)');
    _clients.clear();
    _saveClients();
    for (final s in _sessions.toList()) {
      if (s.clientId != null) s.socket.close(WebSocketStatus.policyViolation);
    }
  }

  void showCode() {
    final p = _pairing;
    if (p == null || DateTime.now().isAfter(p.expires)) {
      _log('No pairing in progress');
    } else {
      _banner(p);
    }
  }

  void printStatus() {
    _log('${_sessions.length} connected, ${_clients.length} paired: '
        '${_clients.values.map((c) => c['name']).join(', ')}');
  }

  static Future<List<String>> localAddresses() async {
    final out = <String>[];
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        if (!a.isLoopback) out.add('${a.address}  (${i.name})');
      }
    }
    return out.isEmpty ? ['127.0.0.1'] : out;
  }

  // --- Messages ------------------------------------------------------------

  Future<void> _onMessage(_Session s, String text) async {
    if (text.length > 65536) {
      s.send({'id': null, 'error': {'code': 'too_big', 'message': 'Message over 64 KiB'}});
      return;
    }
    Object? id;
    try {
      final m = jsonDecode(text);
      if (m is! Map || m['method'] is! String) throw const FormatException();
      id = m['id'];
      final method = m['method'] as String;
      final params = m['params'] is Map ? Map<String, dynamic>.from(m['params'] as Map) : <String, dynamic>{};
      if (s.clientId == null && !_open.contains(method)) {
        throw RemoteException('unauthorized', 'Pair this phone first');
      }
      final result = await _call(s, method, params);
      s.send({'id': id, 'result': result});
    } on RemoteException catch (e) {
      s.send({'id': id, 'error': {'code': e.code, 'message': e.message}});
    } on FormatException {
      s.send({'id': id, 'error': {'code': 'bad_message', 'message': 'Not a request'}});
    } catch (e) {
      s.send({'id': id, 'error': {'code': 'failed', 'message': '$e'}});
    }
  }

  void _event(String event, Object? data) {
    for (final s in _sessions) {
      if (s.clientId != null) s.send({'event': event, 'data': data});
    }
  }

  Never _bad(String message) => throw RemoteException('bad_params', message);

  num _num(Map<String, dynamic> p, String key, num min, num max) {
    final v = p[key];
    if (v is! num || v < min || v > max) _bad('$key: $min to $max');
    return v;
  }

  static const _methods = [
    'state.get', 'dash.volume', 'dash.volume_step', 'dash.brightness', 'dash.theme', 'dash.page',
    'media.play', 'media.pause', 'media.toggle', 'media.next', 'media.previous', 'media.source',
    'radio.play', 'radio.stop', 'radio.tune', 'radio.step', 'radio.band', 'radio.preset', 'radio.save_preset',
    'lighting.get', 'lighting.set', 'vehicle.get', 'vehicle.dtcs.get', 'vehicle.dtcs.read', 'vehicle.dtcs.clear',
    'system.info', 'system.network', 'system.hotspot.set', 'system.update.status', 'system.update.check',
    'system.reboot', 'system.time.set', 'phone.notify', 'phone.notify.remove', 'phone.call', 'phone.heading', 'clients.list', 'clients.revoke',
    'system.update.upload.begin', 'system.update.upload.chunk', 'system.update.upload.finish', 'system.update.upload.cancel',
  ];

  Map<String, dynamic> _welcome(String clientId) =>
      {'client_id': clientId, 'name': name, 'protocol': 1, 'methods': _methods};

  Future<Object?> _call(_Session s, String method, Map<String, dynamic> p) async {
    switch (method) {
      // General
      case 'info':
        return {'name': name, 'protocol': 1, 'product': 'Ozark OS (mock)'};
      case 'ping':
        return {'pong': true};
      case 'pair.request':
        return _pairRequest(s, p);
      case 'pair.confirm':
        return _pairConfirm(s, p);
      case 'hello':
        final token = '${p['token'] ?? ''}';
        MapEntry<String, Map<String, dynamic>>? entry;
        for (final e in _clients.entries) {
          if (token.isNotEmpty && e.value['token'] == token) entry = e;
        }
        if (entry == null) throw RemoteException('unauthorized', 'This phone was removed from the radio; pair again');
        s.clientId = entry.key;
        entry.value['last_seen'] = DateTime.now().toIso8601String();
        _saveClients();
        _log('[session] Signed in: ${entry.value['name']}');
        return _welcome(entry.key);
      case 'state.get':
        return {'dash': _dashState(), 'lighting': _lighting, 'vehicle': _vehicle};
      case 'clients.list':
        return {
          'clients': [
            for (final e in _clients.entries)
              {
                'id': e.key,
                'name': e.value['name'],
                'platform': e.value['platform'],
                'created': e.value['created'],
                'last_seen': e.value['last_seen'],
                'connected': _sessions.any((x) => x.clientId == e.key),
              }
          ],
          'you': s.clientId,
        };
      case 'clients.revoke':
        final id = '${p['id'] ?? ''}';
        if (_clients.remove(id) == null) _bad('No phone with that id');
        _saveClients();
        _log('[clients] Removed $id');
        for (final x in _sessions.toList()) {
          if (x.clientId == id && x != s) x.socket.close(WebSocketStatus.policyViolation);
        }
        if (s.clientId == id) {
          // Answer first, then close, like the radio
          Timer(const Duration(milliseconds: 200), () => s.socket.close(WebSocketStatus.policyViolation));
        }
        return {'ok': true};

      // Dash
      case 'dash.volume':
        _dash['volume'] = _num(p, 'value', 0, 100).round();
        return _dashChanged();
      case 'dash.volume_step':
        final delta = _num(p, 'delta', -100, 100).round();
        _dash['volume'] = ((_dash['volume'] as int) + delta).clamp(0, 100);
        return _dashChanged();
      case 'dash.brightness':
        _dash['brightness'] = _num(p, 'value', 0, 255).round();
        return _dashChanged();
      case 'dash.theme':
        if (p['mode'] != null) {
          if (p['mode'] != 'light' && p['mode'] != 'dark') _bad('mode: light or dark');
          _dash['mode'] = p['mode'];
        }
        if (p['color'] != null) {
          if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('${p['color']}')) _bad('color: #rrggbb');
          _dash['color'] = '${p['color']}'.toLowerCase();
        }
        return _dashChanged();
      case 'dash.page':
        if (!(_dash['pages'] as List).contains(p['name'])) _bad('name: one of ${(_dash['pages'] as List).join(', ')}');
        _dash['page'] = p['name'];
        return _dashChanged();

      // Media
      case 'media.play' || 'media.pause' || 'media.toggle' || 'media.next' || 'media.previous':
        final source = '${p['source'] ?? _media['active']}';
        _mediaAction(source, method.substring(6));
        return _dashChanged();
      case 'media.source':
        final source = '${p['source'] ?? ''}';
        _source(source);  // checks it exists
        if (_source(source)['available'] != true) _bad(_unavailable(source));
        _media['active'] = source;
        return _dashChanged();

      // Radio
      case 'radio.play':
        _mediaAction('radio', 'play');
        return _dashChanged();
      case 'radio.stop':
        _mediaAction('radio', 'pause');
        return _dashChanged();
      case 'radio.tune':
        if (p['freq_hz'] is num) {
          final hz = p['freq_hz'] as num;
          _tune(_band == 'fm' ? (hz / 100000).round() : (hz / 10000).round());
        } else {
          _tune(_num(p, 'value', 0, 100000).round());
        }
        return _dashChanged();
      case 'radio.step':
        _tune((_bandState['value'] as int) + _num(p, 'delta', -1000, 1000).round());
        return _dashChanged();
      case 'radio.band':
        if (p['band'] != 'fm' && p['band'] != 'am') _bad('band: fm or am');
        _band = p['band'] as String;
        return _dashChanged();
      case 'radio.preset':
        final i = _num(p, 'index', 0, 5).round();
        final v = (_bandState['presets'] as List)[i] as int;
        if (v == 0) _bad('Preset ${i + 1} is empty');
        _tune(v);
        return _dashChanged();
      case 'radio.save_preset':
        final i = _num(p, 'index', 0, 5).round();
        (_bandState['presets'] as List)[i] = _bandState['value'];
        return _dashChanged();

      // Lighting
      case 'lighting.get':
        return _lighting;
      case 'lighting.set':
        final zone = '${p['zone'] ?? ''}';
        final zones = _lighting['zones'] as Map<String, dynamic>;
        if (!zones.containsKey(zone)) _bad('zone: F, R or E');
        final look = p['look'] is Map ? Map<String, dynamic>.from(p['look'] as Map) : _bad('look: an object');
        for (final k in ['color', 'color2', 'background']) {
          if (look[k] != null && !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch('${look[k]}')) _bad('$k: #rrggbb');
        }
        for (final (k, max) in [('pattern', 19), ('speed', 255), ('brightness', 255)]) {
          if (look[k] != null) _num(look, k, 0, max);
        }
        final merged = {...zones[zone] as Map<String, dynamic>, ...look};
        zones[zone] = merged;
        _event('lighting.look', {'zone': zone, 'look': merged});
        return {'ok': true};

      // Vehicle
      case 'vehicle.get':
        return _vehicle;
      case 'vehicle.dtcs.get':
        return _vehicle['dtcs'];
      case 'vehicle.dtcs.read':
        Timer(const Duration(seconds: 2), () => _event('vehicle.dtcs', _vehicle['dtcs']));
        return {'started': true};
      case 'vehicle.dtcs.clear':
        Timer(const Duration(seconds: 2), () {
          _vehicle['dtcs'] = {'ok': true, 'stored': [], 'pending': [], 'permanent': []};
          _event('vehicle.dtcs_cleared', {'ok': true, 'message': 'Trouble codes cleared'});
          _event('vehicle.dtcs', _vehicle['dtcs']);
        });
        return {'started': true};

      // System
      case 'system.info':
        return {
          'hostname': name,
          'version': '1.0.0',
          'build': '110',
          'slot': 'a',
          'uptime_s': DateTime.now().difference(_started).inSeconds,
          'time': DateTime.now().toIso8601String(),
          'timezone': timezone,
        };
      case 'phone.notify':
        // As Dash shows it on the radio
        print('  Notification · ${p['app_name']}: ${p['title']} — ${p['text']}');
        return {'ok': true};
      case 'phone.notify.remove':
        print('  Notification removed: ${p['all'] == true ? 'all' : p['id']}');
        return {'ok': true};
      case 'phone.call':
        print('  Call ${p['state']}: ${p['name']} ${p['number']}');
        return {'ok': true};
      case 'phone.heading':
        print('  Heading ${p['heading']}°');
        return {'ok': true};
      case 'system.time.set':
        // As the radio answers when its clock was already right
        final zone = p['timezone'] as String?;
        final changed = zone != null && zone.isNotEmpty && zone != timezone;
        if (changed) timezone = zone;
        final offset = (p['time_ms'] as num? ?? 0) - DateTime.now().millisecondsSinceEpoch;
        print('  Clock from the app: ${offset.round()} ms off, time zone $timezone');
        return {'clock': 'ok', 'offset_ms': offset.round(), 'timezone': timezone, 'timezone_changed': changed};
      case 'system.network':
        // As `ozark-net status` prints it (key=value, all strings)
        return {
          'hotspot.iface': 'wlan0',
          'hotspot.ssid': _hotspot['name'],
          'hotspot.password': _hotspot['password'],
          'hotspot.channel': '36',
          'hotspot.country': 'US',
          'hotspot.share': 'yes',
          'hotspot.running': 'active',
          'hotspot.clients': '${_sessions.length}',
          'hotspot.bands': '5 GHz',
          'ethernet.mode': 'dhcp',
          'ethernet.link': 'down',
          'ethernet.address': '',
          'lte.enabled': 'yes',
          'lte.apn': 'fast.t-mobile.com',
          'lte.state': 'connected',
          'lte.message': '',
          'lte.modem': 'Quectel EG25-G',
          'lte.operator': 'T-Mobile',
          'lte.signal': '${62 + _rand.nextInt(12)}',
          'lte.technology': 'lte',
          'lte.address': '100.64.12.7/30',
          'internet.via': 'wwan0',
        };
      case 'system.hotspot.set':
        final n = '${p['name'] ?? ''}'.trim();
        final pw = '${p['password'] ?? ''}';
        if (n.isEmpty || n.length > 32) _bad('name: 1 to 32 characters');
        if (pw.length < 8 || pw.length > 63) _bad('password: 8 to 63 characters');
        _hotspot['name'] = n;
        _hotspot['password'] = pw;
        _log('[net] Hotspot is now "$n": Wi-Fi phones will drop');
        Timer(const Duration(seconds: 1), dropAll);
        return {'ok': true};
      case 'system.update.status':
        return _update;
      case 'system.update.check':
        await Future.delayed(const Duration(seconds: 3));
        _update.addAll({
          'available.newer': 'yes',
          'available.version': '1.1.0',
          'available.build': '120',
          'available.notes': 'Faster start\\nNew lighting patterns',
          'available.checked': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
          'available.source': '',
          'downloaded': 'no',
        });
        return _update;
      // An update file in pieces, as ozark-remoted takes it (Wi-Fi only there; here everything is Wi-Fi)
      case 'system.update.upload.begin':
        final n = '${p['name'] ?? ''}';
        final size = p['size'];
        if (_uploadFrom != null && _uploadFrom != s) throw RemoteException('busy', 'Another update file is being sent to the radio');
        if (!n.toLowerCase().endsWith('.swu')) _bad('Ozark OS update files end in .swu');
        if (size is! int || size <= 0) _bad('size: the file\'s size in bytes, up to 2 GB');
        _uploadFrom = s;
        _uploadName = n;
        _uploadSize = size;
        _uploadReceived = 0;
        _log('[update] Receiving $n ($size bytes)');
        return {'chunk': 32768, 'max_chunk': 32768};
      case 'system.update.upload.chunk':
        if (_uploadFrom != s) throw RemoteException('no_upload', 'Start with system.update.upload.begin');
        final offset = p['offset'];
        if (offset != _uploadReceived) _bad('offset: expected $_uploadReceived');
        final bytes = base64Decode('${p['data'] ?? ''}');
        if (bytes.isEmpty || bytes.length > 32768 || _uploadReceived + bytes.length > _uploadSize) _bad('data: 1 to 32768 bytes');
        _uploadReceived += bytes.length;
        return {'received': _uploadReceived};
      case 'system.update.upload.finish':
        if (_uploadFrom != s) throw RemoteException('no_upload', 'Start with system.update.upload.begin');
        if (_uploadReceived != _uploadSize) _bad('Only $_uploadReceived of $_uploadSize bytes arrived');
        _uploadFrom = null;
        await Future.delayed(const Duration(seconds: 2));  // ozark-update reading the file
        _log('[update] Received $_uploadName: staged as version 1.2.0');
        _update.addAll({
          'available.newer': 'yes',
          'available.version': '1.2.0',
          'available.build': '130',
          'available.notes': 'Sent from the phone app ($_uploadName)',
          'available.checked': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
          'available.source': 'phone',
          'downloaded': 'yes',
        });
        return {'version': '1.2.0', 'build': '130', 'sha256': 'mock'};
      case 'system.update.upload.cancel':
        if (_uploadFrom == s) {
          _log('[update] Upload cancelled');
          _uploadFrom = null;
        }
        return {'ok': true};
      case 'system.reboot':
        if (p['confirm'] != true) _bad('confirm: true');
        _log('[system] Rebooting (offline 15 s)');
        Timer(const Duration(milliseconds: 300), () => goOffline(const Duration(seconds: 15)));
        return {'ok': true};
    }
    throw RemoteException('unknown_method', 'No method $method');
  }

  // --- Pairing ------------------------------------------------------------

  Map<String, dynamic> _pairRequest(_Session s, Map<String, dynamic> p) {
    final now = DateTime.now();
    final current = _pairing;
    if (current != null && now.isBefore(current.expires) && current.session != s) {
      throw RemoteException('busy', 'Another phone is pairing; try again in a moment');
    }
    if (now.difference(_lastPairRequest) < const Duration(seconds: 5)) {
      throw RemoteException('busy', 'Wait a few seconds and try again');
    }
    _lastPairRequest = now;
    final code = List.generate(6, (_) => _rand.nextInt(10)).join();
    final pairing = _Pairing(code, '${p['name'] ?? 'Phone'}', '${p['platform'] ?? ''}',
        now.add(const Duration(seconds: pairSeconds)), s);
    _pairing = pairing;
    onCode?.call(code);
    _banner(pairing);
    return {'expires_in': pairSeconds, 'digits': 6};
  }

  Map<String, dynamic> _pairConfirm(_Session s, Map<String, dynamic> p) {
    final pairing = _pairing;
    if (pairing == null || pairing.session != s || DateTime.now().isAfter(pairing.expires)) {
      throw RemoteException('no_pairing', 'Ask for a code first (pair.request)');
    }
    if ('${p['code'] ?? ''}' != pairing.code) {
      pairing.wrong++;
      final left = 5 - pairing.wrong;
      if (left <= 0) {
        _pairing = null;
        _log('[pair] Too many wrong codes');
        throw RemoteException('wrong_code', 'Wrong code too many times; start again');
      }
      throw RemoteException('wrong_code', 'Wrong code, $left tries left');
    }
    _pairing = null;
    final id = _randomString(8);
    final token = _randomString(43);
    final now = DateTime.now().toIso8601String();
    _clients[id] = {'token': token, 'name': pairing.name, 'platform': pairing.platform, 'created': now, 'last_seen': now};
    _saveClients();
    s.clientId = id;
    _log('[pair] Paired ${pairing.name} as $id');
    return {'token': token, ..._welcome(id)};
  }

  void _banner(_Pairing p) {
    if (quiet) return;
    final left = p.expires.difference(DateTime.now()).inSeconds;
    print('');
    print('  +--------------------------------------+');
    print('  |  Pairing code for ${p.name.padRight(19).substring(0, 19)}|');
    print('  |                                      |');
    print('  |          ${p.code.split('').join(' ')}                 |');
    print('  |                                      |');
    print('  |  (on the radio\'s screen; ${'$left'.padLeft(3)} s left) |');
    print('  +--------------------------------------+');
    print('');
  }

  String _randomString(int n) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(n, (_) => chars[_rand.nextInt(chars.length)]).join();
  }

  void _loadClients() {
    final f = clientsFile;
    if (f == null || !f.existsSync()) return;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      j.forEach((k, v) => _clients[k] = Map<String, dynamic>.from(v as Map));
    } catch (_) {}
  }

  void _saveClients() {
    final f = clientsFile;
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(_clients));
    } catch (_) {}
  }

  // --- State --------------------------------------------------------------

  late Map<String, dynamic> _dash, _media, _lighting, _vehicle, _update, _hotspot;
  late Map<String, Map<String, dynamic>> _bands;  // fm, am: value, presets
  String _band = 'fm';
  // Where each source's position was, and when (positions count on while playing)
  final _posAt = <String, DateTime>{};
  final _playlist = const [
    ('Take It Easy', 'Eagles', 'Eagles', 211000),
    ('Ramblin\' Man', 'The Allman Brothers Band', 'Brothers and Sisters', 288000),
    ('Mountain Song', 'Jane\'s Addiction', 'Nothing\'s Shocking', 223000),
    ('Tennessee Whiskey', 'Chris Stapleton', 'Traveller', 293000),
  ];
  int _track = 0;

  Map<String, dynamic> get _bandState => _bands[_band]!;

  void _initState() {
    _bands = {
      'fm': {'value': 1003, 'presets': [1015, 1035, 0, 0, 0, 0]},
      'am': {'value': 101, 'presets': [0, 0, 0, 0, 0, 0]},
    };
    _media = {
      'active': 'radio',
      'radio': {'available': true, 'playing': true},
      'bluetooth': <String, dynamic>{'available': true, 'playing': false, 'device': 'Pixel 8', 'position_ms': 71000},
      'local': {'available': false, 'playing': false, 'title': '', 'artist': '', 'album': '', 'position_ms': 0, 'duration_ms': -1},
    };
    _setTrack(0, keepPosition: true);
    _dash = {
      'volume': 25,
      'brightness': 255,
      'mode': 'light',
      'color': '#c8602b',
      'page': 'Media',
      'pages': ['Android Auto', 'Media', 'Vehicle', 'Camera', 'Accessories', 'Settings'],
    };
    Map<String, dynamic> look(String color, int pattern, int brightness) =>
        {'color': color, 'color2': '#0078ff', 'background': '#000000', 'pattern': pattern, 'speed': 128, 'brightness': brightness};
    _lighting = {
      'status': {'connected': true, 'firmware': 'mock-1.0', 'max_leds': 600, 'type': 'ozark', 'port': 'mock'},
      'zones': {'F': look('#00ff40', 2, 255), 'R': look('#ff0050', 1, 255), 'E': look('#ff0000', 1, 200)},
    };
    _vehicle = {
      'status': {
        'obd': {'state': 'connected', 'message': 'Connected: SAE J1850 VPW (mock)', 'protocol': 'SAE J1850 VPW'},
        'tpms': {'ble': true, 'hub': false, 'message': 'Listening for tire sensors', 'seen': 4},
        'hub': {'state': 'no-hub', 'message': 'No hub set up', 'forwarding': false, 'url': '', 'last_sent': ''},
        'illumination': {'ok': true, 'on': false, 'line': '', 'message': ''},
      },
      'values': {'speed_kmh': 0.0, 'rpm': 750, 'coolant_c': 88, 'intake_c': 24, 'voltage_v': 14.2, 'fuel_pct': 63, 'load_pct': 18, 'ambient_c': 18},
      'tires': {
        'front_left': {'pressure_kpa': 241, 'temp_c': 27},
        'front_right': {'pressure_kpa': 238, 'temp_c': 27},
        'rear_left': {'pressure_kpa': 172, 'temp_c': 26, 'low': true},
        'rear_right': {'pressure_kpa': 240, 'temp_c': 26},
      },
      'dtcs': {
        'ok': true,
        'stored': [
          {'code': 'P0442', 'description': 'Evaporative emission system leak detected (small leak)', 'ecu': '7E8'}
        ],
        'pending': [],
        'permanent': [],
      },
    };
    // As `ozark-update status` prints it
    _update = {
      'version': '1.0.0',
      'build': '110',
      'slot': 'a',
      'supported': 'yes',
      'busy': 'no',
      'feed': 'https://updates.example.com/ozark/feed.json',
      'auto': 'yes',
      'state': '',
      'downloaded': 'no',
    };
    _hotspot = {'name': 'Ozark-$name', 'password': 'trailready'};
    // Map literals nested inside get narrow types (Map<String, Object>) that
    // refuse other values later: make every level plain JSON maps and lists
    _bands = {for (final e in _bands.entries) e.key: _plain(e.value)};
    _media = _plain(_media);
    _lighting = _plain(_lighting);
    _vehicle = _plain(_vehicle);
    for (final s in ['radio', 'bluetooth', 'local']) {
      _posAt[s] = DateTime.now();
    }
  }

  static Map<String, dynamic> _plain(Map<String, dynamic> m) =>
      jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

  void _setTrack(int i, {bool keepPosition = false}) {
    _track = i % _playlist.length;
    final (title, artist, album, duration) = _playlist[_track];
    final bt = _media['bluetooth'] as Map<String, dynamic>;
    bt.addAll({'title': title, 'artist': artist, 'album': album, 'duration_ms': duration});
    if (!keepPosition) bt['position_ms'] = 0;
    _posAt['bluetooth'] = DateTime.now();
  }

  Map<String, dynamic> _source(String source) {
    final s = _media[source];
    if (s is! Map<String, dynamic>) _bad('source: radio, bluetooth or local');
    return s;
  }

  String _unavailable(String source) => switch (source) {
        'bluetooth' => 'Nothing is playing over Bluetooth',
        'local' => 'No music files on the radio',
        _ => 'No radio tuner is loaded',
      };

  /// Positions up to now (frozen into the state while playing).
  void _settlePositions() {
    final now = DateTime.now();
    for (final source in ['bluetooth', 'local']) {
      final s = _media[source] as Map<String, dynamic>;
      if (s['playing'] == true) {
        final dur = s['duration_ms'] as int;
        var pos = (s['position_ms'] as int) + now.difference(_posAt[source]!).inMilliseconds;
        if (dur > 0) pos = min(pos, dur);
        s['position_ms'] = pos;
      }
      _posAt[source] = now;
    }
  }

  void _mediaAction(String source, String action) {
    final s = _source(source);
    if (s['available'] != true) _bad(_unavailable(source));
    _settlePositions();
    switch (action) {
      case 'play':
        s['playing'] = true;
      case 'pause':
        s['playing'] = false;
      case 'toggle':
        s['playing'] = s['playing'] != true;
      case 'next' || 'previous':
        final forward = action == 'next';
        if (source == 'bluetooth') {
          // "previous" past the first 3 s restarts the song, like a phone
          if (!forward && (s['position_ms'] as int) > 3000) {
            s['position_ms'] = 0;
          } else {
            _setTrack(_track + (forward ? 1 : -1));
          }
        } else if (source == 'radio') {
          // Next / previous saved station, or a step when there are none
          final presets = (_bandState['presets'] as List).cast<int>().where((v) => v > 0).toList()..sort();
          final now = _bandState['value'] as int;
          int next = now;
          if (presets.isNotEmpty) {
            next = forward
                ? presets.firstWhere((v) => v > now, orElse: () => presets.first)
                : presets.lastWhere((v) => v < now, orElse: () => presets.last);
          }
          _tune(next == now ? now + (forward ? 2 : -2) : next);
        }
    }
    if (s['playing'] == true) {
      // One source plays at a time
      for (final other in ['radio', 'bluetooth', 'local']) {
        if (other != source) (_media[other] as Map<String, dynamic>)['playing'] = false;
      }
      _media['active'] = source;
    }
  }

  (int, int) get _limits => _band == 'fm' ? (879, 1079) : (53, 170);

  void _tune(int value) {
    final (lo, hi) = _limits;
    _bandState['value'] = value.clamp(lo, hi);
  }

  Map<String, dynamic> _radioState() {
    final fm = _band == 'fm';
    final v = _bandState['value'] as int;
    String label(int value) => value == 0 ? '' : fm ? (value / 10).toStringAsFixed(1) : '${value * 10}';
    final (lo, hi) = _limits;
    return {
      ..._media['radio'] as Map<String, dynamic>,
      'band': _band,
      'value': v,
      'freq_hz': fm ? v * 100000 : v * 10000,
      'label': label(v),
      'unit': fm ? 'MHz' : 'kHz',
      'title': '${label(v)} ${fm ? 'MHz' : 'kHz'}',
      'min': lo,
      'max': hi,
      'presets': [
        for (var i = 0; i < 6; i++)
          {'index': i, 'value': (_bandState['presets'] as List)[i], 'label': label((_bandState['presets'] as List)[i] as int)}
      ],
    };
  }

  Map<String, dynamic> _dashState() {
    _settlePositions();
    return {
      ..._dash,
      'media': {
        'active': _media['active'],
        'radio': _radioState(),
        'bluetooth': Map<String, dynamic>.from(_media['bluetooth'] as Map),
        'local': Map<String, dynamic>.from(_media['local'] as Map),
      },
    };
  }

  Map<String, dynamic> _dashChanged() {
    _event('dash.state', _dashState());
    return {'ok': true};
  }

  // --- Things that change by themselves --------------------------------------

  void _onTick() {
    _pairingTimeout();
    // The song ends: the next one starts, as the phone would
    final bt = _media['bluetooth'] as Map<String, dynamic>;
    if (bt['playing'] == true) {
      final pos = (bt['position_ms'] as int) + DateTime.now().difference(_posAt['bluetooth']!).inMilliseconds;
      if (pos >= (bt['duration_ms'] as int)) {
        _settlePositions();
        _setTrack(_track + 1);
        _event('dash.state', _dashState());
      }
    }
  }

  void _pairingTimeout() {
    final p = _pairing;
    if (p != null && DateTime.now().isAfter(p.expires)) {
      _pairing = null;
      _log('[pair] Code for ${p.name} expired');
    }
  }

  // A gentle drive: speed wanders between a stop and highway speed
  double _target = 0;
  int _ticks = 0;

  void _driveVehicle() {
    _ticks++;
    final v = _vehicle['values'] as Map<String, dynamic>;
    if (_ticks % 20 == 0) _target = [0.0, 48.0, 72.0, 105.0][_rand.nextInt(4)];
    final speed = (v['speed_kmh'] as num).toDouble();
    final next = speed + (_target - speed) * 0.15 + (_rand.nextDouble() - 0.5) * 1.5;
    final kmh = next < 1 && _target == 0 ? 0.0 : max(0.0, next);
    v['speed_kmh'] = double.parse(kmh.toStringAsFixed(1));
    v['rpm'] = kmh == 0 ? 700 + _rand.nextInt(100) : (900 + kmh * 18 + _rand.nextInt(150)).round();
    v['load_pct'] = (12 + kmh / 4 + _rand.nextInt(8)).round();
    v['coolant_c'] = (min(92, (v['coolant_c'] as num) + (_rand.nextBool() ? 0.2 : -0.1)) * 10).round() / 10;
    v['voltage_v'] = double.parse((14.0 + _rand.nextDouble() * 0.4).toStringAsFixed(1));
    if (_ticks % 30 == 0) v['fuel_pct'] = max(5, (v['fuel_pct'] as num).round() - 1);
    _event('vehicle.values', v);
  }
}
