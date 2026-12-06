import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'framing.dart';
import 'transport.dart';

/// The radio over Bluetooth Classic (EDR): an RFCOMM link to its Ozark Remote
/// profile (ozark-remoted, rfcomm.cpp), found by UUID. Android only (iPhones
/// don't let apps use Bluetooth Classic serial); the phone must be paired with
/// the radio in its Bluetooth settings, as it is for wireless Android Auto.
/// Several times faster than Bluetooth LE, for update files while wireless
/// Android Auto has the radio's Wi-Fi. The Android side is in MainActivity.kt.
class ClassicTransport implements Transport {
  static const uuid = '7a6f0010-5a3b-4c1e-9f2d-0c8e4b1a6d20';
  static const _channel = MethodChannel('ozark/classic');
  static const _events = EventChannel('ozark/classic/events');

  static bool get supported => Platform.isAndroid;

  final String address;
  final _messages = StreamController<String>.broadcast();
  final _done = Completer<void>();
  final _framer = LineFramer();
  StreamSubscription? _sub;
  Future<void> _queue = Future.value();

  ClassicTransport._(this.address);

  /// Connects to the radio at Bluetooth [address] (AA:BB:CC:DD:EE:FF).
  static Future<ClassicTransport> connect(String address, {Duration timeout = const Duration(seconds: 15)}) async {
    if (!supported) throw UnsupportedError('Bluetooth Classic is Android only');
    final t = ClassicTransport._(address);
    // Listen first: data can arrive right after connecting
    t._sub = _events.receiveBroadcastStream().listen(t._onEvent, onError: (_) => t._finish());
    try {
      await _channel.invokeMethod('connect', {'address': address, 'uuid': uuid}).timeout(timeout);
    } catch (e) {
      await t._sub?.cancel();
      try {
        await _channel.invokeMethod('close');
      } catch (_) {}
      rethrow;
    }
    return t;
  }

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    final data = e['data'];
    if (data is Uint8List) {
      for (final m in _framer.add(data)) {
        _messages.add(m);
      }
    }
    if (e['closed'] == true) _finish();
  }

  void _finish() {
    if (_done.isCompleted) return;
    _done.complete();
    _sub?.cancel();
    _messages.close();
  }

  @override
  Stream<String> get messages => _messages.stream;
  @override
  Future<void> get done => _done.future;
  @override
  String get kind => 'Bluetooth Classic';

  @override
  Future<void> send(String message) {
    // One write at a time, in order; a stream, so no cutting to size
    _queue = _queue.then((_) async {
      if (_done.isCompleted) return;
      await _channel.invokeMethod('write', Uint8List.fromList(utf8.encode('$message\n')));
    }).catchError((_) {});
    return _queue;
  }

  @override
  Future<void> close() async {
    try {
      await _channel.invokeMethod('close');
    } catch (_) {}
    _finish();
  }
}
