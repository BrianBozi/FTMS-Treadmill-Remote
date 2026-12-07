import 'ftms_speed_range.dart';

enum FtmsSpeedUnit { kilometersPerHour, milesPerHour }

/// Converts an FTMS speed in integer hundredths of km/h for display.
double speedForDisplay(int hundredthsKmh, FtmsSpeedUnit unit) {
  final kilometersPerHour = hundredthsKmh / 100;
  return switch (unit) {
    FtmsSpeedUnit.kilometersPerHour => kilometersPerHour,
    FtmsSpeedUnit.milesPerHour => kilometersPerHour / 1.609344,
  };
}

/// Validates and steps targets using a treadmill's reported speed range.
final class FtmsSpeedPolicy {
  /// Throws [FormatException] for inverted bounds or a zero increment.
  FtmsSpeedPolicy(this.reportedRange) {
    if (reportedRange.minimumHundredthsKmh >
        reportedRange.maximumHundredthsKmh) {
      throw const FormatException('FTMS minimum speed exceeds maximum speed');
    }
    if (reportedRange.incrementHundredthsKmh == 0) {
      throw const FormatException('FTMS speed increment must be positive');
    }
  }

  final FtmsSupportedSpeedRange reportedRange;

  /// The highest target reachable in whole steps from the reported minimum.
  int get maximumSteppedTargetHundredthsKmh {
    final maximum = reportedRange.maximumHundredthsKmh;
    final span = maximum - reportedRange.minimumHundredthsKmh;
    return maximum - span % reportedRange.incrementHundredthsKmh;
  }

  /// Checks the reported bounds and the increment measured from the minimum.
  bool allowsTarget(int hundredthsKmh) {
    final minimum = reportedRange.minimumHundredthsKmh;
    return hundredthsKmh >= minimum &&
        hundredthsKmh <= reportedRange.maximumHundredthsKmh &&
        (hundredthsKmh - minimum) % reportedRange.incrementHundredthsKmh == 0;
  }

  /// Steps up from a valid target. Returns null if a whole step is unavailable.
  int? nextHigherTarget(int currentTargetHundredthsKmh) {
    return _step(
      currentTargetHundredthsKmh,
      reportedRange.incrementHundredthsKmh,
    );
  }

  /// Steps down from a valid target. Returns null if a whole step is unavailable.
  int? nextLowerTarget(int currentTargetHundredthsKmh) {
    return _step(
      currentTargetHundredthsKmh,
      -reportedRange.incrementHundredthsKmh,
    );
  }

  int? _step(int currentTarget, int offset) {
    if (!allowsTarget(currentTarget)) {
      return null;
    }
    final nextTarget = currentTarget + offset;
    return allowsTarget(nextTarget) ? nextTarget : null;
  }
}
