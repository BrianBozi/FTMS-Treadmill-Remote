import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import 'discovery_page.dart';
import 'remote_theme.dart';

const _title = 'FTMS Treadmill Remote';

class RemoteApp extends StatelessWidget {
  const RemoteApp({super.key, required this.transport});

  final BleTransport transport;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _title,
      debugShowCheckedModeBanner: false,
      theme: remoteTheme(Brightness.light),
      darkTheme: remoteTheme(Brightness.dark),
      home: DiscoveryPage(title: _title, transport: transport),
    );
  }
}
