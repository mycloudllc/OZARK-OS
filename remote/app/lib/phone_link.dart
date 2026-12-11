import 'dart:io';

import 'package:flutter/services.dart';

/// The phone's notifications and calls, on to the radio (Android only; the
/// native side is android/.../PhoneBridge.kt). iOS doesn't let an app read
/// other apps' notifications or the phone's calls.
class PhoneLink {
  static const _channel = MethodChannel('ozark/phone');

  static bool get supported => Platform.isAndroid;

  /// What Android has allowed and what's on: notificationAccess, apps (the
  /// chosen packages), calls, callsGranted, background
  Map<String, dynamic> status = {};

  /// From the phone: a notification to send, one taken back, a call's state
  void Function(Map<String, dynamic> notification)? onNotification;
  void Function(String id)? onNotificationRemoved;
  void Function(Map<String, dynamic> call)? onCall;

  /// Which way the truck is going (the GPS course, degrees from north), for
  /// the radio's compass
  void Function(double heading)? onHeading;

  PhoneLink() {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      final args = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : <String, dynamic>{};
      switch (call.method) {
        case 'notification':
          onNotification?.call(args);
        case 'notification_removed':
          onNotificationRemoved?.call('${args['id']}');
        case 'call':
          onCall?.call(args);
        case 'heading':
          final h = args['heading'];
          if (h is num) onHeading?.call(h.toDouble());
      }
      return null;
    });
  }

  Future<Map<String, dynamic>> _status(Future<dynamic> f) async {
    try {
      final r = await f;
      if (r is Map) status = Map<String, dynamic>.from(r);
    } on MissingPluginException {
      // Tests, desktop
    } on PlatformException {
      // Left as it was
    }
    return status;
  }

  Future<Map<String, dynamic>> refresh() =>
      supported ? _status(_channel.invokeMethod('status')) : Future.value(status);

  bool get notificationAccess => status['notificationAccess'] == true;
  List<String> get apps => [for (final a in (status['apps'] as List? ?? const [])) '$a'];
  bool get calls => status['calls'] == true;
  bool get background => status['background'] == true;
  bool get heading => status['heading'] == true;

  /// Apps with a launcher icon: (package, name), by name
  Future<List<(String, String)>> installedApps() async {
    if (!supported) return [];
    try {
      final r = await _channel.invokeMethod<List<dynamic>>('apps') ?? [];
      return [for (final a in r) ('${(a as Map)['package']}', '${a['name']}')];
    } catch (_) {
      return [];
    }
  }

  Future<void> setApps(List<String> packages) => _status(_channel.invokeMethod('setApps', packages));

  /// Android's Notification access screen (the person turns Ozark Remote on there)
  Future<void> openNotificationAccess() async {
    try {
      await _channel.invokeMethod('openNotificationAccess');
    } catch (_) {}
  }

  /// Asks for the phone permissions the first time
  Future<void> setCalls(bool on) => _status(_channel.invokeMethod('setCalls', on));

  /// The heading for the radio's compass (asks for Location the first time)
  Future<void> setHeading(bool on) => _status(_channel.invokeMethod('setHeading', on));

  /// The background service ("Connected to the radio" notification)
  Future<void> setBackground(bool on, String radio) =>
      _status(_channel.invokeMethod('setBackground', {'on': on, 'radio': radio}));

  /// Answer, decline or end, tapped on the radio: false if there's no such call
  Future<bool> act(String action) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>(action) ?? false;
    } catch (_) {
      return false;
    }
  }
}
