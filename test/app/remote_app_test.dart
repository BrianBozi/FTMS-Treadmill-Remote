import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/app/remote_app.dart';

void main() {
  testWidgets('Shows the app title and preview status', (tester) async {
    await tester.pumpWidget(const RemoteApp());

    expect(find.text('FTMS Treadmill Remote'), findsOneWidget);
    expect(
      find.text('Bluetooth controls are unavailable in this preview.'),
      findsOneWidget,
    );
  });
}
