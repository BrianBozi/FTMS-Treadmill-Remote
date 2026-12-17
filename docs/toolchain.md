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

## Run and verify the starter

Run these commands from the repository root with Flutter 3.50.2 on your path.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub --fatal-infos
flutter test --no-pub
```

The GitHub Actions workflow runs these checks on pull requests and pushes to `main`. The entry point is `lib/main.dart`, the preview and themes live in `lib/app/`, and the first unit and widget tests are in `test/app/`. For an Apple build check, use the debug macOS and iOS simulator targets.

```sh
flutter build macos --debug --no-pub
flutter build ios --debug --simulator --no-pub
```

Run the preview on macOS with `flutter run -d macos`. For iOS, open Simulator from Xcode, boot an iPhone and run `flutter devices`. Pass the simulator's listed ID to `flutter run -d <simulator-id>`. A successful run shows the app name and two scan options. The Connect action appears beside each result once scanning finishes. Use a physical Mac and iPhone for [Bluetooth verification](hardware-testing.md).

Choose your own development team in Xcode when testing on a physical iPhone. Keep personal signing settings out of Git. If iOS requires developer trust after installation, open **Settings → General → VPN & Device Management**. Under **Developer App**, verify that the certificate belongs to your development account and lists FTMS Treadmill Remote before trusting it. See [Flutter’s physical iOS setup guide](https://docs.flutter.dev/platform-integration/ios/setup). Record device and signing checks separately from the simulator build in the [compatibility matrix](compatibility.md).

### Apple builds in synced folders

On the development Mac, File Provider attached Finder metadata to generated app and framework bundles under the Documents workspace. The macOS build reported `resource fork, Finder information, or similar detritus not allowed`. The iOS simulator build reported Xcode status 255 with the same code-signing error in verbose output. If either error occurs, build from a checkout in a local folder outside any sync service. [Apple code-signing guidance](https://developer.apple.com/library/archive/qa/qa1940/_index.html)
