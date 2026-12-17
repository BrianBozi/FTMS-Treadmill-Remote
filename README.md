# FTMS Treadmill Remote

A planned free, offline Bluetooth Low Energy (BLE) remote for treadmills and walking pads with compatible Fitness Machine Service (FTMS) controls. The goal is to provide the basics of a physical remote using Flutter and Dart.

The [glossary](docs/glossary.md) explains BLE, FTMS, GATT and the terms in a treadmill diagnostics report.

## Project status

The Flutter preview for macOS and iOS scans for nearby Bluetooth devices, connects to the selected device and listens for speed and machine status updates. It sends no treadmill commands. [Tests on a Mac and an iPhone](docs/hardware-testing.md#phase-36-physical-results) confirmed discovery, connection, capability reads and Treadmill Data notifications on both platforms. The treadmill's speed field still needs verification. Android, Windows and Linux are planned for later phases.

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

If you're switching devices, disconnect from the treadmill on the first device and scan again on the second. During our [iPhone-to-Mac test](docs/hardware-testing.md#mac-rediscovery-check), the treadmill appeared on the Mac only after the iPhone disconnected.

After the scan finishes, choose **Connect** beside your device. A short ID helps distinguish devices with the same name. **Connected** confirms the Bluetooth link only.

The preview checks for FTMS and shows the reported speed range, increment, feature flags and characteristic properties when available. If the maximum falls between whole steps, the preview also shows the highest whole step.

Each subscription has its own status. **Last measured speed** shows the latest sample received on this connection. It may be stale. A target speed reported under **Last event** leaves that measurement unchanged. **Indications confirmed** means the app has subscribed to control point replies. The preview never requests control.

**Unverified speed** appears for an [18-byte packet layout](docs/ftms-protocol.md#unverified-18-byte-treadmill-data-layout) observed on macOS and iOS. The app shows the value at the usual speed position for comparison with the treadmill display. Its meaning is unconfirmed, even when it reads zero.

For a [read-only hardware check](docs/hardware-testing.md), choose **Copy diagnostics** before disconnecting. The report includes the OS, scan mode, FTMS results, packet counts and the time of the last speed sample when available. It omits the device name, Bluetooth ID and custom 128-bit service UUIDs. The app puts the report on your clipboard only when you ask.

Choose **Disconnect** to close the link. If the link drops, choose **Connect** again to reconnect manually. Each connection starts with fresh readings and packet counts. If the app cannot confirm disconnection, choose **Retry disconnect** before opening another link.

## Project documentation

- [Project plan](PROJECT_PLAN.md) covers scope, hardware findings, milestones and acceptance criteria.
- [Documentation index](docs/README.md) links to the architecture, toolchain and compatibility notes.
