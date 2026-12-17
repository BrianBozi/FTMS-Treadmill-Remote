import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_capabilities.dart';
import '../core/ble/treadmill_monitor.dart';
import '../core/ftms/ftms_machine_status.dart';
import '../core/ftms/ftms_speed_policy.dart';
import '../core/ftms/ftms_uuids.dart';

typedef ScanDetails = ({String mode, Set<String> advertisedServices});
typedef DiagnosticSection = ({String heading, Map<String, String> rows});

/// Both the connected view and the copied report use the same FTMS observations.
final class TreadmillDiagnostics {
  TreadmillDiagnostics._(ScanDetails scan, this.sections)
    : scanMode = scan.mode,
      _services = scan.advertisedServices.map(_displayUuid).toList()..sort();

  TreadmillDiagnostics.connected(ScanDetails scan, TreadmillMonitor monitor)
    : this._(scan, _FtmsDetails(monitor).sections.toList());

  TreadmillDiagnostics.failed(ScanDetails scan, String message)
    : this._(scan, [(heading: message, rows: const <String, String>{})]);

  final String scanMode;
  final List<DiagnosticSection> sections;
  final List<String> _services;

  String get advertisedServices =>
      _services.isEmpty ? 'None reported' : _services.join(', ');

  // Keep vendor-specific UUIDs on screen only.
  String get _shareableServices {
    if (_services.isEmpty) return 'None reported';
    final standard = _services.where((uuid) => uuid.length == 4).toList();
    final omitted = _services.length - standard.length;
    return [...standard, if (omitted > 0) '$omitted custom omitted'].join(', ');
  }

  String report(String platform) {
    final lines = [
      'FTMS read-only diagnostics',
      'Platform: $platform',
      'Captured: ${DateTime.now().toUtc().toIso8601String()}',
      'Scan: $scanMode',
      'Advertised services: $_shareableServices',
      for (final section in sections) ...[
        '',
        section.heading,
        for (final row in section.rows.entries) '${row.key}: ${row.value}',
      ],
    ];
    return lines.join('\n');
  }
}

class _FtmsDetails {
  const _FtmsDetails(this.monitor);

  final TreadmillMonitor monitor;
  TreadmillCapabilities get capabilities => monitor.capabilities;

  Iterable<DiagnosticSection> get sections sync* {
    final profile = capabilities.profile;
    final heading = switch (profile) {
      TreadmillProfile.noFtms => 'FTMS service not found',
      TreadmillProfile.noTreadmillData => 'Treadmill notifications unavailable',
      TreadmillProfile.telemetryOnly => 'Treadmill telemetry only',
      TreadmillProfile.controlPoint => 'FTMS control point detected',
    };
    final supportsTelemetry =
        profile == TreadmillProfile.telemetryOnly ||
        profile == TreadmillProfile.controlPoint;
    yield (
      heading: heading,
      rows: supportsTelemetry ? _liveDetails() : <String, String>{},
    );
    if (profile == TreadmillProfile.noFtms) return;
    if (supportsTelemetry) {
      yield (heading: 'Packets this session', rows: _packetDetails());
    }
    yield (
      heading: 'Capabilities',
      rows: {
        'Speed targeting': capabilities.supportsSpeedTarget
            ? 'Reported supported'
            : 'Unavailable',
        ..._speedDetails(),
        ..._featureDetails(),
      },
    );
    yield (
      heading: 'FTMS (1826) characteristic properties',
      rows: _characteristicDetails(),
    );
  }

  Map<String, String> _liveDetails() {
    final speed = monitor.lastSpeedHundredthsKmh;
    final unverified = monitor.lastUnverifiedSpeed;
    final status = monitor.lastStatus;
    final response = monitor.lastResponse;
    final indicationsActive = monitor.controlPoint == SubscriptionStatus.active;
    return {
      'Treadmill data': _subscriptionLabel(monitor.treadmillData),
      if (monitor.treadmillData == SubscriptionStatus.active &&
          (speed != null || unverified == null))
        'Last measured speed': speed == null
            ? 'Awaiting speed'
            : '${_formatSpeed(speed)} km/h',
      if (monitor.lastSpeedReceivedAt case final receivedAt?)
        'Speed received (UTC)': receivedAt.toIso8601String(),
      if (unverified != null) ...{
        'Unverified speed': '${_formatSpeed(unverified.hundredthsKmh)} km/h',
        'Unverified sample (UTC)': unverified.receivedAt.toIso8601String(),
        'Unverified layout':
            'Flags ${_hex(unverified.flags, digits: 4)}, ${unverified.packetLength} bytes',
      },
      'Machine status': _subscriptionLabel(monitor.machineStatus),
      if (status != null) 'Last event': _eventLabel(status),
      'Control point': indicationsActive
          ? 'Indications confirmed'
          : _subscriptionLabel(monitor.controlPoint),
      if (indicationsActive)
        'Write mode':
            capabilities.controlWriteMode == GattWriteMode.withResponse
            ? 'With response'
            : 'Without response',
      if (response != null)
        'Last FTMS reply':
            'Opcode ${response.requestOpcode}, result ${response.resultCode}',
    };
  }

