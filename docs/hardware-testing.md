# Apple Bluetooth test checklist

The owner manually tested one treadmill advertised as `Linker` using nRF Connect on iOS. The [project plan](../PROJECT_PLAN.md) records the observed operations, UUIDs and known response bytes. The retail model, firmware, Flutter behavior, and macOS results are pending.

## Phase 3 read-only treadmill proof

Run the same checklist on a Mac and a physical iPhone. Record each result against the OS, SDK and adapter version used.

1. Verify that Bluetooth permission denial and Bluetooth-off conditions yield distinct, actionable statuses.
2. Scan for FTMS advertisements and try the broader scan when `Linker` does not appear in the preferred results. Connect after selecting the intended device.
3. Record the advertised service list separately from the services and characteristic properties discovered after connection. Read feature and speed-range values.
4. Record each subscription result for Treadmill Data, Machine Status and the control point. Record any packets received separately. A quiet treadmill may leave **Last measured speed** at **Awaiting speed**. Record zero only for an explicit zero reading.
5. Check the indicated write mode when **Indications confirmed** appears. On a non-actuating peripheral with both Notify and Indicate, expect **Indications unconfirmed** and no selected write mode. See [Apple subscription behavior](https://developer.apple.com/documentation/corebluetooth/cbperipheral/setnotifyvalue%28_%3Afor%3A%29).
6. Disconnect and reconnect manually. Confirm subscriptions are recreated and previous measurements and events are cleared. Background and resume the iPhone app and observe whether the link or subscriptions survive.

Keep physical treadmill probing to reads and subscriptions during Phase 3. Use the in-memory adapter or a non-actuating BLE test peripheral to cover both control-point write modes, response indications, timeouts and late responses. Use a physical iPhone and Mac for platform BLE results and record simulated results separately.

## Phase 4 owner-run motion verification

The owner runs the motion checks with the belt clear and the physical stop method immediately available. Compare the command result, received machine status, measured belt speed and observed belt behavior on each tested platform. Record whether a Stop indication precedes actual belt rest and whether the machine publishes usable zero-speed samples at rest. Record accepted speed increments and upper-bound observations separately. Use the physical stop method if remote Stop is unavailable or its result is uncertain.

## Recording results

For each run record date, OS, app revision or client name, adapter version, treadmill model and firmware if available, test steps, result and evidence type. Mark the type as physical observation, simulator, in-memory adapter or pending. Remove Bluetooth identifiers from packet fixtures committed to the repo. Update the [compatibility matrix](compatibility.md) only after recording the evidence.
