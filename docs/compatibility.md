# Compatibility

This matrix tracks app builds and physical Bluetooth checks separately. The `Linker` entry describes the owner's earlier manual client test.

| Target | App build | Read-only Bluetooth | Motor control |
| --- | --- | --- | --- |
| macOS | Debug build verified | Pending, Phase 3 | Pending, Phase 4 |
| iOS | Debug Simulator build verified | Pending, Phase 3 | Pending, Phase 4 |
| Android | Planned, Phase 7 | Pending | Pending |
| Windows | Planned, Phase 8 | Pending | Pending |
| Linux | Planned, Phase 8 | Pending | Pending |
| iOS nRF Connect with `Linker` | Existing third-party client | Owner observed FTMS and speed range | Owner observed Start, speed change and Stop |

On December 16, 2026, the Phase 3.5 preview with `universal_ble` 3.5.0 passed macOS and iOS Simulator debug builds and signature checks using Flutter 3.50.2 outside the synced Documents folder. Both bundles contained the Bluetooth usage description. The signed macOS debug app had the Bluetooth device entitlement enabled.

Simulated peripherals covered discovery after a broad scan, telemetry-only support, malformed or missing values, and fresh discovery after reconnect. The range fixture came from the owner's earlier test. Feature flags were simulated.

Phase 3.5 tests covered notification delivery, indication confirmation and failure, both write modes, unsupported modes, timeouts without retries and cleanup on link loss. All writes used simulated devices. A widget test verified that the preview sent no commands while receiving speed and status updates.

Physical iPhone deployment, development-team signing and live Bluetooth checks on both platforms are pending. See the [build setup and signing notes](toolchain.md).

The [Flutter platform guides](https://docs.flutter.dev/platform-integration) document build-host requirements. Use a Mac for iOS and macOS, Windows for Windows, and Linux for Linux. The [toolchain notes](toolchain.md) record the Apple host checks for this project. The [platform research](platform-research.md) records documented plugin support and limits.

Use Flutter's deployment matrix to check framework-supported OS versions. Follow the Apple setup guides for local builds and device prerequisites. Record treadmill results separately for each tested OS and device. [Flutter supported deployment platforms](https://docs.flutter.dev/reference/supported-platforms) · [macOS setup](https://docs.flutter.dev/platform-integration/macos/setup) · [iOS setup](https://docs.flutter.dev/platform-integration/ios/setup)

For every new device or platform, record build status, supported controls, OS version, test client and observed behavior using the [hardware test checklist](hardware-testing.md). Adopt a model for public compatibility only after observing the advertised features on that model and platform.
