# FTMS Treadmill Remote — Project Plan

## 1. Project objective

Build a lightweight, offline, cross-platform Bluetooth remote for treadmills and walking pads that expose usable Fitness Machine Service (FTMS) controls. Publish compatibility by tested device and platform.

The motivation for this project is that many treadmills rely on physical remotes that can easily be lost or broken. Existing mobile applications often charge subscription fees for basic remote-control functionality.

We want to provide a free, simple, offline alternative.

This is a remote control, not a fitness tracking application. Avoid unnecessary features and overengineering.

### Target platforms

- macOS — menu bar application
- iOS — mobile application
- Android — mobile application
- Windows — system tray application
- Linux — system tray application where supported

Prioritize macOS and iOS for the first hardware checks. Start with a simple diagnostic window on macOS and a foreground app on iOS. Add Android, Windows and Linux after the Apple compatibility milestone. Track build verification separately from physical Bluetooth verification for each platform.

## 2. Technology stack

- Flutter
- Dart
- Bluetooth Low Energy (BLE)
- Bluetooth Fitness Machine Service (FTMS)
- Flutter and Dart testing frameworks

Evaluate the following dependencies before integrating them:

- `universal_ble` — cross-platform Bluetooth communication
- `tray_manager` — desktop menu bar and system tray integration
- `window_manager` — desktop window management
- `shared_preferences` — noncritical local preferences via `SharedPreferencesAsync`

Verify SDK constraints, minimum OS versions, licensing, maintenance and platform limitations before selecting dependency versions. Evaluate `universal_ble` first and record the version proven on Apple hardware. Pin the SDK version used by local development and CI, and commit the Flutter app's dependency lockfile when the project is initialized. Select tray and window packages when implementing the desktop shell.

The declared platform support of a package is a starting point for evaluation. Record the SDK requirements for the exact release selected and verify the needed behavior on each target. The current `tray_manager` and `window_manager` releases documented during review require Flutter 3.50 and Dart 3.14 or later.

Use as few dependencies as reasonably possible. Do not introduce a backend, database server, authentication system or external API.

### Reference documentation

