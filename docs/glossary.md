# Treadmill remote glossary

## Bluetooth basics

| Term | Meaning in this app |
| --- | --- |
| **BLE** or **Bluetooth LE** | **Bluetooth Low Energy**. The wireless technology the phone or computer uses to connect to the treadmill. |
| **FTMS** | **Fitness Machine Service**. A Bluetooth standard that defines how fitness machines share workout data and expose controls. A treadmill can support some features and omit others. |
| **GATT** | **Generic Attribute Profile**. The Bluetooth rules for grouping data into services and characteristics and exchanging that data. |
| **Service** | A group of related functions on a device. FTMS is the service the app looks for. |
| **Characteristic** | One item within a service. For example, the app reads the supported speed range and subscribes to Treadmill Data. Each is a separate characteristic. |
| **UUID** | **Universally Unique Identifier**. A code that identifies a service or characteristic type. `1826` is the short form for FTMS and `2ACD` means Treadmill Data. Many treadmills share these codes. |

## Finding and connecting to a treadmill

| Term | Meaning in this app |
| --- | --- |
| **Central** | The phone or computer that scans for nearby devices and initiates the connection. |
| **Peripheral** | The treadmill that advertises its presence and accepts a connection. |
| **Advertisement** | A short broadcast a scan can pick up before connecting. It may include a device name and a partial list of services. |
| **Service discovery** | The check after connecting that reveals which services and characteristics the treadmill actually offers. |
| **Session** | The time between connecting and disconnecting. Reconnecting starts a new session with fresh packet counters. |
| **Subscription** | A request to receive updates from a characteristic as they arrive. An active subscription can still have a packet count of zero. |

## Reading diagnostics

| Term | Meaning in this app |
| --- | --- |
| **Telemetry** | Data the treadmill sends, such as speed readings and changes in machine status. |
| **Packet** | One update received from a characteristic. The received count includes invalid and unverified packets. |
| **Invalid packet** | An update the app could not decode. For example, a Treadmill Data packet with only one byte is too short to contain its flags. |
| **Unverified packet** | An update that matches a layout seen in testing, but whose speed field still needs confirmation. |
| **Flags** | Individual bits that describe supported features or tell the app which fields a packet contains. The prefix `0x` means the number is written in hexadecimal. |
| **Measured speed** | The latest belt speed the app decoded from a recognized Treadmill Data field. Check the sample time to see how old it is. |
| **Target speed** | The speed requested by a controller or reported as the machine's setting. The belt may still be accelerating or slowing down. |
| **Unverified speed** | A possible speed value from the [18-byte packet observed on Mac and iPhone](ftms-protocol.md#unverified-18-byte-treadmill-data-layout). Its meaning is uncertain, even when it reads zero. |
| **Increment** | The size of one speed adjustment. With a minimum of 1.60 km/h and an increment of 0.32 km/h, the next step is 1.92 km/h. |
| **Highest whole step** | The largest speed reachable in whole increments from the minimum without exceeding the maximum. On the tested treadmill, that is 8.00 km/h with a reported maximum of 8.04 km/h. |

For example, the [iPhone report](hardware-testing.md#iphone-treadmill-data-report) showed **79 received, 0 invalid, 79 unverified**. All 79 packets matched the observed layout. The app counted each once and kept the possible speed separate from measured speed.

## Updates and commands

| Term | Meaning in this app |
| --- | --- |
| **ATT** | **Attribute Protocol**. The Bluetooth protocol that carries GATT reads, writes and updates. |
| **Notification** | An update that requires no ATT acknowledgment. The app receives Treadmill Data this way. |
| **Indication** | An update that the receiving Bluetooth stack acknowledges. FTMS uses indications to deliver command results. |
| **Control point** | The FTMS characteristic (`2AD9`) used to send commands and receive their results. The read-only preview subscribes to replies without sending commands. |
| **Indications confirmed** | The platform confirmed the subscription to control point replies. The treadmill still needs to grant control before a controller can change speed. |
| **Write with response / without response** | With a response, the treadmill replies at the ATT layer to report the write outcome. Without a response, it skips that reply. Either mode can still receive a separate FTMS command result. |
| **Opcode** | **Operation code**. A number identifying a command, such as Request Control, in an FTMS message. |
| **Result code** | The treadmill's reported outcome for a command. A successful Stop reply alone cannot confirm that the belt has stopped moving. |

See the [FTMS protocol guide](ftms-protocol.md) for the characteristic list and examples. The Bluetooth SIG publishes the [GATT specification](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core_v7.0/out/en/host/genericattribute-profile-gatt--specification.html) and the [Fitness Machine Service specification](https://www.bluetooth.com/specifications/specs/fitness-machine-service-1-0-1/).
