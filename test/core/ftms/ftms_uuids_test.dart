import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

void main() {
  test(
    'uses the Bluetooth SIG UUIDs for the service and its control point',
    () {
      expect(FtmsUuids.service, '00001826-0000-1000-8000-00805f9b34fb');
      expect(FtmsUuids.controlPoint, '00002ad9-0000-1000-8000-00805f9b34fb');
    },
  );

  test('uses the assigned UUIDs for treadmill discovery and telemetry', () {
    const base = '-0000-1000-8000-00805f9b34fb';
    expect(
      [
        FtmsUuids.feature,
        FtmsUuids.treadmillData,
        FtmsUuids.trainingStatus,
        FtmsUuids.supportedSpeedRange,
        FtmsUuids.supportedInclinationRange,
        FtmsUuids.machineStatus,
        FtmsUuids.clientCharacteristicConfiguration,
      ],
      orderedEquals([
        '00002acc$base',
        '00002acd$base',
        '00002ad3$base',
        '00002ad4$base',
        '00002ad5$base',
        '00002ada$base',
        '00002902$base',
      ]),
    );
  });
}
