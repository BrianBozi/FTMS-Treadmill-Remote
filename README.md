# FTMS Treadmill Remote

A planned free, offline Bluetooth remote for treadmills and walking pads with compatible Fitness Machine Service (FTMS) controls. The goal is to provide the basics of a physical remote using Flutter and Dart.

## Project status

Phase 0 research and planning are complete. The next milestone is a Flutter project for macOS and iOS. The first hardware milestone is to verify Bluetooth discovery, connection and device capabilities on those platforms. Android, Windows and Linux are planned for later phases.

Initial manual testing used nRF Connect on iOS with one treadmill advertised as `Linker`. That test confirmed FTMS control on the treadmill. Its retail model remains unidentified, and app compatibility will be verified separately for each treadmill and platform.

## Planned controls

- Select and connect to a compatible treadmill.
- Start with a deliberate confirmation, stop with one action, and adjust speed within the verified device limits.
- Show measured belt speed separately from the requested target and display speeds in MPH or KM/H.
- Report when the connection drops or the belt state cannot be confirmed.

Keep the treadmill's physical stop method within reach. Bluetooth can disconnect while the belt is moving. Reconnecting will never start or resume the treadmill.

## Project documentation

- [Project plan](PROJECT_PLAN.md) covers scope, hardware findings, milestones and acceptance criteria.
- [Documentation index](docs/README.md) links to the architecture, toolchain and compatibility notes.
