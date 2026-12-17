import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_capabilities.dart';
import '../core/ble/treadmill_monitor.dart';
import 'treadmill_diagnostics.dart';

class TreadmillDetails extends StatefulWidget {
  const TreadmillDetails({
    super.key,
    required this.session,
    required this.scan,
  });

  final BleSession session;
  final ScanDetails scan;

  @override
  State<TreadmillDetails> createState() => _TreadmillDetailsState();
}

class _TreadmillDetailsState extends State<TreadmillDetails>
    with AutomaticKeepAliveClientMixin {
  late final _discovery = _startMonitor();
  TreadmillMonitor? _monitor;

  // Scrolling the details out of view must not restart subscriptions.
  @override
  bool get wantKeepAlive => true;

  Future<TreadmillMonitor> _startMonitor() async {
    final capabilities = await discoverTreadmillCapabilities(widget.session);
    if (!mounted) throw GattFailure.disconnected;
    final monitor = TreadmillMonitor(
      widget.session,
      capabilities,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _monitor = monitor;
    unawaited(monitor.start());
    return monitor;
  }

  @override
  void dispose() {
    unawaited(_monitor?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<TreadmillMonitor>(
      future: _discovery,
      builder: (context, snapshot) {
        final monitor = snapshot.data;
        if (monitor == null && !snapshot.hasError) {
          return const Text('Checking FTMS support…');
        }
        final diagnostics = monitor == null
            ? TreadmillDiagnostics.failed(
                widget.scan,
                _discoveryError(snapshot.error),
              )
            : TreadmillDiagnostics.connected(widget.scan, monitor);
        return _DiagnosticView(diagnostics);
      },
    );
  }
}

class _DiagnosticView extends StatelessWidget {
  const _DiagnosticView(this.diagnostics);

  final TreadmillDiagnostics diagnostics;

  Future<void> _copyReport(BuildContext context) async {
    final platform =
        '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    final report = diagnostics.report(platform);
    var message = 'Diagnostics copied without device name or ID.';
    try {
      await Clipboard.setData(ClipboardData(text: report));
    } on PlatformException {
      message = 'Could not copy diagnostics. Please try again.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        OutlinedButton(
          onPressed: () => _copyReport(context),
          child: const Text('Copy diagnostics'),
        ),
        _detail('Scan', diagnostics.scanMode),
        _detail('Advertised services', diagnostics.advertisedServices),
        for (final section in diagnostics.sections) ...[
          const Divider(height: 32),
          Text(section.heading, style: Theme.of(context).textTheme.titleMedium),
          for (final row in section.rows.entries) _detail(row.key, row.value),
        ],
      ],
    );
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

String _discoveryError(Object? error) => switch (error) {
  GattFailure.timedOut => 'FTMS discovery timed out. Disconnect and try again.',
  GattFailure.ambiguous =>
    'Duplicate Bluetooth identifiers. FTMS support is unclear.',
  GattFailure.disconnected => 'Connection lost during FTMS discovery.',
  _ => 'FTMS discovery failed. Disconnect and try again.',
};
