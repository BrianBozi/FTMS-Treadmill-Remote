import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/app/remote_app.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../support/in_memory_ble_transport.dart';

void main() {
  testWidgets('permission denial points to settings instead of an empty list', (
    tester,
  ) async {
    await tester.pumpWidget(RemoteApp(scanner: _DeniedScanner()));
    await tester.tap(find.text('Scan for treadmills'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Allow Bluetooth access'), findsOneWidget);
    expect(find.textContaining('No devices found'), findsNothing);
    expect(find.text('Scan for treadmills'), findsOneWidget);
  });

  testWidgets('discovery starts on demand and broadening is explicit', (
    tester,
  ) async {
    final scanner = InMemoryBleTransport([
      BleAdvertisement(deviceId: 'a', name: 'Linker'),
      BleAdvertisement(
        deviceId: 'b',
        name: 'Pad',
        serviceUuids: {FtmsUuids.service},
      ),
    ]);
    await tester.pumpWidget(RemoteApp(scanner: scanner));

    expect(find.text('FTMS Treadmill Remote'), findsOneWidget);
    expect(find.text('Pad'), findsNothing);
    await tester.tap(find.text('Scan for treadmills'));
    await tester.pumpAndSettle();
    expect(find.text('Pad'), findsOneWidget);
    expect(find.text('Linker'), findsNothing);

    await tester.tap(find.text('Scan all nearby devices'));
    await tester.pumpAndSettle();
    expect(find.text('Linker'), findsOneWidget);
    expect(find.text('Pad'), findsOneWidget);
    expect(find.text('FTMS advertised'), findsOneWidget);
  });
}

class _DeniedScanner implements BleScanner {
  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) =>
      Stream.error(BleScanFailure.permissionDenied);
}
