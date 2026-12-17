import 'package:flutter/widgets.dart';

import 'app/remote_app.dart';
import 'platform/universal_ble_transport.dart';

void main() {
  runApp(RemoteApp(transport: UniversalBleTransport()));
}
