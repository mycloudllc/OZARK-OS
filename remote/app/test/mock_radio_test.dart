// The app's protocol code (WebSocket transport + client) against the mock
// radio in tool/mock_radio.dart, over a real socket on this machine.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ozark_remote/protocol/client.dart';
import 'package:ozark_remote/protocol/update_upload.dart';
import 'package:ozark_remote/protocol/ws_transport.dart';

import '../tool/mock_radio.dart';

void main() {
  late MockRadio radio;
  late Completer<String> code;

  setUp(() async {
    code = Completer<String>();
    radio = MockRadio(name: 'ozark-test', port: 0, quiet: true, onCode: (c) {
      if (!code.isCompleted) code.complete(c);
    });
    await radio.start();
  });

  tearDown(() => radio.stop());

  Future<RemoteClient> connect() async {
    final t = await WsTransport.connect('127.0.0.1:${radio.port}');
    return RemoteClient(t);
  }

  Future<String> pair(RemoteClient c) async {
    await c.call('pair.request', {'name': 'Test phone', 'platform': 'test'});
    final r = await c.call('pair.confirm', {'code': await code.future}) as Map<String, dynamic>;
    return r['token'] as String;
  }

  test('info, then everything else needs pairing', () async {
    final c = await connect();
    final info = await c.call('info') as Map<String, dynamic>;
    expect(info['name'], 'ozark-test');
    expect(() => c.call('state.get'), throwsA(isA<RemoteError>().having((e) => e.code, 'code', 'unauthorized')));
    await c.close();
  });

  test('pairs with the code, then signs in with the token', () async {
    final c = await connect();
    final token = await pair(c);
    final state = await c.call('state.get') as Map<String, dynamic>;
    expect(state.keys, containsAll(['dash', 'lighting', 'vehicle']));
    await c.close();

    final again = await connect();
    final hello = await again.call('hello', {'token': token}) as Map<String, dynamic>;
    expect(hello['name'], 'ozark-test');
    await again.close();
  });

  test('wrong codes count down, then end the pairing', () async {
    final c = await connect();
    await c.call('pair.request', {'name': 'Test phone'});
    for (var i = 0; i < 4; i++) {
      await expectLater(c.call('pair.confirm', {'code': 'nope'}),
          throwsA(isA<RemoteError>().having((e) => e.message, 'message', contains('tries left'))));
    }
    await expectLater(c.call('pair.confirm', {'code': 'nope'}),
        throwsA(isA<RemoteError>().having((e) => e.message, 'message', contains('start again'))));
    await c.close();
  });

  test('a removed phone gets unauthorized', () async {
    final c = await connect();
    final token = await pair(c);
    radio.revokeAll();
    await c.transport.done;

    final again = await connect();
    await expectLater(again.call('hello', {'token': token}),
        throwsA(isA<RemoteError>().having((e) => e.code, 'code', 'unauthorized')));
    await again.close();
  });

  test('a change comes back as a dash.state event', () async {
    final c = await connect();
    await pair(c);
    final event = c.events.firstWhere((e) => e.key == 'dash.state');
    await c.call('dash.volume', {'value': 42});
    expect(((await event).value as Map)['volume'], 42);
    expect(() => c.call('dash.volume', {'value': 400}),
        throwsA(isA<RemoteError>().having((e) => e.code, 'code', 'bad_params')));
    await c.close();
  });

  test('radio: tune, step, presets', () async {
    final c = await connect();
    await pair(c);
    Future<Map> radioState() async => ((await c.call('state.get') as Map)['dash']['media']['radio']) as Map;
    await c.call('radio.tune', {'value': 1015});
    expect((await radioState())['label'], '101.5');
    await c.call('radio.step', {'delta': 2});
    expect((await radioState())['value'], 1017);
    await c.call('radio.save_preset', {'index': 3});
    await c.call('radio.tune', {'value': 900});
    await c.call('radio.preset', {'index': 3});
    expect((await radioState())['value'], 1017);
    await c.close();
  });

  test('vehicle values keep arriving', () async {
    final c = await connect();
    await pair(c);
    final values = await c.events.firstWhere((e) => e.key == 'vehicle.values').timeout(const Duration(seconds: 3));
    expect((values.value as Map).containsKey('speed_kmh'), isTrue);
    await c.close();
  });

  test('an update file goes over in pieces and is staged', () async {
    final c = await connect();
    await pair(c);
    // 200 KB in odd-sized parts, as a file stream would come
    const size = 200 * 1024 + 123;
    Stream<List<int>> file() async* {
      var left = size;
      while (left > 0) {
        final n = left < 7000 ? left : 7000;
        yield List<int>.filled(n, 0x5a);
        left -= n;
      }
    }

    var progress = 0;
    final upload = UpdateUpload((m, [p]) => c.call(m, p));
    final r = await upload.send('ozark-os-1.2.0.swu', size, file(), onProgress: (n) => progress = n);
    expect(progress, size);
    expect(r['version'], '1.2.0');
    final status = await c.call('system.update.status') as Map;
    expect(status['available.source'], 'phone');
    expect(status['downloaded'], 'yes');
    await c.close();
  });

  test('a file that isn\'t .swu is refused', () async {
    final c = await connect();
    await pair(c);
    final upload = UpdateUpload((m, [p]) => c.call(m, p));
    await expectLater(upload.send('photo.jpg', 10, Stream.value(List<int>.filled(10, 1))),
        throwsA(isA<RemoteError>().having((e) => e.code, 'code', 'bad_params')));
    await c.close();
  });

  test('dropping the link closes the app\'s transport', () async {
    final c = await connect();
    await pair(c);
    radio.dropAll(log: false);
    await c.transport.done.timeout(const Duration(seconds: 3));
  });
}
