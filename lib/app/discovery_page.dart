import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_discovery.dart';
import '../core/ftms/ftms_uuids.dart';
import 'treadmill_details.dart';

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({
    super.key,
    required this.title,
    required this.transport,
  });

  final String title;
  final BleTransport transport;

  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

enum _LinkStatus {
  connecting('Connecting…'),
  connected('Connected', action: 'Disconnect'),
  disconnecting('Disconnecting…'),
  disconnectUnconfirmed(
    'Disconnect unconfirmed. The Bluetooth link may still be open.',
    action: 'Retry disconnect',
  );

  const _LinkStatus(this.label, {this.action});
  final String label;
  final String? action;
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  Stream<List<BleAdvertisement>>? _scanResults;
  bool _broadScan = false;
  String? _notice;
  BleAdvertisement? _selectedDevice;
  BleSession? _session;
  _LinkStatus _linkStatus = _LinkStatus.connecting;

  void _startScan({bool broad = false}) {
    if (_selectedDevice != null) return;
    setState(() {
      _notice = null;
      _broadScan = broad;
      _scanResults = discoverTreadmills(widget.transport, broad: broad);
    });
  }

  Future<void> _connect(BleAdvertisement device) async {
    if (_selectedDevice != null) return;
    setState(() {
      _selectedDevice = device;
      _linkStatus = _LinkStatus.connecting;
      _notice = null;
    });

    BleSession session;
    var status = _LinkStatus.connected;
    try {
      session = await widget.transport.connect(device.deviceId);
    } on BleDisconnectUnconfirmed catch (error) {
      // A timed-out connection can still need a manual disconnect.
      session = error.session;
      status = _LinkStatus.disconnectUnconfirmed;
    } catch (error) {
      if (mounted) _returnToDeviceList(_connectionErrorMessage(error));
      return;
    }

    if (!mounted) {
      await _disconnectAfterExit(session);
      return;
    }
    setState(() {
      _session = session;
      _linkStatus = status;
    });
    await _watchForDisconnect(session);
  }

  Future<void> _watchForDisconnect(BleSession session) async {
    await session.disconnected;
    if (!mounted || _session != session) return;

    final lostConnection = _linkStatus == _LinkStatus.connected;
    _returnToDeviceList(
      lostConnection
          ? 'Connection lost. Select a device to reconnect.'
          : 'Disconnected',
    );
  }

  void _returnToDeviceList(String notice) {
    setState(() {
      _session = null;
      _selectedDevice = null;
      _notice = notice;
    });
  }

  Future<void> _disconnect() async {
    final session = _session;
    if (session == null || _linkStatus == _LinkStatus.disconnecting) return;

    setState(() => _linkStatus = _LinkStatus.disconnecting);
    try {
      await session.disconnect();
    } on BleDisconnectUnconfirmed {
      if (mounted && _session == session) {
        setState(() => _linkStatus = _LinkStatus.disconnectUnconfirmed);
      }
    }
  }

  @override
  void dispose() {
    if (_session case final session?) {
      unawaited(_disconnectAfterExit(session));
    }
    super.dispose();
  }

  Future<void> _disconnectAfterExit(BleSession session) async {
    try {
      await session.disconnect();
    } on BleDisconnectUnconfirmed {
      debugPrint('Bluetooth disconnect unconfirmed after leaving the preview.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            // Keep the results while connected. A new scan starts with an empty list.
            child: StreamBuilder<List<BleAdvertisement>>(
              key: ObjectKey(_scanResults),
              stream: _scanResults,
              builder: _buildPreview,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(
    BuildContext context,
    AsyncSnapshot<List<BleAdvertisement>> snapshot,
  ) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.title,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Read-only diagnostics show capabilities and packet errors. This preview sends no treadmill commands.',
        ),
        const SizedBox(height: 20),
        if (_notice case final notice?) Text(notice),
        if (_selectedDevice case final device?)
          ..._connectionDetails(device)
        else
          ..._discoveryControls(snapshot),
      ],
    );
  }

