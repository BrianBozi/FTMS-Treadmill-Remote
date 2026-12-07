# FTMS protocol

The app acts as a Bluetooth LE central and as an FTMS collector. Read the Bluetooth SIG [Fitness Machine Service 1.0.1](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/) and [Fitness Machine Profile 1.0.1](https://www.bluetooth.com/specifications/specs/fitness-machine-profile-1-0-1/) under the adopted specifications. The table below names the subset used for treadmill control. [Bluetooth SIG Assigned Numbers](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html)

| UUID | Purpose |
| --- | --- |
| `1826` | Discover the Fitness Machine Service. |
| `2ACC` | Read Fitness Machine Feature and Target Setting Feature bitfields. |
| `2ACD` | Subscribe to Treadmill Data for measured belt speed when present. |
| `2AD4` | Read the supported speed range before enabling Start or speed adjustment. |
| `2AD9` | Send control procedures and receive response indications. |
| `2ADA` | Subscribe to Fitness Machine Status for reported state changes. |

## Commands and confirmation

Standard FTMS uses Write With Response and Indicate on the control point. The test treadmill reportedly exposes Write Without Response and Indicate. Select the advertised mode before sending. Prefer Write With Response where supported and accept Write Without Response when it is the only advertised write mode and indications are available. Confirm subscription before requesting control. [Bluetooth SIG control-point characteristic test](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=16)

At the Attribute Protocol (ATT) layer, a write with response uses a request and response. A write without response uses a command the peripheral does not acknowledge. A control-point indication is a separate exchange with its own ATT confirmation. See the write and indication procedures in the [Bluetooth Core GATT specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v7.0/out/en/host/genericattribute-profile-gatt--specification.html).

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

## Range and telemetry

Store speeds as integer hundredths of a km/h. The six-byte supported speed range fixture `A00024032000` contains three little-endian values, `160`, `804` and `32`. This device's inferred step sequence reaches `800` before the reported upper bound `804`. Keep both values, check the range and increment independently, and allow ordinary speed changes only through `800` until the off-grid endpoint is confirmed. Convert to display units after choosing the protocol value. A malformed range disables Start and speed adjustment. Use the discovered Stop capability independently. [Bluetooth SIG GATT Supplement](https://www.bluetooth.com/specifications/gss/)

The Treadmill Data flags identify which fields are present. The More Data bit determines whether instantaneous speed is included in that packet. Handle partial records and truncated fields without treating a missing speed as zero. Ignore unsupported measurements and preserve the timestamp of the last valid belt-speed sample. [Bluetooth SIG treadmill data notification tests](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.TS_.p6.pdf#page=20)

Fitness Machine Status can report start, stop or pause, a safety-key stop, or a change to the speed target. The final state policy depends on whether this device issues each event and how it aligns with measured belt movement. [Bluetooth SIG implementation conformance statement](https://files.bluetooth.com/wp-content/uploads/dlm_uploads/2024/10/FTMS.ICS.p5.pdf#page=7)
