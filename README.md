# FTMS Treadmill Remote

A planned free, offline Bluetooth remote for treadmills and walking pads with compatible Fitness Machine Service (FTMS) controls. The goal is to provide the basics of a physical remote using Flutter and Dart.

## Project status

The repository includes a Flutter preview for macOS and iOS. The first hardware milestone is to verify Bluetooth discovery, connection and device capabilities on those platforms. Android, Windows and Linux are planned for later phases.

Initial manual testing used nRF Connect on iOS with one treadmill advertised as `Linker`. That test confirmed FTMS control on the treadmill. Its retail model remains unidentified, and app compatibility will be verified separately for each treadmill and platform.

## Planned controls

- Select and connect to a compatible treadmill.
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

## Project documentation

- [Project plan](PROJECT_PLAN.md) covers scope, hardware findings, milestones and acceptance criteria.
- [Documentation index](docs/README.md) links to the architecture, toolchain and compatibility notes.
