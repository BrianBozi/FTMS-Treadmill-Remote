# Development toolchain

Use Flutter **3.50.2 stable** with its bundled **Dart 3.14.2** for Phase 1 and pin that Flutter version in CI. This release meets the published SDK floors of the shortlisted packages. Dependency resolution and native plugin builds will be verified as packages are introduced. See the [SDK archive](https://docs.flutter.dev/install/archive) and [platform research](platform-research.md).

## Verified Apple development host

Checked December 7, 2026, on macOS 26.5.1 with Apple Silicon.

| Check | Result |
| --- | --- |
| SDK install | Official arm64 archive matched its published SHA-256. Framework revision `7ba05ddf9b`. |
| Flutter Doctor | Flutter, Xcode and network checks passed. |
| Xcode and CocoaPods | Xcode 26.3 build `17C529` and CocoaPods 1.16.2. |
| Build SDKs | Xcode listed the iOS 26.2, iOS Simulator 26.2 and macOS 26.2 SDKs. |
| Installed simulator runtimes | CoreSimulator listed iOS 16.4, 17.2 and 26.3. |
| Android | Doctor reported missing Android SDK command-line tools. Address this when Android work begins in Phase 7. |
| Windows and Linux | Build verification is scheduled for their respective hosts in Phase 8. |

The archive and checksum were obtained from the [official Flutter macOS release manifest](https://storage.googleapis.com/flutter_infra_release/releases/releases_macos.json). These checks establish the local toolchain status. App builds and physical signing are tracked in the [compatibility matrix](compatibility.md).

## Selecting the SDK locally

On this Mac, the new SDK is installed at `~/FlutterDev/3.50.2/flutter`. Select it for the current shell before running project commands. Other contributors can substitute their own installation path.

```sh
export PATH="$HOME/FlutterDev/3.50.2/flutter/bin:$PATH"
flutter --version
flutter doctor -v
```

## Phase 1 handoff

Start the Flutter project with macOS and iOS targets and a placeholder interface. Add formatting, analysis, a smoke test and CI using the pinned SDK. Verify a macOS build and an iOS simulator build, and record physical-device signing separately. Phase 3 will evaluate the BLE adapter version against hardware and determine whether any native platform code is necessary. License selection remains an owner decision.
