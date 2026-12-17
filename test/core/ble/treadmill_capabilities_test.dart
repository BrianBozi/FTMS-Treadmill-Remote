import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_capabilities.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../../support/in_memory_ble_transport.dart';

Future<TreadmillCapabilities> inspectDevice(InMemoryService? service) async {
  final transport = InMemoryBleTransport(
    [BleAdvertisement(deviceId: 'pad', name: 'Linker')],
    servicesByDevice: {
      if (service != null) 'pad': {FtmsUuids.service: service},
    },
  );
  final device = await transport.scan().single;
  final session = await transport.connect(device.deviceId);
  addTearDown(session.disconnect);
  return discoverTreadmillCapabilities(session);
}

void main() {
  const properties = {
    FtmsUuids.treadmillData: {GattProperty.notify},
    FtmsUuids.machineStatus: {GattProperty.notify},
    FtmsUuids.controlPoint: {
      GattProperty.writeWithoutResponse,
      GattProperty.indicate,
    },
    FtmsUuids.feature: {GattProperty.read},
    FtmsUuids.supportedSpeedRange: {GattProperty.read},
  };
  const recordedRange = [0xa0, 0, 0x24, 0x03, 0x20, 0];
  const syntheticSpeedFeature = [0, 0, 0, 0, 1, 0, 0, 0];
  test(
    'invalid speed limits leave telemetry and control properties visible',
    () async {
      for (final range in [
        [0x01],
        [1, 0, 0, 0, 1, 0],
        [0, 0, 1, 0, 0, 0],
      ]) {
        final device = await inspectDevice(
          InMemoryService(
            properties,
            values: {
              FtmsUuids.feature: syntheticSpeedFeature,
              FtmsUuids.supportedSpeedRange: range,
            },
          ),
        );

        expect(device.profile, TreadmillProfile.controlPoint);
        expect(device.features.value?.supportsSpeedTarget, isTrue);
        expect(device.speedPolicy.issue, ReadIssue.invalid);
        expect(device.supportsSpeedTarget, isFalse);
      }
    },
  );

  test(
    'skips unreadable values and requires indications even with a valid range',
    () async {
      final device = await inspectDevice(
        InMemoryService(
          {
            ...properties,
            FtmsUuids.feature: {GattProperty.indicate},
            FtmsUuids.controlPoint: {
              GattProperty.notify,
              GattProperty.writeWithResponse,
            },
          },
          values: {
            FtmsUuids.feature: syntheticSpeedFeature,
            FtmsUuids.supportedSpeedRange: recordedRange,
          },
        ),
      );

      expect(device.features.issue, ReadIssue.notReadable);
      expect(device.profile, TreadmillProfile.telemetryOnly);
      expect(device.supportsSpeedTarget, isFalse);
    },
  );

  test(
    'a bad feature read preserves a good range without inferring control',
    () async {
      for (final (packet, issue) in [
        (null, ReadIssue.failed),
        ([1, 0], ReadIssue.invalid),
        ([1, 0, 0, 0, 0, 0, 0, 0], null),
      ]) {
        final device = await inspectDevice(
          InMemoryService(
            properties,
            values: {
              FtmsUuids.feature: ?packet,
              FtmsUuids.supportedSpeedRange: recordedRange,
            },
          ),
        );
        expect(device.features.issue, issue);
        expect(device.speedPolicy.value, isNotNull);
        expect(device.supportsSpeedTarget, isFalse);
      }
    },
  );

  test('a writable indicating control point and valid reads identify speed targeting', () async {
    final device = await inspectDevice(
      const InMemoryService(
        properties,
        values: {
          FtmsUuids.feature: syntheticSpeedFeature,
          FtmsUuids.supportedSpeedRange: recordedRange,
        },
      ),
    );

    expect(device.profile, TreadmillProfile.controlPoint);
    expect(device.supportsSpeedTarget, isTrue);
    expect(device.speedPolicy.value?.reportedRange.maximumHundredthsKmh, 804);
    expect(device.speedPolicy.value?.maximumSteppedTargetHundredthsKmh, 800);
  });

  test(
    'a device can omit FTMS in scans and expose only treadmill telemetry',
    () async {
      final missing = await inspectDevice(null);
      expect(missing.profile, TreadmillProfile.noFtms);

      final bike = await inspectDevice(
        const InMemoryService({
          FtmsUuids.controlPoint: {
            GattProperty.writeWithResponse,
            GattProperty.indicate,
          },
        }),
      );
      expect(bike.profile, TreadmillProfile.noTreadmillData);

      final telemetry = await inspectDevice(
        const InMemoryService({
          FtmsUuids.treadmillData: {GattProperty.notify},
          FtmsUuids.controlPoint: {GattProperty.writeWithResponse},
        }),
      );
      expect(telemetry.profile, TreadmillProfile.telemetryOnly);
    },
  );
}
