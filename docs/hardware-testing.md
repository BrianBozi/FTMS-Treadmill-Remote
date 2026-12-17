# Apple Bluetooth test checklist

The owner manually tested one treadmill advertised as `Linker` using nRF Connect on iOS. The [project plan](../PROJECT_PLAN.md) records the observed operations, UUIDs and known response bytes. The Flutter preview results below come from read-only runs on a Mac and a physical iPhone. The copied reports omit the device identity.

## Phase 3 read-only treadmill proof

Run the same checklist on a Mac and a physical iPhone. Record each result against the OS, SDK and adapter version used.

1. Check app permission denial and Bluetooth power loss separately. On Mac, use [System Settings → Privacy & Security → Bluetooth](https://support.apple.com/guide/mac-help/mchl211c911f/mac) to disable access for **FTMS Treadmill Remote** only. Scan, check for the permission message, then restore access and rescan. Leave system Bluetooth on if the keyboard or mouse depends on it and defer the power-loss check.
2. Scan for FTMS advertisements and try the broader scan when `Linker` does not appear in the preferred results. Connect after selecting the intended device.
3. Record the advertised service list separately from the services and characteristic properties discovered after connection. Read feature and speed-range values.
4. Record each subscription result for Treadmill Data, Machine Status and the control point. Record any packets received separately. A quiet treadmill may leave **Last measured speed** at **Awaiting speed**. Record zero only for an explicit zero reading.
5. Check the indicated write mode when **Indications confirmed** appears. On a non-actuating peripheral with both Notify and Indicate, expect **Indications unconfirmed** and no selected write mode. See [Apple subscription behavior](https://developer.apple.com/documentation/corebluetooth/cbperipheral/setnotifyvalue%28_%3Afor%3A%29).
6. Once subscription attempts finish, choose **Copy diagnostics** and paste the report into the run notes. Record the observation duration. Each received count includes invalid packets. A successful subscription may receive zero packets. The speed timestamp records receipt on the phone or Mac in UTC.
7. Disconnect and reconnect manually. Confirm subscriptions are recreated and previous measurements, events and counters are cleared. On iPhone, background and resume the app and observe whether the link and subscriptions survive. Capture a second report before disconnecting.

Keep physical treadmill probing to reads and subscriptions during Phase 3. Use the in-memory adapter or a non-actuating BLE test peripheral to cover both control-point write modes, response indications, timeouts and late responses. Use a physical iPhone and Mac for platform BLE results and record simulated results separately.

### Phase 3.6 physical results

Use one column per platform. For each run, attach the copied text to the test notes and record observations that the connected preview cannot capture. If a scan or connection fails, record the exact message and mark the remaining checks untested. The preview clears its report when the connection closes.

| Observation | Mac | Physical iPhone |
| --- | --- | --- |
| Date, OS, app revision, Flutter and BLE package versions | December 16–17, 2026 UTC, macOS 26.5.1 (25F80), Phase 3.6 previews based on `2c25199`, Flutter 3.50.2, universal_ble 3.5.0 | Installed December 17, 2026 UTC, iPhone 15 Pro Max, iOS 27.3 (24C69), Phase 3.6 preview 0.1.0 (1), Flutter 3.50.2, universal_ble 3.5.0 |
| App launch | Passed | Passed. The owner confirmed launch and the running process matched the installed app. |
| Treadmill model and firmware if known | Unconfirmed | Unconfirmed |
| App permission denied and restored | Passed. The permission warning appeared and the preview recovered when access was restored. | Passed. The owner saw the warning and confirmed the preview worked again after restoring access. |
| Bluetooth off | Physical test deferred to keep the wireless keyboard and mouse available. Simulated session loss, scan interruption and retry message passed. | Passed. The owner saw the connection loss and Bluetooth-off warnings. After restoring Bluetooth and reconnecting manually, the packet count increased again. |
| Scan mode, advertised services and connection | FTMS scan, advertised `1826`, connected | FTMS scan, advertised `1826`, connected |
| Feature and range reads | Read `2ACC` and `2AD4` | Read `2ACC` and `2AD4` |
| Machine and target flags | `0x00005645` and `0x00000005` | `0x00005645` and `0x00000005` |
| Range, increment and highest whole step | 1.60–8.04 km/h, 0.32 km/h, 8.00 km/h | 1.60–8.04 km/h, 0.32 km/h, 8.00 km/h |
| Notification subscriptions | Active on `2ACD` and `2ADA` | Active on `2ACD` and `2ADA` |
| Control point `2AD9` | Indications confirmed. Write Without Response selected. | Indications confirmed. Write Without Response selected. |
| Latest copied report, Treadmill Data `2ACD` | 1,512 received, 0 invalid, 1,512 unverified | 79 received, 0 invalid, 79 unverified |
| Speed candidate in that report | 0.00 km/h | 0.00 km/h |
| Machine status and control point packets | 0 on each | 0 on each |
| Disconnect and manual reconnect | Passed. The counter reset on reconnect without an app restart. In a later iPhone-to-Mac handoff, the owner saw the Mac counter increase after reconnecting. | Passed. The owner reconnected manually and saw the Treadmill Data counter reset and begin increasing again. |
| Background and resume | Outside this check | The owner returned to a connected app with 117 packets and did not need to reconnect. |

### iPhone Bluetooth power-loss check

With the belt stationary and the preview connected, turn off Bluetooth on the iPhone under **Settings → Bluetooth**. The [Control Center button](https://support.apple.com/en-us/102412) can leave Bluetooth available. Return to the preview and check for **Connection lost**. Try scanning while Bluetooth is off and check for **Turn on Bluetooth, then scan again.** Restore Bluetooth, scan and reconnect manually. Confirm that fresh Treadmill Data packets arrive.

### iPhone Treadmill Data report

The iPhone 15 Pro Max report captured at 2026-12-17 05:13:02.518873 UTC showed 79 packets matching the [unverified 18-byte layout](ftms-protocol.md#unverified-18-byte-treadmill-data-layout) with flags `0x2584`. The latest candidate arrived at 05:13:02.405195 UTC, about 114 ms before capture. The report gives only the last candidate. The observation duration and physical belt state were not recorded.

The count on return was 38 higher than in the earlier report. The observations do not establish when those packets arrived or whether notifications continued throughout the background interval.

Both platforms reported average speed and speed targeting support. Neither preview sent commands. The reports confirm subscription setup on `2ADA` and `2AD9`. Delivery of machine status events and command replies remains untested.

### Mac Treadmill Data reports

All three reports showed the same feature flags, speed limits and subscription results. The owner supplied diagnostic summaries without raw packet captures.

| Captured (UTC) | Received | Invalid | Observation |
| --- | ---: | ---: | --- |
| 2026-12-16 21:23:28 | 4 | 4 | The first preview did not record the rejection reason. |
| 2026-12-17 00:58:13 | 3 | 3 | Last rejection was `Flags 0x2584 require 15 bytes, received 18`. The other two layouts are unknown. |
| 2026-12-17 01:43:18.691998 | 1,512 | 0 | The updated preview classified all 1,512 as [unverified 18-byte packets](ftms-protocol.md#unverified-18-byte-treadmill-data-layout). The latest candidate was 0.00 km/h at 01:43:18.332073 UTC. |

The owner confirmed that the belt remained stationary during the third run. The latest candidate was consistent with that observation and arrived about 360 ms before the report. The report shows only the last value. A zero value alone cannot verify the field position. Leave moving-belt comparisons for the owner-run Phase 4 check.

### Mac rediscovery check

During the iPhone-to-Mac handoff, the treadmill did not appear in the Mac scan while the iPhone was connected. After the owner disconnected on the iPhone, the Mac found the treadmill, reconnected and received fresh packets. This treadmill may stop advertising while connected. The test did not establish whether it accepts simultaneous connections.

On December 16, 2026, after closing the earlier preview, a temporary read-only build reported Bluetooth permission granted, the adapter powered on and zero system-connected FTMS devices. The filtered and broad scans each returned zero devices in ten seconds. A separate direct Core Bluetooth scan with no service filter was active for twelve seconds and received zero discoveries. The following broad scan also received zero plugin events. After the preview restarted, the owner found the treadmill through the FTMS scan and reconnected. The cause of the empty scans remains unresolved.

The copied report omits the device name, Bluetooth ID and custom 128-bit service UUIDs. Review any additional notes or screenshots for identifiers before sharing them.

## Phase 4 owner-run motion verification

The owner runs the motion checks with the belt clear and the physical stop method immediately available. Compare the command result, received machine status, measured belt speed and observed belt behavior on each tested platform. Record whether a Stop indication precedes actual belt rest and whether the machine publishes usable zero-speed samples at rest. Record accepted speed increments and upper-bound observations separately. Use the physical stop method if remote Stop is unavailable or its result is uncertain.

## Recording results

For each run record date, OS, app revision or client name, adapter version, treadmill model and firmware if available, test steps, result and evidence type. Mark the type as physical observation, simulator, in-memory adapter or pending. Remove Bluetooth identifiers from packet fixtures committed to the repo. Update the [compatibility matrix](compatibility.md) only after recording the evidence.
