import 'dart:async';

import '../ftms/ftms_uuids.dart';
import 'ble_transport.dart';

/// Returns scan candidates. Compatibility requires discovery after selection.
Stream<List<BleAdvertisement>> discoverTreadmills(
  BleScanner scanner, {
  bool broad = false,
}) {
  final devicesById = <String, BleAdvertisement>{};
  final requiredService = broad ? null : FtmsUuids.service;

  void updateResults(
    BleAdvertisement advertisement,
    EventSink<List<BleAdvertisement>> results,
  ) {
    final deviceId = advertisement.deviceId;
    final previous = devicesById[deviceId];
    final updated = _updatedAdvertisement(previous, advertisement);
    if (updated == null) return;

    devicesById[deviceId] = updated;
    results.add(_ftmsDevicesFirst(devicesById.values));
  }

  return scanner
      .scan(serviceUuid: requiredService)
      .transform(StreamTransformer.fromHandlers(handleData: updateResults));
}

/// Preserves earlier fields from partial advertisements. A repeat yields null.
BleAdvertisement? _updatedAdvertisement(
  BleAdvertisement? previous,
  BleAdvertisement incoming,
) {
  final name = incoming.name?.trim();
  final displayName = name == null || name.isEmpty ? previous?.name : name;
  if (previous != null &&
      previous.name == displayName &&
      previous.serviceUuids.containsAll(incoming.serviceUuids)) {
    return null;
  }

  return BleAdvertisement(
    deviceId: incoming.deviceId,
    name: displayName,
    serviceUuids: {...?previous?.serviceUuids, ...incoming.serviceUuids},
  );
}

List<BleAdvertisement> _ftmsDevicesFirst(Iterable<BleAdvertisement> devices) {
  bool advertisesFtms(BleAdvertisement device) =>
      device.serviceUuids.contains(FtmsUuids.service);

  return List.unmodifiable([
    ...devices.where(advertisesFtms),
    ...devices.where((device) => !advertisesFtms(device)),
  ]);
}