- https://docs.flutter.dev/
- https://dart.dev/
- https://pub.dev/packages/universal_ble
- https://pub.dev/packages/tray_manager
- https://pub.dev/packages/window_manager
- https://pub.dev/packages/shared_preferences
- [Flutter platform requirements](https://docs.flutter.dev/platform-integration)
- [Bluetooth SIG Fitness Machine Service 1.0.1](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/)
- [Bluetooth SIG FTMS control-point property tests](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=16)
- [Apple Core Bluetooth background processing](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/CoreBluetoothBackgroundProcessingForIOSApps/PerformingTasksWhileYourAppIsInTheBackground.html)

## 3. Confirmed hardware information

We have already performed manual Bluetooth testing on a physical treadmill using nRF Connect for iOS.

The exact retail model has not been confirmed, but the Bluetooth implementation has been investigated and tested.

### Bluetooth device

- Advertised name: `Linker`
- Communication: Bluetooth Low Energy
- Fitness Machine Service UUID: `1826`
- Connection: Successfully tested
- FTMS control: Successfully tested

### Confirmed characteristics

| UUID | Description |
|---|---|
| 1826 | Fitness Machine Service |
| 2ACC | Fitness Machine Feature |
| 2ACD | Treadmill Data |
| 2AD3 | Training Status |
| 2AD4 | Supported Speed Range |
| 2AD5 | Supported Inclination Range |
| 2AD9 | Fitness Machine Control Point |
| 2ADA | Fitness Machine Status |
| 2902 | Client Characteristic Configuration |

The tested treadmill exposes Write Without Response and Indicate. Standard FTMS specifies Write and Indicate, where Write uses a GATT response. Record the observed write-mode difference as a device compatibility quirk.

Discover and validate the properties during connection. Prefer Write With Response when advertised. Use Write Without Response when it is the only advertised write mode and indications are supported. Choose the mode before sending the command. A timed-out or rejected write must never trigger an automatic resend in the other mode.

Attach the response listener and confirm the control-point indication subscription before requesting control. For either write mode, only a matching successful FTMS indication establishes command acceptance.

### Verified commands

The following commands were successfully tested against the physical treadmill.

| Action | Hexadecimal payload |
|---|---|
| Request control | 00 |
| Start treadmill | 07 |
| Set speed to approximately 1.2 mph | 02C000 |
| Stop treadmill | 0801 |

A successful request-control response was observed:

`800001`

A successful stop/pause response was also observed:

`800801`

The commands were entered as continuous hexadecimal strings in nRF Connect. Our implementation should transmit raw bytes.

Control point responses follow the FTMS response format:

- Response opcode
- Original command opcode
- Result code
- Optional response parameters

Record transport completion, FTMS command acceptance and observed physical behavior separately. A successful Start or Stop response records acceptance. Machine status and fresh treadmill data provide separate evidence of belt motion.

### Supported speed range

The treadmill returned the following data from characteristic `2AD4`:

`A00024032000`

Decoded using standard FTMS little-endian values:

- Minimum speed: 1.60 km/h
- Maximum speed: 8.04 km/h
- Minimum increment: 0.32 km/h
- Approximate minimum speed: 1 mph
- Approximate maximum speed: 5 mph
- Approximate increment: 0.2 mph

The reported inclination range is zero.

These values are hardware-specific and must not be hardcoded into the application.

Keep speed and range values as integer hundredths of km/h. Convert to MPH or KM/H for display and avoid deriving the next target from a rounded label.

The reported maximum of 8.04 km/h is the upper bound and falls off the 0.32 km/h step sequence. On the grid anchored at 1.60 km/h, the highest in-range step is 8.00 km/h. Accept 8.04 km/h as the reported range endpoint during validation and cover it separately from the stepped speeds in tests. Cap ordinary speed increases at the highest in-range step until owner-run testing establishes that the treadmill accepts the off-grid endpoint. A device rejection leaves the last accepted target unchanged.

The device also exposes proprietary characteristics. Do not investigate or implement these unless standard FTMS functionality proves insufficient.

## 4. Architecture

Keep the Bluetooth transport, FTMS protocol, treadmill controller and user interface separate.

Suggested starting structure:

```
lib/
  main.dart
  app/
  core/
    bluetooth/
    ftms/
    treadmill/
  features/
    device_discovery/
    remote/
    settings/
  platform/
    desktop/
    mobile/

test/
  core/
    bluetooth/
    ftms/
    treadmill/
  features/

integration_test/

docs/
  architecture.md
  ftms-protocol.md
  hardware-testing.md
  compatibility.md
```

This structure is a starting point, not a rigid requirement. Adjust it when justified.

The FTMS protocol implementation should be pure Dart where possible so that it can be tested independently of Flutter and physical Bluetooth devices.

Use a transport abstraction to prevent the application from becoming tightly coupled to one Bluetooth package.

Avoid unnecessary architectural layers, excessive abstractions and dependencies.

### Controller state

Track these states independently so the UI can distinguish a healthy Bluetooth link, control permission and belt motion.

- **Connection and control.** Disconnected → connecting → discovering → subscribing → requesting control → ready. Keep a connected read-only state for a device that offers usable telemetry and lacks control capability or permission. A disconnection or loss of control invalidates command readiness.
- **Belt motion.** Unknown, stopped, starting, running or stopping. A pending transition may follow a user request. Confirm running or stopped using fresh treadmill data and machine status as available, with the required evidence documented per tested device. Stale, missing or contradictory evidence results in unknown state.
- **Command outcome.** Idle → awaiting indication → accepted, rejected or timed out. Allow one control-point procedure in flight per session. Match responses to the pending opcode and current connection. A timeout makes the outcome uncertain. Prevent delayed indications from completing another command and require session recovery before reusing an ambiguous opcode.

Keep the requested speed, last accepted speed target and measured belt speed distinct. A new connection starts with a fresh state and an empty command queue. Confirm the capabilities required for each control from the discovered service, characteristic properties, feature flags and any range data the control relies on.

## 5. Development workflow

Follow these rules throughout development:

- Use Git from the beginning.
- Inspect the repository before making changes.
- Initialize Git if a repository does not exist.
- If there are no commits, name the initial branch `main` and make a documentation-only baseline commit with the plan, README and documentation skeleton. For an existing history, inspect it and preserve its work.
- Create a separate branch for each development phase, starting with `TASK/project-planning` from the baseline.
- Commit planning decisions on the Phase 0 branch. Resolve how to carry approved changes forward before starting a subsequent phase.
- Use `FEATURE/`, `TASK/` or `FIX/` branch prefixes unless a phase specifies different casing.
- Never use `codex/`, `ai/` or similar branch prefixes.
- Do not implement multiple development phases in a single branch.
- Make small, meaningful commits.
- Include tests alongside the functionality being implemented.
- Do not commit failing tests or broken builds.
- Do not automatically merge branches or push changes.
- Do not overwrite unrelated user changes.
- Do not proceed to the next phase without approval.
- Document important technical decisions and platform limitations.

At the end of each phase, provide:

1. Summary of changes.
2. Files created or modified.
3. Tests added and their results.
4. Known issues or limitations.
5. Manual testing instructions, if applicable.
6. Commit hashes and current branch.
7. Recommended next phase.

Never claim that physical hardware or an unavailable platform has been tested.

---

# Development phases

## Phase 0 — Research and planning

Branch: `TASK/project-planning`

Review the project requirements and investigate the proposed technologies.

Tasks:

- Inspect the existing repository and development environment.
- Check installed Flutter and Dart versions. The workspace inspection found Flutter 3.19.4 and Dart 3.3.2 in SDK metadata. The Flutter CLI could not open its cache lockfile in the inspection environment.
- Set up and verify a compatible Flutter SDK before scaffolding. Record the selected versions, confirm the CLI can access its cache and run `flutter doctor -v` to check available Apple tooling. Record unavailable SDKs or other blockers.
- Review the official FTMS service and profile specifications, including control-point response handling and capability requirements.
- Compare BLE plugin support across the target platforms. Check documented discovery, Write With Response, Write Without Response and indication support.
- Define a small macOS and iOS compatibility proof for Phase 3. Start with discovery, service enumeration, feature and range reads, and subscription confirmation. Verify both write modes and indication delivery with a simulator or test peripheral where available. The existing nRF Connect observations are hardware evidence for the tested treadmill, with Flutter hardware validation still pending.
- Investigate macOS menu bar and Windows/Linux system tray integration. Review native build dependencies and expected tray limitations, including Linux desktop environments that lack a tray host.
- Investigate lifecycle and disconnection behavior, including iOS suspension, macOS popup dismissal and the path from a closed window to app termination.
- Identify native platform code that may be required.
- Review dependency licenses and record the SDK and version selection criteria.
- Document technical risks and the proposed controller states, discovery strategy and write-mode policy.

Deliverables:

- Project plan
- Architecture documentation
- FTMS protocol documentation
- Platform compatibility matrix with separate documentation, build and hardware verification entries
- Toolchain findings, dependency candidates and Apple compatibility proof checklist
- Recommended implementation approach and open decisions

Keep Phase 0 focused on planning, documentation and toolchain verification. Schedule application scaffolding for Phase 1 and Flutter BLE validation for Phase 3.

## Phase 1 — Project initialization

Branch: `task/project-initialization`

Create the foundation for the multiplatform Flutter project.

Tasks:

- Initialize the Flutter project.
- Configure macOS and iOS targets first. Add Android in Phase 7 and Windows/Linux in Phase 8, with builds checked on suitable host environments.
- Establish the initial directory structure.
- Configure formatting and static analysis.
- Configure unit and widget testing.
- Create README and development documentation.
- Configure appropriate Git ignore rules.
- Establish basic CI for formatting, analysis and tests.
- Select an open-source license after owner approval.

Use a placeholder application interface only.

Example commits:

- `Initialize multiplatform Flutter project`
- `Configure linting and test infrastructure`

Acceptance criteria:

- Project builds for macOS and iOS where the requisite build tooling is available. Record simulator, device and signing results separately.
- Static analysis passes.
- Initial tests pass.
- Development setup is documented.

## Phase 2 — FTMS protocol engine

Branch: `feature/ftms-protocol`

Implement the pure Dart FTMS protocol layer without connecting to physical Bluetooth hardware.

### Review checkpoints

Run the relevant tests and review each checkpoint before starting the next one.

1. **Command encoding.** Encode Request Control, Start, Stop and Set Target Speed. Match the recorded treadmill packets and reject speed values outside the command's unsigned 16-bit field.
2. **Packet decoding.** Define the standard UUIDs and decode control-point responses, supported speed ranges, flag-dependent treadmill data and machine status.
3. **Speed policy.** Implement MPH and KM/H conversions, device limits and increment handling.
4. **Verification and review.** Run the full formatting, analysis and regression checks and prepare the Phase 2 pull request.

Keep protocol speeds as integer hundredths of km/h. Keep decoded ranges, increment validity and the device's acceptance of off-grid endpoints separate.

### Required unit tests

Test:

- Request-control payload.
- Start payload.
- Stop payload.
- Known target-speed payload `02C000`.
- Successful command responses.
- Rejected and unsupported commands.
- Malformed and truncated responses.
- Little-endian encoding and decoding.
- Supported speed range fixture `A00024032000`.
- Minimum and maximum speed limits, including the reported 8.04 km/h endpoint and the last 8.00 km/h grid step.
- Speed increments and safety bounds, including misaligned endpoints and invalid ranges.
- MPH and KM/H conversion.
- Treadmill data packets with different optional fields.

Use the manually verified hardware commands as regression fixtures. Add actual packet traces from later hardware testing as they become available, with device identifiers removed and packet provenance recorded.

Example commits:

- `Implement FTMS command encoding`
- `Implement FTMS response and speed range decoding`
- `Add FTMS protocol regression tests`

Acceptance criteria:

- Protocol layer has no dependency on physical Bluetooth hardware.
- All protocol tests pass.
- Verified hardware commands produce the expected byte sequences.
- Invalid or out-of-range speeds are rejected.

## Phase 3 — Bluetooth communication

Branch: `feature/bluetooth-controller`

Implement the Bluetooth transport layer.

### Implementation checkpoints

Run the tests and review each checkpoint before starting the next one.

1. **Bluetooth foundation.** Define the transport and session interfaces, exercise them with an in-memory adapter and evaluate the BLE dependency in isolated Apple builds.
2. **Permissions and discovery.** Pin the evaluated package, configure the Apple runners, report adapter and permission state and support preferred and broader scans.
3. **Connection management.** Connect to the selected device, handle failures and timeouts and clean up on disconnect.
4. **FTMS discovery.** Inspect services and properties, read features and speed limits and recognize telemetry-only devices.
5. **Subscriptions and writes.** Confirm subscriptions and test write modes using fixtures or a non-actuating peripheral.
6. **Diagnostics and verification.** Use a read-only diagnostic view and the [hardware checklist](docs/hardware-testing.md) to record Mac and physical iPhone results separately.

Tasks:

- Detect Bluetooth availability and adapter state.
- Handle platform permissions.
- Scan for nearby BLE devices. Rank candidates advertising FTMS first and offer a user-initiated broader scan for treadmills that omit the UUID from advertising.
- Support connecting to and disconnecting from the device the user selects.
- Confirm FTMS and compatible treadmill controls through service and characteristic discovery after connecting.
- Read supported features and speed ranges. Show unsupported controls as unavailable.
- Subscribe to notifications and indications, and confirm the control-point subscription before enabling control acquisition.
- Select the supported write mode from discovered properties. Exercise both paths with automated fixtures and with a test peripheral when available.
- Handle connection failures and timeouts.
- Implement a mock Bluetooth transport for automated tests.
- Ensure subscriptions and resources are properly released.

Treat names such as `Linker` as display labels. Determine compatibility through discovered capabilities. Let the user select the candidate before connecting.

Run the Apple compatibility proof first. On both macOS and iOS, verify discovery, connection, reads, subscriptions and disconnect behavior against the test treadmill. Limit treadmill interaction to reads and subscriptions in this phase. Verify actual control-point responses from the treadmill during owner-executed tests in Phase 4. Pin the selected BLE package version and record Apple test results before expanding the platform scope.

Example commits:

- `Implement BLE transport abstraction`
- `Add Bluetooth discovery and connection handling`
- `Implement characteristic subscriptions and writes`
- `Add Bluetooth transport tests`

Acceptance criteria:

- The Apple builds can discover and connect to the test treadmill where physical testing is available. Document each platform's outcome separately.
- Tests cover selecting a device whose advertisement omits FTMS, discovering its service after connection and recognizing a device that offers only telemetry.
- Document the discovered characteristic properties, read the supported-speed range and confirm the control-point indication subscription.
- Report connection, permission and subscription failures clearly.
- Automated tests exercise both write-mode selection paths and can run without physical hardware.

## Phase 4 — Treadmill controller and hardware testing

Branch: `FEATURE/treadmill-controller`

Combine the Bluetooth transport and FTMS protocol layers into a functional treadmill controller.

Tasks:

- Request control after confirming the indication subscription.
- Implement start, stop, and bounded speed increases and decreases.
- Track requested speed, the latest accepted target and measured belt speed separately.
- Separate BLE write results, matching FTMS acknowledgments and physical state evidence.
- Serialize control-point procedures and use bounded command timeouts.
- Apply the controller states defined in Section 4. Clear pending commands on disconnect. When telemetry becomes stale, mark belt state unknown and hold Start and speed changes while keeping Stop available if the session can send it.
- Provide a temporary diagnostic interface for owner-run hardware testing that follows the same command and safety rules as the main remote.

### Safety requirements

- Require a deliberate confirmation for Start. Enable it only with control acquired, a validated speed range and a confirmed stopped state.
- Never automatically start the treadmill.
- Never automatically resume movement after reconnection.
- Never exceed the advertised speed limits.
- Never automatically retry a start command after an ambiguous timeout.
- A Stop request discards queued Start and speed changes and blocks new motion commands while stopping. Give Stop the next legal control-point slot when a procedure is already in flight.
- Keep Stop prominent and actionable whenever the active session can accept the command, even when belt motion is unknown. Stop requires no confirmation gesture. If the session cannot send Stop or the outcome is uncertain, display that condition and direct the user to the treadmill's physical stop method.
- Confirm stopped state with fresh machine evidence. Track the acknowledged Stop and the physical stop as separate outcomes.
- Do not assume Bluetooth disconnection stops the motor.
- Display an unknown machine state when communication is lost.
- Preserve access to physical safety mechanisms.
- Do not bypass safety features provided by the treadmill.

Codex must not initiate physical motor commands independently. Hardware tests involving movement require manual approval and execution by the project owner.

Perform initial motor tests with nobody standing on the treadmill, the belt clear and an independent physical stopping method available.

### Hardware testing

Manually verify:

- Discovery
- Connection
- Control acquisition
- Start
- Stop
- Speed increase
- Speed decrease
- Speed limits, distinguishing the last in-range step and the reported maximum endpoint
- Measured speed and machine-status evidence following Start and Stop, including whether status arrives before the belt comes to rest
- Unexpected disconnection
- Reconnection
- Application termination behavior
- Rejected and timed-out commands

Record the device model and firmware where identifiable, the platform and OS version, the observed indication and telemetry, and the owner's physical observation. Keep reproducible packet fixtures with identifiers removed. Label every result as observed, simulated or pending.

Acceptance criteria:

- The controller successfully operates the test treadmill.
- Automated tests cover Stop during a pending speed change, Stop with unknown belt state, discarded commands, late or mismatched indications, stale telemetry, ambiguous Start timeouts, loss of control and reconnect without command replay.
- Hardware test results are recorded separately for macOS and iOS where available. Record any unverified platform as pending.
- Known device-specific behavior is documented.

## Phase 5 — Shared application interface

Branch: `FEATURE/remote-interface`

Build the primary remote-control interface.

We will collaborate on the visual design before finalizing the UI. Do not generate an elaborate or generic AI-style dashboard.

The interface should feel like a lightweight native utility.

### Required functionality

- Bluetooth connection status
- Device selection
- Current treadmill speed
- Increase speed
- Decrease speed
- Start with a short, accessible confirmation
- Prominent, one-action Stop when the session can send it
- MPH/KM/H display
- Clear connection and command errors

### Design principles

- Minimal and functional.
- Native-feeling interactions.
- Light and dark mode.
- Responsive across mobile and desktop.
- Accessible controls and text.
- Keep Stop visible in the remote with clear feedback if the command cannot be sent or its outcome is uncertain.
- Distinguish measured belt speed from the requested or accepted target. Label stale or unavailable readings as unknown.
- No unnecessary navigation or dashboards.

Do not include workout history, calorie charts, AI assistants, social features or accounts.

Acceptance criteria:

- UI uses the shared treadmill controller.
- Controls correctly reflect connection and machine state.
- Widget tests cover Start confirmation, a one-action Stop, and feedback when belt state is unknown or remote Stop is unavailable.
- Interface is usable at mobile and compact desktop sizes.

## Phase 6 — macOS menu bar application

Branch: `FEATURE/macos-menubar`

Implement a native-feeling macOS menu bar experience.

Tasks:

- Add a menu bar icon.
- Open a compact remote window from the icon.
- Position the window near the menu bar where practical.
- Display connection status and current speed.
- Provide start, stop and speed controls.
- Hide the compact window on dismissal and keep the Bluetooth session owned by the running app. Test hide and reopen, explicit Quit, and connection loss separately.
- Support hiding the Dock icon if appropriate.
- Implement appropriate application termination behavior.
- Configure required macOS Bluetooth permissions and entitlements.
- Investigate optional launch at login.

Prefer shared Flutter functionality. Use limited native Swift integration only when needed to achieve reliable macOS behavior.

Acceptance criteria:

- Remote can be accessed directly from the menu bar.
- Closing the popup does not unintentionally disconnect the treadmill.
- Application lifecycle behavior is documented and tested.
- Existing shared controller and UI functionality are reused.

## Phase 7 — Mobile platform support

Branch: `FEATURE/mobile-support`

Finalize support for iOS and Android.

Tasks:

- Configure Bluetooth permissions and usage descriptions.
- Handle mobile application lifecycle events.
- Handle Bluetooth being disabled.
- Handle permission denial.
- Investigate backgrounding and screen-lock behavior.
- Ensure the application behaves correctly when interrupted.
- Optimize the remote interface for mobile.
- Test on physical devices where available.

Treat mobile control as foreground-only for the first release. On resume, revalidate the session and machine state before enabling Start or speed changes. Apple documents that `bluetooth-central` can handle certain background events, while iOS can still suspend or terminate the app. Investigate background support separately on each mobile platform and document the behavior observed on physical devices. [Apple Core Bluetooth background processing](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/CoreBluetoothBackgroundProcessingForIOSApps/PerformingTasksWhileYourAppIsInTheBackground.html)

Acceptance criteria:

- iOS and Android applications build.
- Required permissions are handled correctly.
- Mobile interface is responsive and accessible.
- Actual hardware compatibility is documented separately for each platform.

## Phase 8 — Windows and Linux support

Branch: `FEATURE/desktop-support`

Extend the desktop remote experience to Windows and Linux.

Tasks:

- Configure desktop BLE support once the respective build hosts and physical test environments are available. Use Windows for Windows builds and Linux for Linux builds.
- Implement system tray integration, and keep a normal window available on Linux desktops without a compatible tray host.
- Implement compact remote windows.
- Handle platform-specific Bluetooth errors.
- Document Linux Bluetooth and desktop environment requirements.
- Test desktop application lifecycle.
- Investigate appropriate installer and packaging formats.

Reuse the existing shared protocol, transport abstraction, treadmill controller and interface.

Split Windows and Linux into separate feature branches if the platform-specific work becomes substantial.

Acceptance criteria:

- Applications build on their respective hosts. Record builds separately from actual Bluetooth verification.
- System tray functionality works where supported. A normal window remains available on Linux when the tray is unavailable.
- Bluetooth behavior is verified on physical hardware when available.
- Unsupported desktop environments and limitations are documented.

## Phase 9 — Preferences and device persistence

Branch: `FEATURE/device-preferences`

Add lightweight local preferences using `SharedPreferencesAsync` for settings and saved-device references. Keep machine state, movement commands and command queues in memory for the active session.

Tasks:

- Remember previously connected treadmills.
- Save the preferred measurement unit.
- Save theme preferences.
- Support optional automatic reconnection, off by default.
- Allow saved devices to be forgotten.
- Save supported desktop preferences.

Do not persist credentials or unnecessary personal information.

Automatic reconnection must never automatically start or resume the treadmill. Revalidate the new session and require a fresh user action for Start.

Acceptance criteria:

- Preferences survive application restarts.
- Saved devices can be removed.
- Reconnection behavior is predictable.
- Persistence is covered by tests.

## Phase 10 — Quality assurance and release preparation

Branch: `TASK/release-preparation`

Prepare the initial public release.

Tasks:

- Review the complete codebase.
- Resolve outstanding bugs.
- Review dependency and open-source licenses.
- Complete unit, widget and integration testing.
- Review Bluetooth and physical safety behavior.
- Document installation instructions.
- Create a supported-device compatibility list.
- Add contribution guidelines.
- Configure platform build workflows.
- Investigate signing and distribution requirements.
- Prepare release notes.
- Prepare screenshots and application icons.

Describe the application as a cross-platform remote for FTMS-compatible treadmills and publish supported devices and features. Track build, read-only BLE and actual motor control verification separately for each device and operating system.

Proposed initial version: `0.1.0`

---

## Non-goals

The initial application will not include:

- User accounts
- Paid subscriptions
- Advertising
- Analytics or telemetry
- Cloud synchronization
- Workout programs
- Health platform integration
- Calorie tracking
- Proprietary treadmill protocol support
- Automatic motor operation

These features should not be introduced without explicit discussion.

## Initial instructions for Codex

Start by inspecting the repository and reviewing this entire project plan.

Begin with Phase 0 only.

Identify technical problems, questionable assumptions, dependency limitations and potential improvements before implementation.

If the repository does not exist, propose Git initialization before creating the Flutter project. If it exists without a baseline, follow the documentation-only baseline workflow in Section 5.

Do not scaffold the full application, implement Bluetooth commands, build the UI or begin subsequent phases without approval.

Present the findings and proposed architecture for review before moving forward.
