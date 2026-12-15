import 'package:flutter/widgets.dart';

import 'app/remote_app.dart';
import 'platform/universal_ble_scanner.dart';

void main() {
  runApp(const RemoteApp(scanner: UniversalBleScanner()));
}
