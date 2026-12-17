import 'dart:typed_data';

import '../ftms/ftms_features.dart';
import '../ftms/ftms_speed_policy.dart';
import '../ftms/ftms_speed_range.dart';
import '../ftms/ftms_uuids.dart';
import 'ble_transport.dart';

enum TreadmillProfile { noFtms, noTreadmillData, telemetryOnly, controlPoint }

enum ReadIssue { missing, notReadable, failed, timedOut, invalid }

final class CapabilityRead<T> {
  const CapabilityRead.success(T this.value) : issue = null;
  const CapabilityRead.unavailable(ReadIssue this.issue) : value = null;

  final T? value;
  final ReadIssue? issue;
}

/// Describes the discovered hardware. No subscriptions or control are implied.
final class TreadmillCapabilities {
  TreadmillCapabilities._(
    this.characteristics,
    this.features,
    this.speedPolicy,
  );

  final GattCharacteristics? characteristics;
  final CapabilityRead<FtmsFeatures> features;
  final CapabilityRead<FtmsSpeedPolicy> speedPolicy;

  bool get supportsSpeedTarget =>
      profile == TreadmillProfile.controlPoint &&
      features.value?.supportsSpeedTarget == true &&
      speedPolicy.value != null;

  Set<GattProperty> propertiesOf(String uuid) =>
      characteristics?[uuid] ?? const {};

  GattWriteMode? get controlWriteMode {
    final control = propertiesOf(FtmsUuids.controlPoint);
    if (!control.contains(GattProperty.indicate)) return null;
    if (control.contains(GattProperty.writeWithResponse)) {
      return GattWriteMode.withResponse;
    }
    if (control.contains(GattProperty.writeWithoutResponse)) {
      return GattWriteMode.withoutResponse;
    }
    return null;
  }

  TreadmillProfile get profile {
    if (characteristics == null) return TreadmillProfile.noFtms;
    if (!propertiesOf(FtmsUuids.treadmillData).contains(GattProperty.notify)) {
      return TreadmillProfile.noTreadmillData;
    }

    if (controlWriteMode == null) {
      return TreadmillProfile.telemetryOnly;
    }
    return TreadmillProfile.controlPoint;
  }
}

Future<TreadmillCapabilities> discoverTreadmillCapabilities(
  BleSession session,
) async {
  final characteristics = await session.discoverService(FtmsUuids.service);

  Future<CapabilityRead<T>> readCapability<T>(
    String uuid,
    T Function(Uint8List) decode,
  ) async {
    final properties = characteristics?[uuid];
    if (properties == null) {
      return CapabilityRead.unavailable(ReadIssue.missing);
    }
    if (!properties.contains(GattProperty.read)) {
      return CapabilityRead.unavailable(ReadIssue.notReadable);
    }
    try {
      final bytes = await session.readCharacteristic(FtmsUuids.service, uuid);
      return CapabilityRead.success(decode(bytes));
    } on FormatException {
      return CapabilityRead.unavailable(ReadIssue.invalid);
    } on GattFailure catch (failure) {
      // Only a failure of this individual read can leave a partial result.
      if (failure == GattFailure.timedOut) {
        return CapabilityRead.unavailable(ReadIssue.timedOut);
      }
      if (failure == GattFailure.readFailed) {
        return CapabilityRead.unavailable(ReadIssue.failed);
      }
      rethrow;
    }
  }

  final features = await readCapability(FtmsUuids.feature, decodeFtmsFeatures);
  final speedPolicy = await readCapability(
    FtmsUuids.supportedSpeedRange,
    (packet) => FtmsSpeedPolicy(decodeSupportedSpeedRange(packet)),
  );
  return TreadmillCapabilities._(characteristics, features, speedPolicy);
}
