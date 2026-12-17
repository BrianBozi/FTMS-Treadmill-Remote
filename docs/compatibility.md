# Compatibility

This matrix tracks app builds and physical Bluetooth checks separately. The `Linker` entry describes the owner's earlier manual client test.

| Target | App build | Read-only Bluetooth | Motor control |
| --- | --- | --- | --- |
| macOS | Debug build launched | Phase 3.6 read-only checks passed with physical Bluetooth power loss deferred. The app recovered after permission was restored and received fresh packets after manual reconnect. Speed field unverified. | Pending, Phase 4 |
| iOS | Simulator build verified. Development-signed build launched on iPhone 15 Pro Max. | Phase 3.6 read-only checks passed. The app remained connected on return to the foreground, recovered from permission denial and resumed notifications after Bluetooth power loss and manual reconnect. Speed field unverified. | Pending, Phase 4 |
| Android | Planned, Phase 7 | Pending | Pending |
| Windows | Planned, Phase 8 | Pending | Pending |
| Linux | Planned, Phase 8 | Pending | Pending |
| iOS nRF Connect with `Linker` | Existing third-party client | Owner observed FTMS and speed range | Owner observed Start, speed change and Stop |

On December 16, 2026, the Phase 3.6 preview with `universal_ble` 3.5.0 passed macOS and iOS Simulator debug builds and signature checks using Flutter 3.50.2 outside the synced Documents folder. The macOS app launched with its Bluetooth device entitlement enabled. The unsigned iPhone debug build also compiled. All three bundles contained the Bluetooth usage description.

The [third Mac report](hardware-testing.md#mac-treadmill-data-reports) and [first iPhone report](hardware-testing.md#iphone-treadmill-data-report) showed the same FTMS properties, speed limits and [18-byte layout](ftms-protocol.md#unverified-18-byte-treadmill-data-layout). The preview classified all 1,512 Mac packets and all 79 iPhone packets as unverified. Neither run recorded an invalid packet. Both reports showed a latest candidate of 0.00 km/h. The owner confirmed the belt was stationary during the Mac run. The field's meaning remains unconfirmed.

Simulated peripherals covered discovery after a broad scan, telemetry-only support, malformed or missing values, and fresh discovery after reconnect. A widget test uses synthetic notifications to reproduce the third report's packet count and last candidate. It checks that copying the report keeps that zero separate from measured speed.

Phase 3.5 tests covered notification delivery, indication confirmation and failure, both write modes, unsupported modes, timeouts without retries and cleanup on link loss. All writes used simulated devices. A widget test verified that the preview sent no commands while receiving speed and status updates.

Phase 3.6 tests used simulated peripherals to verify packet counts, speed receipt times and diagnostics after a discovery timeout. A phone-sized widget test verified that copying the report omitted the peripheral name, device ID and custom 128-bit service UUID.

During the [iPhone-to-Mac handoff](hardware-testing.md#mac-rediscovery-check), the Mac found the treadmill only after the owner disconnected on the iPhone. Simulated Bluetooth power loss passed on Mac. The physical power-off check is deferred because the Mac uses wireless input devices. Speed verification during motion belongs to Phase 4.

Xcode 26.3 signed the Phase 3.6 release configuration for development and installed version 0.1.0 (1) on an iPhone 15 Pro Max running iOS 27.3. The signing team was supplied at build time. The signature, certificate, app ID and device registration matched the provisioning profile. After iOS blocked the initial launch, the owner confirmed the app opened and Xcode verified the running process. See the [build setup and signing notes](toolchain.md).

The [Flutter platform guides](https://docs.flutter.dev/platform-integration) document build-host requirements. Use a Mac for iOS and macOS, Windows for Windows, and Linux for Linux. The [toolchain notes](toolchain.md) record the Apple host checks for this project. The [platform research](platform-research.md) records documented plugin support and limits.

Use Flutter's deployment matrix to check framework-supported OS versions. Follow the Apple setup guides for local builds and device prerequisites. Record treadmill results separately for each tested OS and device. [Flutter supported deployment platforms](https://docs.flutter.dev/reference/supported-platforms) · [macOS setup](https://docs.flutter.dev/platform-integration/macos/setup) · [iOS setup](https://docs.flutter.dev/platform-integration/ios/setup)

For every new device or platform, record build status, supported controls, OS version, test client and observed behavior using the [hardware test checklist](hardware-testing.md). Adopt a model for public compatibility only after observing the advertised features on that model and platform.
