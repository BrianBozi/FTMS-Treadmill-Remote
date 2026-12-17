# Architecture

Use one Flutter and Dart application with a shared treadmill controller. Phase 1 starts with a placeholder macOS and iOS app. The [BLE](glossary.md#bluetooth-basics) adapter, protocol logic and motion controls arrive in the phases listed in the [project plan](../PROJECT_PLAN.md).

## Modules

| Module | Interface and responsibility |
| --- | --- |
| Flutter remote and platform shell | Render controller snapshots and forward explicit user actions. The shell reports foreground, window visibility and quit events without managing Bluetooth itself. |
| Treadmill controller | Accept a selected device and user intents for connection, Start, Stop and speed adjustment. Publish one snapshot with connection, control permission, command outcome, capabilities and fresh belt evidence. Own the command queue and lifecycle policy. |
| FTMS protocol | Take bytes or typed values and return decoded data, encoded payloads or validation errors. Keep the protocol pure Dart so fixtures can exercise it without Flutter or a device. |
| BLE transport | Scan, open one selected peripheral session, and expose discovered characteristics, reads, subscriptions, writes and link events. Translate platform errors and isolate plugin-owned objects. |

The [BLE transport interface](../lib/core/ble/ble_transport.dart) separates the app from the plugin. A scan yields advertisements. The user selects a device by its platform ID, even when names repeat or services are absent from the advertisement. Each connection returns a new session. Its `disconnected` future completes on local disconnect or link loss. Closing an old session leaves a newer connection intact.

The [in-memory adapter](../test/support/in_memory_ble_transport.dart) replays scan results and simulates link loss in tests. The [Apple scanner](../lib/platform/universal_ble_scanner.dart) implements the scan portion of the interface. It requests access when a scan starts, monitors Bluetooth availability and stops on cancellation, adapter loss or a ten-second deadline. Only one scan can own the plugin's shared result stream at a time.

[Treadmill discovery](../lib/core/ble/treadmill_discovery.dart) requests the FTMS service filter by default. An explicit broader scan removes that filter. Each scan merges partial advertisements by device ID and lists FTMS candidates first. The preview receives snapshots and typed failures without importing the plugin.

The [Bluetooth transport](../lib/platform/universal_ble_transport.dart) reserves one session from the start of a connection attempt. It listens for device and adapter changes before connecting. An attempt has a 15-second deadline. On timeout the transport requests cancellation of the native link. A disconnect has a five-second deadline and requires evidence of closure. If cleanup remains unconfirmed, the same session stays reserved for a manual disconnect retry. A lost link releases its listeners and requires a new user selection. The preview exposes these link states while FTMS capability checks and control acquisition remain separate milestones.

Flutter's architecture guide gives examples of keeping widget behavior separate from state and platform access. The module table above defines the split for this app. [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide)

### Read-only capability discovery

After connection, [capability discovery](../lib/core/ble/treadmill_capabilities.dart) inspects the FTMS service on that session. An omitted service in the scan does not prevent discovery. The adapter rejects ambiguous UUIDs, applies a ten-second timeout to each native discovery or read and discards results after disconnect. On a rapid reconnect, it waits for any outstanding discovery for that device to finish before requesting a fresh service list.

The feature and range reads are independent. A missing, unreadable or malformed value leaves the other result visible. The [preview](../lib/app/treadmill_details.dart) reports properties and decoded values separately from subscription results.

### Session subscriptions

The [treadmill monitor](../lib/core/ble/treadmill_monitor.dart) subscribes to Treadmill Data, then Machine Status and control point replies where supported. Each subscription tracks its own progress and packet errors. A failed control point subscription leaves working telemetry available. Closing the monitor clears its readings immediately and releases listeners, including any whose setup was still pending.

The adapter attaches each listener before enabling updates so it can receive the first packet during setup. A write requires confirmed indications on the same session and characteristic plus a supported [write mode](ftms-protocol.md#commands-and-confirmation). Only simulated tests exercise this path. The preview never requests control or issues motion commands.

### Read-only diagnostics

The [diagnostic view](../lib/app/treadmill_details.dart) combines the scan mode and advertised services with [formatted FTMS results](../lib/app/treadmill_diagnostics.dart). It keeps the scan information visible if discovery fails. The screen and clipboard report share the same session snapshot. The report excludes the peripheral name, platform device ID and custom 128-bit service UUIDs.

The monitor counts packets per characteristic without retaining a packet log. It tracks the [unverified 18-byte layout](ftms-protocol.md#unverified-18-byte-treadmill-data-layout) separately from invalid packets. Its candidate speed has its own timestamp. Only a standard speed sample updates measured speed and its receipt time. Both readings and all counts clear on disconnect.

## Connection and command policy

1. Prefer showing candidates advertising FTMS and offer a broader scan for devices that omit it. The user selects a device before the adapter connects.
2. Discover the FTMS capabilities for the selected peripheral. Attach event listeners, confirm the control-point indication subscription and acquire control before sending motion commands. Offer read-only telemetry if it is available and control cannot be acquired.
3. Register the pending command with the current session and opcode before writing. Keep one procedure in flight until its matching indication, an explicit failure or a bounded timeout. A new session discards old subscriptions, queued commands and pending responses.
4. Stop discards any unsent Start and speed changes. If the link can still send it, dispatch Stop at the next available procedure slot. A procedure already submitted may complete before Stop can go out. Show when remote Stop is unavailable or unconfirmed and point the user to the treadmill's physical stop method.

After an ambiguous timeout, block movement-increasing commands until the session is recovered. Ignore results from a prior session and avoid reusing an ambiguous opcode in the same session. The user must confirm each Start from a confirmed stopped state with a valid speed range and control permission. Return to unknown belt state after connection loss or stale telemetry. Reconnect and mobile resume must rebuild readiness before moving the belt. Link status, control permission and physical belt evidence are independent.

The controller keeps the requested target, last accepted target and measured belt speed separate. Use fresh measured speed as the primary evidence of motion and corroborate it with machine status when available. Document the evidence sufficient to report a stopped belt for each tested device. The [protocol notes](ftms-protocol.md) and [hardware checklist](hardware-testing.md) define what to record from the test device.

## Ownership and verification

The running macOS app owns the session while its popup is hidden. Treat explicit Quit, app termination and sleep as separate cases. The first iOS release uses foreground control and revalidates state on resume. The UI never treats app quit or loss of Bluetooth as evidence that the treadmill stopped.

Use Flutter's lifecycle callbacks for foreground and resume events. Window visibility remains a separate input from the desktop shell. [Flutter AppLifecycleListener](https://api.flutter.dev/flutter/widgets/AppLifecycleListener-class.html)

Test the protocol through recorded byte fixtures. Test permission loss, delayed indications, ambiguous timeouts, Stop priority and reconnect through the controller using the in-memory adapter and deterministic time. Use the same controller interface in the diagnostic view and the public remote so both exercise the same rules.
