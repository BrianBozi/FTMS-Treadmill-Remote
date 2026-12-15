import '../ftms/ftms_uuids.dart';
import 'ble_transport.dart';

/// Scan candidates only. Compatibility requires discovery after selection.
Stream<List<BleAdvertisement>> discoverTreadmills(
  BleScanner scanner, {
  bool broad = false,
}) {
  final devices = <String, BleAdvertisement>{};
  bool advertisesFtms(BleAdvertisement device) =>
      device.serviceUuids.contains(FtmsUuids.service);

  return scanner
      .scan(serviceUuid: broad ? null : FtmsUuids.service)
      .where((device) {
        final previous = devices[device.deviceId];
        final name = device.name?.trim();
        final label = name == null || name.isEmpty ? previous?.name : name;
        if (previous != null &&
            previous.name == label &&
            previous.serviceUuids.containsAll(device.serviceUuids)) {
          return false;
        }
        devices[device.deviceId] = BleAdvertisement(
          deviceId: device.deviceId,
          name: label,
          serviceUuids: {...?previous?.serviceUuids, ...device.serviceUuids},
        );
        return true;
      })
      .map(
        (_) => List.unmodifiable([
          ...devices.values.where(advertisesFtms),
          ...devices.values.where((device) => !advertisesFtms(device)),
        ]),
      );
}
