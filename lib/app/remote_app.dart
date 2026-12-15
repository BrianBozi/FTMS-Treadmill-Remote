import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_discovery.dart';
import '../core/ftms/ftms_uuids.dart';
import 'remote_theme.dart';

const _title = 'FTMS Treadmill Remote';

class RemoteApp extends StatelessWidget {
  const RemoteApp({super.key, required this.scanner});

  final BleScanner scanner;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _title,
      debugShowCheckedModeBanner: false,
      theme: remoteTheme(Brightness.light),
      darkTheme: remoteTheme(Brightness.dark),
      home: _DiscoveryPage(scanner: scanner),
    );
  }
}

class _DiscoveryPage extends StatefulWidget {
  const _DiscoveryPage({required this.scanner});

  final BleScanner scanner;

  @override
  State<_DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<_DiscoveryPage> {
  Stream<List<BleAdvertisement>>? _scan;

  void _start({bool broad = false}) {
    setState(() => _scan = discoverTreadmills(widget.scanner, broad: broad));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: StreamBuilder<List<BleAdvertisement>>(
              key: ObjectKey(_scan),
              stream: _scan,
              builder: (context, snapshot) {
                final scanning =
                    snapshot.connectionState == ConnectionState.waiting ||
                    snapshot.connectionState == ConnectionState.active;
                final devices = snapshot.data ?? const <BleAdvertisement>[];
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        _title,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Search for nearby Bluetooth devices. This preview only scans.',
                    ),
                    const SizedBox(height: 20),
                    if (scanning)
                      OutlinedButton(
                        onPressed: () => setState(() => _scan = null),
                        child: const Text('Cancel scan'),
                      )
                    else ...[
                      FilledButton(
                        onPressed: () => _start(),
                        child: const Text('Scan for treadmills'),
                      ),
                      TextButton(
                        onPressed: () => _start(broad: true),
                        child: const Text('Scan all nearby devices'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (scanning) const LinearProgressIndicator(),
                    if (snapshot.hasError)
                      Text(
                        _scanMessage(snapshot.error),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      )
                    else if (snapshot.connectionState == ConnectionState.done &&
                        devices.isEmpty)
                      const Text(
                        'No devices found. Check that your treadmill is nearby and broadcasting.',
                      ),
                    for (final device in devices)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(device.name ?? 'Unnamed device'),
                        subtitle: Text(
                          device.serviceUuids.contains(FtmsUuids.service)
                              ? 'FTMS advertised'
                              : 'Compatibility unknown',
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String _scanMessage(Object? error) => switch (error) {
  BleScanFailure.permissionDenied => 'Allow Bluetooth access for this app in Privacy & Security settings, then scan again.',
  BleScanFailure.poweredOff => 'Turn on Bluetooth, then scan again.',
  BleScanFailure.unsupported =>
    'This device does not support Bluetooth Low Energy.',
  BleScanFailure.unavailable =>
    'Bluetooth is temporarily unavailable. Try again shortly.',
  BleScanFailure.busy =>
    'Another Bluetooth scan is active. Wait for it to finish.',
  _ => 'Bluetooth scan failed. Please try again.',
};
