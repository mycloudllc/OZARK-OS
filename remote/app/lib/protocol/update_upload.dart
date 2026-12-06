import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// Sends an update file (.swu) to the radio in pieces
/// (system.update.upload.*, PROTOCOL.md). The radio checks it and stages it;
/// installing is done on the radio (Settings > Update).
class UpdateUpload {
  /// The radio's calls (RadioModel.call)
  final Future<dynamic> Function(String method, [Map<String, dynamic>? params]) call;
  /// Pieces sent before waiting for the first answer: keeps the link busy
  /// (4 over Wi-Fi; 2 over Bluetooth, where each takes a second or so)
  final int window;
  UpdateUpload(this.call, {this.window = 4});
  bool _cancelled = false;

  void cancel() => _cancelled = true;

  /// Sends [data] ([size] bytes, called [name]); [onProgress] gets the bytes
  /// the radio has. Returns the radio's answer: `version`, `build`, `sha256`.
  Future<Map<String, dynamic>> send(String name, int size, Stream<List<int>> data,
      {void Function(int sent)? onProgress}) async {
    final begin = await call('system.update.upload.begin', {'name': name, 'size': size});
    final chunk = begin is Map && begin['chunk'] is int ? begin['chunk'] as int : 32 * 1024;

    var offset = 0;
    var carry = Uint8List(0);
    final inFlight = <Future<void>>[];
    var acked = 0;
    // The first piece the radio refused (pieces in flight report here, not as
    // errors nobody is waiting for)
    Object? failure;

    Future<void> piece(Uint8List bytes) {
      final at = offset;
      offset += bytes.length;
      return call('system.update.upload.chunk', {'offset': at, 'data': base64Encode(bytes)}).then((_) {
        if (at + bytes.length > acked) acked = at + bytes.length;
        onProgress?.call(acked);
      }, onError: (Object e) {
        failure ??= e;
      });
    }

    void check() {
      final f = failure;
      if (f != null) throw f;
      if (_cancelled) throw const UploadCancelled();
    }

    Future<void> queue(Uint8List bytes) async {
      check();
      inFlight.add(piece(bytes));
      if (inFlight.length >= window) await inFlight.removeAt(0);
      check();
    }

    try {
      await for (final part in data) {
        // Join what's left over with this part, cut it into pieces
        final joined = Uint8List(carry.length + part.length)
          ..setRange(0, carry.length, carry)
          ..setRange(carry.length, carry.length + part.length, part);
        var start = 0;
        while (joined.length - start >= chunk) {
          await queue(Uint8List.sublistView(joined, start, start + chunk));
          start += chunk;
        }
        carry = Uint8List.fromList(Uint8List.sublistView(joined, start));
      }
      if (carry.isNotEmpty) await queue(carry);
      await Future.wait(inFlight);
      check();
      final done = await call('system.update.upload.finish');
      return done is Map ? Map<String, dynamic>.from(done) : <String, dynamic>{};
    } catch (e) {
      // Tell the radio to drop the part it has (best effort)
      unawaited(Future.wait(inFlight).whenComplete(() {
        call('system.update.upload.cancel').catchError((_) => null);
      }));
      rethrow;
    }
  }
}

class UploadCancelled implements Exception {
  const UploadCancelled();
  @override
  String toString() => 'Cancelled';
}
