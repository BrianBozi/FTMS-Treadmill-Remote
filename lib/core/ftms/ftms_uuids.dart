/// Canonical UUIDs for the GATT attributes used by the treadmill remote.
abstract final class FtmsUuids {
  static const _base = '-0000-1000-8000-00805f9b34fb';

  static const service = '00001826$_base';
  static const feature = '00002acc$_base';
  static const treadmillData = '00002acd$_base';
  static const trainingStatus = '00002ad3$_base';
  static const supportedSpeedRange = '00002ad4$_base';
  static const supportedInclinationRange = '00002ad5$_base';
  static const controlPoint = '00002ad9$_base';
  static const machineStatus = '00002ada$_base';
  static const clientCharacteristicConfiguration = '00002902$_base';
}
