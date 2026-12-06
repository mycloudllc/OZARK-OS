import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../protocol/update_upload.dart';
import 'common.dart';
import 'theme.dart';

/// The radio's software (system.update.status: `ozark-update status`): the
/// version it runs, an update waiting or found, checking the feed, and
/// sending an update file from the phone. Installing is done on the radio.
class UpdateSection extends StatefulWidget {
  final Map<String, dynamic> status;
  final Map<String, dynamic> info;
  /// Reload the status (after a check, an upload)
  final Future<void> Function() onRefresh;
  const UpdateSection({super.key, required this.status, required this.info, required this.onRefresh});
  @override
  State<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<UpdateSection> {
  bool _checking = false;
  // Sending a file
  UpdateUpload? _upload;
  String _fileName = '';
  int _sent = 0, _size = 0;
  String? _uploadResult;
  bool _uploadOk = false;
  DateTime? _started;

  String _s(String key) => '${widget.status[key] ?? ''}'.trim();

  static String _version(String v, String build) => [if (v.isNotEmpty) v, if (build.isNotEmpty) '(build $build)'].join(' ');

  static String _mb(int bytes) => (bytes / 1048576).toStringAsFixed(bytes < 10 * 1048576 ? 1 : 0);

  Future<void> _check() async {
    setState(() => _checking = true);
    await act(context, () => RadioScope.read(context).call('system.update.check'));
    await widget.onRefresh();
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _pickAndSend() async {
    final radio = RadioScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = await FilePicker.platform.pickFiles(type: FileType.any, withReadStream: true);
    final file = picked?.files.single;
    final stream = file?.readStream;
    if (file == null || stream == null || !mounted) return;
    if (!file.name.toLowerCase().endsWith('.swu')) {
      messenger.showSnackBar(SnackBar(content: Text('${file.name} isn\'t an update file: they end in .swu')));
      return;
    }
    // Over Bluetooth LE each piece takes a second or so: fewer in flight
    final upload = UpdateUpload(radio.call, window: radio.transportKind == 'Bluetooth' ? 2 : 4);
    setState(() {
      _upload = upload;
      _fileName = file.name;
      _size = file.size;
      _sent = 0;
      _uploadResult = null;
      _started = DateTime.now();
    });
    try {
      final r = await upload.send(file.name, file.size, stream, onProgress: (sent) {
        if (mounted) setState(() => _sent = sent);
      });
      _uploadOk = true;
      _uploadResult = 'Version ${_version('${r['version'] ?? ''}', '${r['build'] ?? ''}')} is on the radio. '
          'Install it there: Settings > Update.';
    } on UploadCancelled {
      _uploadOk = false;
      _uploadResult = null;
    } catch (e) {
      _uploadOk = false;
      _uploadResult = '$e';
    }
    if (!mounted) return;
    setState(() => _upload = null);
    await widget.onRefresh();
  }

  Future<void> _restart() async {
    final radio = RadioScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restart into the new version?'),
        content: const Text('The radio restarts and runs the update. If it doesn\'t start properly, it goes back to '
            'the version it runs now by itself.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Restart')),
        ],
      ),
    );
    if (ok == true && mounted) await act(context, () => radio.call('system.reboot', {'confirm': true}));
  }

  @override
  Widget build(BuildContext context) {
    final radio = RadioScope.of(context);
    final theme = Theme.of(context);
    final st = widget.status;
    final version = _s('version').isNotEmpty ? _s('version') : '${widget.info['version'] ?? ''}';
    final build = _s('build').isNotEmpty ? _s('build') : '${widget.info['build'] ?? ''}';
    final slot = _s('slot').isNotEmpty ? _s('slot') : '${widget.info['slot'] ?? ''}';
    final supported = _s('supported') != 'no';
    final busy = _s('busy') == 'yes';
    final state = _s('state');
    final newer = _s('available.newer') == 'yes';
    final downloaded = _s('downloaded') == 'yes';
    final fromPhone = _s('available.source') == 'phone';
    final checked = int.tryParse(_s('available.checked'));
    final feed = _s('feed');
    final notes = _s('available.notes').replaceAll(r'\n', '\n');
    final wifi = radio.transportKind == 'Wi-Fi';

    final (statusText, statusColor) = busy || state == 'installing'
        ? ('Installing', Ozark.warning)
        : state == 'pending'
            ? ('Restart to finish', Ozark.warning)
            : newer
                ? ('Update available', Ozark.accent)
                : st.isEmpty
                    ? ('Unknown', Ozark.muted)
                    : ('Up to date', Ozark.accent);

    return Column(children: [
      // What runs now
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Ozark.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.memory, color: Ozark.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Ozark OS', style: theme.textTheme.labelMedium),
                Text(version.isEmpty ? 'Unknown version' : version, style: theme.textTheme.titleLarge),
              ]),
            ),
            Pill(text: statusText, color: statusColor),
          ]),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: StatTile(icon: Icons.tag, value: build.isEmpty ? '–' : build, label: 'Build')),
            Expanded(
              child: StatTile(icon: Icons.sd_card_outlined, value: slot.isEmpty ? '–' : slot.toUpperCase(), label: 'System slot'),
            ),
          ]),
          if (widget.info['uptime_s'] != null) ...[
            const SizedBox(height: 14),
            StatTile(
              icon: Icons.timer_outlined,
              value: '${(asInt(widget.info['uptime_s']) / 3600).toStringAsFixed(1)} h',
              label: 'On since the last start',
            ),
          ],
        ]),
      ),

      // Installed, waiting for a restart / failed / installing
      if (state == 'pending')
        _Banner(
          icon: Icons.restart_alt,
          color: Ozark.accent,
          title: 'Version ${_version(_s('state.version'), _s('state.build'))} is installed',
          text: 'Restart the radio to start it.',
          action: FilledButton(onPressed: _restart, child: const Text('Restart now')),
        )
      else if (state == 'failed' && _s('state.reason').isNotEmpty)
        _Banner(
          icon: Icons.error_outline,
          color: Ozark.danger,
          title: 'The last update didn\'t install',
          text: _s('state.reason'),
        )
      else if (busy || state == 'installing')
        const _Banner(
          icon: Icons.downloading,
          color: Ozark.warning,
          title: 'Installing on the radio',
          text: 'Keep the radio powered until it\'s done.',
          progress: true,
        ),

      // An update the feed found, or a file sent from the phone
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Updates', style: theme.textTheme.titleMedium)),
            if (checked != null && !fromPhone)
              Text('Checked ${_ago(DateTime.fromMillisecondsSinceEpoch(checked * 1000))}', style: theme.textTheme.labelMedium),
          ]),
          const SizedBox(height: 12),
          if (newer) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Icon(Icons.system_update, color: Ozark.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Version ${_version(_s('available.version'), _s('available.build'))}',
                        style: theme.textTheme.titleMedium),
                    Text(
                      fromPhone
                          ? 'Sent from the phone: ready to install'
                          : downloaded
                              ? 'Downloaded: ready to install'
                              : 'Available to download',
                      style: theme.textTheme.labelMedium,
                    ),
                  ]),
                ),
              ]),
            ),
            if (notes.isNotEmpty && !fromPhone) ...[
              const SizedBox(height: 10),
              Text(notes, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 10),
            Text('Install it on the radio: Settings > Update. It warns there not to cut the power while it installs.',
                style: theme.textTheme.bodySmall),
          ] else
            Text(
              feed.isEmpty
                  ? 'No update address is set. Set one on the radio (Settings > Update), or send an update file below.'
                  : 'This version is the newest the update address offers.',
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: _checking
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh, size: 18),
            label: Text(_checking ? 'Checking…' : 'Check for updates'),
            onPressed: _checking || feed.isEmpty || busy ? null : _check,
          ),
        ]),
      ),

      // Send a file from the phone
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Ozark.cardHigh, borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.upload_file, color: Ozark.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Send an update file', style: theme.textTheme.titleMedium),
                Text('A .swu file from this phone', style: theme.textTheme.labelMedium),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          if (_upload != null) ...[
            Text(_fileName, style: theme.textTheme.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _size > 0 && _sent < _size ? _sent / _size : null,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text(
                _sent >= _size && _size > 0
                    ? 'Checking the file on the radio…'
                    : '${_mb(_sent)} of ${_mb(_size)} MB${_speed()}',
                style: theme.textTheme.labelMedium,
              ),
              const Spacer(),
              if (_sent < _size)
                TextButton(onPressed: () => _upload?.cancel(), child: const Text('Cancel')),
            ]),
          ] else ...[
            if (_uploadResult != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Pill(
                  icon: _uploadOk ? Icons.check_circle : Icons.error_outline,
                  color: _uploadOk ? Ozark.accent : Ozark.danger,
                  text: _uploadResult!,
                ),
              ),
            if (!wifi) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  radio.transportKind == 'Bluetooth Classic'
                      ? 'Over Bluetooth Classic: roughly 10 to 20 minutes for a 130 MB update. Android Auto keeps '
                          'running; keep the phone near the radio and the app open.'
                      : 'Over Bluetooth LE this takes a while: tens of minutes for a 130 MB update. Android Auto '
                          'keeps running; keep the phone near the radio and the app open.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (radio.classicAvailable)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.bluetooth_connected, size: 18),
                    label: const Text('Switch to Bluetooth Classic (faster)'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      if (!await radio.switchToClassic()) {
                        messenger.showSnackBar(const SnackBar(
                            content: Text('Bluetooth Classic didn\'t connect. Is the phone paired with the radio '
                                'in its Bluetooth settings?')));
                      }
                    },
                  ),
                ),
            ],
            if (!supported)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('This radio\'s SD card can\'t take updates (it needs the A/B layout).',
                    style: theme.textTheme.bodySmall),
              ),
            FilledButton.icon(
              icon: const Icon(Icons.folder_open, size: 18),
              label: const Text('Choose a file'),
              onPressed: supported && !busy ? _pickAndSend : null,
            ),
          ],
        ]),
      ),
    ]);
  }

  String _speed() {
    final started = _started;
    if (started == null || _sent == 0) return '';
    final secs = DateTime.now().difference(started).inMilliseconds / 1000;
    if (secs < 1) return '';
    final rate = _sent / secs;
    final left = ((_size - _sent) / rate).round();
    return ' · ${(rate / 1048576).toStringAsFixed(1)} MB/s · ${left >= 60 ? '${left ~/ 60} min' : '$left s'} left';
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final Widget? action;
  final bool progress;
  const _Banner({required this.icon, required this.color, required this.title, required this.text, this.action, this.progress = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Ozark.radius),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: theme.textTheme.titleMedium?.copyWith(color: color)),
              const SizedBox(height: 2),
              Text(text, style: theme.textTheme.bodyMedium),
            ]),
          ),
        ]),
        if (progress) ...[
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(color: color, minHeight: 6)),
        ],
        if (action != null) ...[const SizedBox(height: 12), Align(alignment: Alignment.centerRight, child: action)],
      ]),
    );
  }
}
