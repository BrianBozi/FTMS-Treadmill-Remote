import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/app/remote_theme.dart';

void main() {
  test('Builds light and dark themes with the requested brightness', () {
    expect(remoteTheme(Brightness.light).brightness, Brightness.light);
    expect(remoteTheme(Brightness.dark).brightness, Brightness.dark);
  });
}