  Map<String, String> _packetDetails() => {
    for (final uuid in [
      FtmsUuids.treadmillData,
      FtmsUuids.machineStatus,
      FtmsUuids.controlPoint,
    ])
      _characteristicLabel(uuid): _packetSummary(uuid),
    'Last rejected 2ACD': ?monitor.lastTreadmillDataError,
  };

  String _packetSummary(String uuid) {
    final counts = monitor.packetCounts(uuid);
    final unverified = uuid == FtmsUuids.treadmillData
        ? monitor.unverifiedSpeedCount
        : 0;
    final extra = unverified == 0 ? '' : ', $unverified unverified';
    final warning = monitor.hasInvalidPacket(uuid) ? ' (latest invalid)' : '';
    return '${counts.received} received, ${counts.invalid} invalid$extra$warning';
  }

  Map<String, String> _speedDetails() {
    final speed = capabilities.speedPolicy;
    final policy = speed.value;
    if (policy == null) {
      return {'Speed range': _readIssue(speed.issue)};
    }

    final range = policy.reportedRange;
    final minimum = _formatSpeed(range.minimumHundredthsKmh);
    final maximum = _formatSpeed(range.maximumHundredthsKmh);
    final highestStep = policy.maximumSteppedTargetHundredthsKmh;
    return {
      'Reported range': '$minimum–$maximum km/h',
      'Increment': '${_formatSpeed(range.incrementHundredthsKmh)} km/h',
      if (highestStep != range.maximumHundredthsKmh)
        'Highest whole step': '${_formatSpeed(highestStep)} km/h',
    };
  }

  Map<String, String> _featureDetails() {
    final features = capabilities.features.value;
    if (features == null) {
      return {'Features': _readIssue(capabilities.features.issue)};
    }
    return {
      'Average speed': features.reportsAverageSpeed
          ? 'Supported'
          : 'Not supported',
      'Speed target flag': features.supportsSpeedTarget ? 'Set' : 'Not set',
      'Machine flags': _hex(features.machineFlags),
      'Target flags': _hex(features.targetFlags),
    };
  }

  Map<String, String> _characteristicDetails() {
    final rows = <String, String>{};
    for (final uuid in _characteristicNames.keys) {
      final properties = capabilities.characteristics?[uuid];
      final description = properties == null
          ? 'Missing'
          : properties.map(_propertyName).join(', ');
      rows[_characteristicLabel(uuid)] = description.isEmpty
          ? 'Unavailable'
          : description;
    }
    return rows;
  }
}

const _characteristicNames = {
  FtmsUuids.feature: 'Fitness machine feature',
  FtmsUuids.supportedSpeedRange: 'Supported speed range',
  FtmsUuids.treadmillData: 'Treadmill data',
  FtmsUuids.machineStatus: 'Machine status',
  FtmsUuids.controlPoint: 'Control point',
};

String _characteristicLabel(String uuid) =>
    '${_characteristicNames[uuid]} (${_displayUuid(uuid)})';

String _displayUuid(String uuid) {
  final short = RegExp(r'^0000([0-9a-f]{4})-0000-1000-8000-00805f9b34fb$')
      .firstMatch(uuid);
  return (short?.group(1) ?? uuid).toUpperCase();
}

String _subscriptionLabel(SubscriptionStatus status) => switch (status) {
  SubscriptionStatus.unavailable => 'Not supported',
  SubscriptionStatus.pending => 'Subscribing…',
  SubscriptionStatus.active => 'Notifications active',
  SubscriptionStatus.unconfirmed => 'Indications unconfirmed',
  SubscriptionStatus.timedOut => 'Subscription timed out',
  SubscriptionStatus.failed => 'Subscription failed',
};

String _eventLabel(FtmsMachineStatus status) => switch (status.event) {
  FtmsMachineStatusEvent.reset => 'Reset',
  FtmsMachineStatusEvent.stoppedByUser => 'User stop reported',
  FtmsMachineStatusEvent.pausedByUser => 'User pause reported',
  FtmsMachineStatusEvent.stoppedBySafetyKey => 'Safety key stop reported',
  FtmsMachineStatusEvent.startedOrResumed => 'Start or resume reported',
  FtmsMachineStatusEvent.targetSpeedChanged =>
    'Target set to ${_formatSpeed(status.targetSpeedHundredthsKmh!)} km/h',
  FtmsMachineStatusEvent.controlPermissionLost => 'Control permission lost',
  FtmsMachineStatusEvent.unknown => 'Unknown status (${status.opcode})',
};

String _formatSpeed(int hundredthsKmh) => speedForDisplay(
  hundredthsKmh,
  FtmsSpeedUnit.kilometersPerHour,
).toStringAsFixed(2);

String _hex(int flags, {int digits = 8}) =>
    '0x${flags.toRadixString(16).padLeft(digits, '0').toUpperCase()}';

String _propertyName(GattProperty property) => switch (property) {
  GattProperty.read => 'Read',
  GattProperty.writeWithResponse => 'Write with response',
  GattProperty.writeWithoutResponse => 'Write without response',
  GattProperty.notify => 'Notify',
  GattProperty.indicate => 'Indicate',
};

String _readIssue(ReadIssue? issue) => switch (issue) {
  ReadIssue.missing => 'Missing',
  ReadIssue.notReadable => 'Not readable',
  ReadIssue.invalid => 'Invalid value',
  ReadIssue.timedOut => 'Read timed out',
  _ => 'Read failed',
};
