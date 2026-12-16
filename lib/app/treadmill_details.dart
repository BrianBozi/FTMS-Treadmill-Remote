import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/ble/ble_transport.dart';
import '../core/ble/treadmill_capabilities.dart';
import '../core/ble/treadmill_monitor.dart';
import '../core/ftms/ftms_machine_status.dart';
import '../core/ftms/ftms_speed_policy.dart';
import '../core/ftms/ftms_uuids.dart';

class TreadmillDetails extends StatefulWidget {
  const TreadmillDetails({super.key, required this.session});

  final BleSession session;

  @override
  State<TreadmillDetails> createState() => _TreadmillDetailsState();
}

class _TreadmillDetailsState extends State<TreadmillDetails>
    with AutomaticKeepAliveClientMixin {
  late final _discovery = _startMonitor();
  TreadmillMonitor? _monitor;

  // Scrolling the details out of view must not restart subscriptions.
  @override
  bool get wantKeepAlive => true;

  Future<TreadmillMonitor> _startMonitor() async {
    final capabilities = await discoverTreadmillCapabilities(widget.session);
    if (!mounted) throw GattFailure.disconnected;
    final monitor = TreadmillMonitor(
      widget.session,
      capabilities,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _monitor = monitor;
    unawaited(monitor.start());
    return monitor;
  }

  @override
  void dispose() {
    unawaited(_monitor?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<TreadmillMonitor>(
      future: _discovery,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(_discoveryError(snapshot.error));
        }
        final monitor = snapshot.data;
        if (monitor == null) return const Text('Checking FTMS support…');
        return _CapabilitySummary(monitor);
      },
    );
  }
}

class _CapabilitySummary extends StatelessWidget {
  const _CapabilitySummary(this.monitor);

  final TreadmillMonitor monitor;
  TreadmillCapabilities get capabilities => monitor.capabilities;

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
        if (profile == TreadmillProfile.telemetryOnly ||
            profile == TreadmillProfile.controlPoint)
          ..._liveDetails(),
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

  List<Widget> _liveDetails() {
    final speed = monitor.lastSpeedHundredthsKmh;
    final status = monitor.lastStatus;
    final response = monitor.lastResponse;
    final indicationsActive = monitor.controlPoint == SubscriptionStatus.active;
    return [
      _detail('Treadmill data', _subscriptionLabel(monitor.treadmillData)),
      if (monitor.treadmillData == SubscriptionStatus.active)
        _detail(
          'Last measured speed',
          speed == null ? 'Awaiting speed' : '${_formatSpeed(speed)} km/h',
        ),
      _detail('Machine status', _subscriptionLabel(monitor.machineStatus)),
      if (status != null) _detail('Last event', _eventLabel(status)),
      _detail(
        'Control point',
        indicationsActive
            ? 'Indications confirmed'
            : _subscriptionLabel(monitor.controlPoint),
      ),
      if (indicationsActive)
        _detail(
          'Write mode',
          capabilities.controlWriteMode == GattWriteMode.withResponse
              ? 'With response'
              : 'Without response',
        ),
      if (response != null)
        _detail(
          'Last FTMS reply',
          'Opcode ${response.requestOpcode}, result ${response.resultCode}',
        ),
      if (monitor.hasInvalidPacket(FtmsUuids.treadmillData))
        const Text('Invalid treadmill data packet.'),
      if (monitor.hasInvalidPacket(FtmsUuids.machineStatus))
        const Text('Invalid machine status packet.'),
      if (monitor.hasInvalidPacket(FtmsUuids.controlPoint))
        const Text('Invalid control point response.'),
    ];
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
