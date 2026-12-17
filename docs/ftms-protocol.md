# FTMS protocol

See the [glossary](glossary.md) for Bluetooth terminology and a guide to reading packet counts.

The app acts as a Bluetooth LE central and as an FTMS collector. Read the Bluetooth SIG [Fitness Machine Service 1.0.1](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/) and [Fitness Machine Profile 1.0.1](https://www.bluetooth.com/specifications/specs/fitness-machine-profile-1-0-1/) under the adopted specifications. The table below names the subset used for treadmill control. [Bluetooth SIG Assigned Numbers](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html)

| UUID | Purpose |
| --- | --- |
| `1826` | Discover the Fitness Machine Service. |
| `2ACC` | Read Fitness Machine Feature and Target Setting Feature bitfields. |
| `2ACD` | Subscribe to Treadmill Data for measured belt speed when present. |
| `2AD4` | Read the supported speed range before enabling Start or speed adjustment. |
| `2AD9` | Send control procedures and receive response indications. |
| `2ADA` | Subscribe to Fitness Machine Status for reported state changes. |

The Dart decoders accept one characteristic value at a time. Invalid frames throw `FormatException`. Unrecognized control result codes and machine status events remain distinguishable from success or a known state, with their numeric codes and any parameters preserved.

## Interpreting discovered capabilities

The [feature decoder](../lib/core/ftms/ftms_features.dart) reads exactly eight bytes from `2ACC`. The first little-endian 32-bit field describes machine features. Bit 0 indicates average speed reporting. The second field describes target settings. Its bit 0 indicates speed targeting. The preview preserves both fields in hexadecimal. See the [Fitness Machine Service specification, §4.3.1](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/) and the [Bluetooth SIG target speed test](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=53).

The preview looks for Notify on Treadmill Data. It classifies a treadmill as telemetry-only unless the control point offers Indicate and at least one write mode. To report speed targeting, the preview also requires the target speed bit and a range that passes the speed policy. Subscription confirmation and control permission are separate checks. The [Mac report](hardware-testing.md#phase-36-physical-results) records the feature fields and speed range. The flags on each Treadmill Data notification are independent of those feature fields.

## Subscriptions

The preview listens for notifications on `2ACD` and, where available, `2ADA`. A target change on `2ADA` never replaces a speed measured on `2ACD`. A packet without speed preserves the previous measurement. An explicit zero replaces it.

The adapter waits for the platform to confirm indications on `2AD9` before allowing writes. When a characteristic offers both Notify and Indicate, [Core Bluetooth enables notifications only](https://developer.apple.com/documentation/corebluetooth/cbperipheral/setnotifyvalue%28_%3Afor%3A%29). The Apple preview reports **Indications unconfirmed** for that combination and blocks writes.

## Commands and confirmation

Standard FTMS uses Write With Response and Indicate on the control point. The test treadmill reportedly exposes Write Without Response and Indicate. Select the advertised mode before sending. Prefer Write With Response where supported and accept Write Without Response when it is the only advertised write mode and indications are available. Confirm subscription before requesting control. [Bluetooth SIG control-point characteristic test](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=16)

At the Attribute Protocol (ATT) layer, a write with response uses a request and response. A write without response uses a command the peripheral does not acknowledge. A control-point indication is a separate exchange with its own ATT confirmation. The adapter never retries a timed-out write in either mode because the peripheral may have received it. See the write and indication procedures in the [Bluetooth Core GATT specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v7.0/out/en/host/genericattribute-profile-gatt--specification.html).

A response starts with `80`, then the request opcode and result code. `01` is success. The controller matches the response to its pending procedure on the same session. A BLE write result reports transport-level handling. An FTMS response reports the procedure outcome. Fresh treadmill data and machine status provide separate evidence of belt motion. The profile defines distinct error cases for control denied, a procedure already in progress, an unconfigured indication subscription and a procedure timeout. [Bluetooth SIG request-control test](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=52) · [Bluetooth SIG profile error-handling tests](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMP.TS_.p7.pdf#page=77)

### Recorded fixtures

These are the owner's nRF Connect observations from the [project plan](../PROJECT_PLAN.md), written as hex for regression tests.

| Procedure | Request | Recorded indication |
| --- | --- | --- |
| Request control | `00` | `800001` |
| Start or resume | `07` | Pending packet capture |
| Set target speed to 1.92 km/h | `02C000` | Pending packet capture |
| Stop | `0801` | `800801` |

The owner observed Start, target speed and Stop on the device. The indication column lists only the response bytes recorded in the plan.

### Unverified 18-byte Treadmill Data layout

The [second Mac report](hardware-testing.md#phase-36-physical-results) recorded `0x2584` flags and 18 bytes for the last rejected notification. The defined fields account for 15 bytes. Flags and instantaneous speed take two bytes each, distance takes three, energy takes five, heart rate takes one and elapsed time takes two. Bit 13 is reserved. The position and meaning of the remaining three bytes are unknown. See [Bluetooth SIG GATT Specification Supplement §3.258, tables 3.387 and 3.388](https://btprodspecificationrefs.blob.core.windows.net/gatt-specification-supplement/GATT_Specification_Supplement.pdf#page=194).

For exactly `0x2584` and 18 bytes, the preview interprets bytes at offsets 2 and 3 as a little-endian candidate in hundredths of a km/h. It labels that value **Unverified speed**. This layout never updates measured speed, its timestamp or motion evidence. Other lengths with those flags are rejected. Test packets use synthetic field values because the report contained only flags and length.

## Range and telemetry

Store speeds as integer hundredths of a km/h. The six-byte supported speed range fixture `A00024032000` contains three little-endian values, `160`, `804` and `32`. This device's inferred step sequence reaches `800` before the reported upper bound `804`. Keep both values, check the range and increment independently, and allow ordinary speed changes only through `800` until the off-grid endpoint is confirmed. Convert to display units after choosing the protocol value. A malformed range disables Start and speed adjustment. Use the discovered Stop capability independently. [Bluetooth SIG Supported Speed Range layout](https://btprodspecificationrefs.blob.core.windows.net/gatt-specification-supplement/GATT_Specification_Supplement.pdf#page=183)

The Dart speed policy rejects an inverted range or a zero increment. It steps from an already valid target and returns no new target when the requested step would cross a limit. Feed it the integer target, then convert to km/h or MPH for display. The exact conversion is 1 MPH to 1.609344 km/h. [NIST speed conversion factors](https://www.nist.gov/pml/special-publication-811/nist-guide-si-appendix-b-conversion-factors/nist-guide-si-appendix-b9)

The Treadmill Data flags identify which fields are present. The More Data bit determines whether instantaneous speed is included. The decoder checks the byte lengths implied by the flags, including optional fields the remote skips. A fragment without speed returns no reading. The controller will preserve the timestamp of the last valid belt-speed sample. [Bluetooth SIG Treadmill Data layout](https://btprodspecificationrefs.blob.core.windows.net/gatt-specification-supplement/GATT_Specification_Supplement.pdf#page=194) · [Bluetooth SIG treadmill data notification tests](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=20)

The Fitness Machine Status decoder recognizes reset, start or resume, stop, pause, safety-key stop, target speed changes, and loss of control permission. These are reports from the machine. The final state policy depends on which events each device sends and how they align with measured belt movement. [Bluetooth SIG Fitness Machine Service §4.17](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/)