  List<Widget> _connectionDetails(BleAdvertisement device) {
    return [
      _DeviceRow(device: device),
      Text(_linkStatus.label),
      const SizedBox(height: 12),
      if (_linkStatus.action case final action?)
        OutlinedButton(onPressed: _disconnect, child: Text(action))
      else
        const LinearProgressIndicator(),
      if (_linkStatus == _LinkStatus.connected && _session != null)
        TreadmillDetails(
          key: ObjectKey(_session),
          session: _session!,
          scan: (
            mode: _broadScan ? 'All nearby devices' : 'FTMS advertisements',
            advertisedServices: device.serviceUuids,
          ),
        ),
    ];
  }

  List<Widget> _discoveryControls(
    AsyncSnapshot<List<BleAdvertisement>> snapshot,
  ) {
    final devices = snapshot.data ?? const <BleAdvertisement>[];
    final scanning =
        snapshot.connectionState == ConnectionState.waiting ||
        snapshot.connectionState == ConnectionState.active;
    final scanFinished = snapshot.connectionState == ConnectionState.done;

    return [
      if (scanning)
        OutlinedButton(
          onPressed: () => setState(() => _scanResults = null),
          child: const Text('Cancel scan'),
        )
      else ...[
        FilledButton(
          onPressed: () => _startScan(),
          child: const Text('Scan for treadmills'),
        ),
        TextButton(
          onPressed: () => _startScan(broad: true),
          child: const Text('Scan all nearby devices'),
        ),
      ],
      const SizedBox(height: 16),
      if (scanning) const LinearProgressIndicator(),
      if (snapshot.hasError)
        Text(
          _scanErrorMessage(snapshot.error),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        )
      else if (scanFinished && devices.isEmpty)
        const Text(
          'No devices found. Check that your treadmill is nearby and broadcasting.',
        ),
      for (final device in devices)
        _DeviceRow(
          device: device,
          onConnect: scanning ? null : () => _connect(device),
        ),
    ];
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({required this.device, this.onConnect});

  final BleAdvertisement device;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final deviceId = device.deviceId;
    const visibleCharacters = 6;
    final idSuffix = deviceId.length > visibleCharacters
        ? deviceId.substring(deviceId.length - visibleCharacters)
        : deviceId;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(device.name ?? 'Unnamed device'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('ID …$idSuffix'),
          Text(
            device.serviceUuids.contains(FtmsUuids.service)
                ? 'FTMS advertised'
                : 'FTMS not advertised',
          ),
        ],
      ),
      trailing: onConnect == null
          ? null
          : TextButton(onPressed: onConnect, child: const Text('Connect')),
    );
  }
}

const _permissionDeniedMessage =
    'Allow Bluetooth access for this app in Privacy & Security settings, then scan again.';
const _poweredOffMessage = 'Turn on Bluetooth, then scan again.';

String _connectionErrorMessage(Object error) => switch (error) {
  BleConnectionFailure.permissionDenied => _permissionDeniedMessage,
  BleConnectionFailure.poweredOff => _poweredOffMessage,
  BleConnectionFailure.timedOut =>
    'Connection timed out. Move closer and try again.',
  BleDeviceUnavailable() =>
    'Device unavailable. Scan again to refresh the list.',
  _ => 'Could not connect. Check the device and try again.',
};

String _scanErrorMessage(Object? error) => switch (error) {
  BleScanFailure.permissionDenied => _permissionDeniedMessage,
  BleScanFailure.poweredOff => _poweredOffMessage,
  BleScanFailure.unsupported =>
    'This device does not support Bluetooth Low Energy.',
  BleScanFailure.unavailable =>
    'Bluetooth is temporarily unavailable. Try again shortly.',
  BleScanFailure.busy =>
    'Another Bluetooth scan is active. Wait for it to finish.',
  _ => 'Bluetooth scan failed. Please try again.',
};
