import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_capabilities.dart';
import '../core/ftms/ftms_speed_policy.dart';
import '../core/ftms/ftms_uuids.dart';

class TreadmillDetails extends StatefulWidget {
  const TreadmillDetails({super.key, required this.session});

  final BleSession session;

  @override
  State<TreadmillDetails> createState() => _TreadmillDetailsState();
}

class _TreadmillDetailsState extends State<TreadmillDetails> {
  late final _discovery = discoverTreadmillCapabilities(widget.session);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<TreadmillCapabilities>(
      future: _discovery,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(_discoveryError(snapshot.error));
        }
        final capabilities = snapshot.data;
        if (capabilities == null) return const Text('Checking FTMS support…');
        return _CapabilitySummary(capabilities);
      },
    );
  }
}

class _CapabilitySummary extends StatelessWidget {
  const _CapabilitySummary(this.capabilities);

  final TreadmillCapabilities capabilities;

  @override
  Widget build(BuildContext context) {
    final profile = capabilities.profile;
    final heading = switch (profile) {
      TreadmillProfile.noFtms => 'FTMS service not found',
      TreadmillProfile.noTreadmillData => 'Treadmill notifications unavailable',
      TreadmillProfile.telemetryOnly => 'Treadmill telemetry only',
      TreadmillProfile.controlPoint => 'FTMS control point detected',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(heading, style: Theme.of(context).textTheme.titleMedium),
        if (profile != TreadmillProfile.noFtms) ...[
          _detail(
            'Speed targeting',
            capabilities.supportsSpeedTarget
                ? 'Reported supported'
                : 'Unavailable',
          ),
          ..._speedDetails(),
          ..._featureDetails(),
          const Divider(height: 32),
          Text(
            'Characteristic properties',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          ..._characteristicDetails(),
        ],
      ],
    );
  }

  List<Widget> _speedDetails() {
    final speed = capabilities.speedPolicy;
    final policy = speed.value;
    if (policy == null) {
      return [_detail('Speed range', _readIssue(speed.issue))];
    }

    final range = policy.reportedRange;
    final minimum = _formatSpeed(range.minimumHundredthsKmh);
    final maximum = _formatSpeed(range.maximumHundredthsKmh);
    final highestStep = policy.maximumSteppedTargetHundredthsKmh;
    return [
      _detail('Reported range', '$minimum–$maximum km/h'),
      _detail(
        'Increment',
        '${_formatSpeed(range.incrementHundredthsKmh)} km/h',
      ),
      if (highestStep != range.maximumHundredthsKmh)
        _detail('Highest whole step', '${_formatSpeed(highestStep)} km/h'),
    ];
  }

  List<Widget> _featureDetails() {
    final features = capabilities.features.value;
    if (features == null) {
      return [_detail('Features', _readIssue(capabilities.features.issue))];
    }
    return [
      _detail(
        'Average speed',
        features.reportsAverageSpeed ? 'Supported' : 'Not supported',
      ),
      _detail(
        'Speed target flag',
        features.supportsSpeedTarget ? 'Set' : 'Not set',
      ),
      _detail('Machine flags', _hex(features.machineFlags)),
      _detail('Target flags', _hex(features.targetFlags)),
    ];
  }

  Iterable<Widget> _characteristicDetails() sync* {
    const names = {
      FtmsUuids.feature: 'Fitness machine feature',
      FtmsUuids.supportedSpeedRange: 'Supported speed range',
      FtmsUuids.treadmillData: 'Treadmill data',
      FtmsUuids.machineStatus: 'Machine status',
      FtmsUuids.controlPoint: 'Control point',
    };
    for (final entry in names.entries) {
      final properties = capabilities.characteristics?[entry.key];
      final description = properties == null
          ? 'Missing'
          : properties.map(_propertyName).join(', ');
      yield _detail(
        entry.value,
        description.isEmpty ? 'Unavailable' : description,
      );
    }
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

String _formatSpeed(int hundredthsKmh) => speedForDisplay(
  hundredthsKmh,
  FtmsSpeedUnit.kilometersPerHour,
).toStringAsFixed(2);

String _hex(int flags) =>
    '0x${flags.toRadixString(16).padLeft(8, '0').toUpperCase()}';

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

String _discoveryError(Object? error) => switch (error) {
  GattFailure.timedOut => 'FTMS discovery timed out. Disconnect and try again.',
  GattFailure.ambiguous =>
    'Duplicate Bluetooth identifiers. FTMS support is unclear.',
  GattFailure.disconnected => 'Connection lost during FTMS discovery.',
  _ => 'FTMS discovery failed. Disconnect and try again.',
};
