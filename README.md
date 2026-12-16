# FTMS Treadmill Remote

A planned free, offline Bluetooth remote for treadmills and walking pads with compatible Fitness Machine Service (FTMS) controls. The goal is to provide the basics of a physical remote using Flutter and Dart.

## Project status

The Flutter preview for macOS and iOS scans for nearby Bluetooth devices, connects to the selected device and listens for speed and machine status updates. It sends no treadmill commands. Physical Bluetooth verification is pending on both platforms. Android, Windows and Linux are planned for later phases.

Initial manual testing used nRF Connect on iOS with one treadmill advertised as `Linker`. That test confirmed FTMS control on the treadmill. Its retail model remains unidentified, and app compatibility will be verified separately for each treadmill and platform.

## Planned controls

- Verify which controls the selected treadmill supports.
- Start with a deliberate confirmation, stop with one action, and adjust speed within the verified device limits.
- Show measured belt speed separately from the requested target and display speeds in MPH or KM/H.
- Report when the connection drops or the belt state cannot be confirmed.

Keep the treadmill's physical stop method within reach. Bluetooth can disconnect while the belt is moving. Reconnecting will never start or resume the treadmill.

## Run the preview

Use Flutter 3.50.2 with Xcode on macOS. See the [development setup](docs/toolchain.md) for the iOS Simulator and local checks.

```sh
flutter pub get --enforce-lockfile
flutter run -d macos
```

Choose **Scan for treadmills** to look for devices advertising FTMS. Allow Bluetooth access when prompted. If your treadmill is missing, choose **Scan all nearby devices**. This includes devices that omit FTMS from their advertisements. A scan lasts ten seconds and can be canceled. Seeing a name or FTMS advertisement alone does not confirm compatibility.

After the scan finishes, choose **Connect** beside your device. A short ID helps distinguish devices with the same name. **Connected** confirms the Bluetooth link only.

The preview checks for FTMS and shows the reported speed range, increment, feature flags and characteristic properties when available. If the maximum falls between whole steps, the preview also shows the highest whole step.

Each subscription has its own status. **Last measured speed** shows the latest sample received on this connection. It may be stale. A target speed reported under **Last event** leaves that measurement unchanged. **Indications confirmed** means the app has subscribed to control point replies. The preview never requests control.

Choose **Disconnect** to close the link. If the link drops, choose **Connect** again to reconnect manually. If the app cannot confirm disconnection, choose **Retry disconnect** before opening another link.

## Project documentation

- [Project plan](PROJECT_PLAN.md) covers scope, hardware findings, milestones and acceptance criteria.
- [Documentation index](docs/README.md) links to the architecture, toolchain and compatibility notes.
