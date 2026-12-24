# How the protocols work

Pulsera uses two ways to talk to the watch:

| | Bluetooth Low Energy (GATT) | WatchConnectivity |
| --- | --- | --- |
| **Works with** | Any watch that offers standard services | An Apple Watch paired with the iPhone |
| **Carries** | Manufacturer, model, battery, heart rate, time | All health data, language and settings |
| **Who implements it** | This app, with CoreBluetooth | Apple; this app decides what to send and when |
| **Data format** | Bytes defined by the Bluetooth standard | JSON defined by this app |

Contents: [BLE layers](#1-the-layers-of-bluetooth-low-energy) ·
[Finding the watch](#2-gap-finding-the-watch-and-connecting) ·
[Reading data](#3-gatt-reading-data) · [Decoding bytes](#4-decoding-the-bytes) ·
[A whole connection](#5-a-whole-connection-step-by-step) · [Lost connections](#6-when-the-connection-is-lost) ·
[WatchConnectivity](#7-watchconnectivity-health-data-from-the-watch) · [Security](#8-security-and-privacy) ·
[Code](#9-where-to-find-it-in-the-code)

## 1. The layers of Bluetooth Low Energy

Bluetooth Low Energy (BLE) is made for small amounts of data and little power. It is built in layers,
and each one uses the layer below it:

```
 Pulsera                 decides what to read and shows it
 ─────────────────────────────────────────────────────────────
 GATT                    organizes data in services and characteristics
 ATT                     reads, writes and notifies single values
 L2CAP                   splits data into packets and joins them again
 Link layer and radio    2.4 GHz, advertising and connections

 GAP                     works alongside: roles, discovery, connecting
```

The app works with **GAP** and **GATT**. iOS and macOS handle everything below, through the
CoreBluetooth framework.

## 2. GAP: finding the watch and connecting

The **Generic Access Profile** defines how devices find each other and which role each one has.

| Role | Device | Task |
| --- | --- | --- |
| **Peripheral** | Watch | Announces itself and waits |
| **Central** | iPhone or Mac | Listens, chooses a device and connects |

**Advertising.** The watch repeatedly sends short packets on three radio channels that are reserved for
this. A packet can hold the device name and the UUIDs of some services.

**Scanning.** The app listens to these packets. It shows a device as a watch if its name contains a
known word, such as "watch" or "Garmin", or if it advertises the Heart Rate service. A watch that is
already connected to the iPhone may not advertise, so the app also asks the system for connected devices.

**Connecting.** The app stops scanning and asks for a connection. The two devices then use the
remaining 37 channels and keep changing between them, which avoids interference from Wi-Fi and others.

For privacy, iOS and macOS do not reveal the hardware address of the watch. They give the app a random
identifier instead, which the app stores to recognize the same watch later.

## 3. GATT: reading data

The **Generic Attribute Profile** defines how the data is organized once the devices are connected. The
watch is the *server*, which holds the data. The app is the *client*, which asks for it.

```
 Example of a watch (GATT server)
 ├── Service 180A  Device Information
 │   ├── Characteristic 2A29  Manufacturer    read
 │   └── Characteristic 2A24  Model           read
 ├── Service 180F  Battery
 │   └── Characteristic 2A19  Battery level   read, notify
 └── Service 180D  Heart Rate
     └── Characteristic 2A37  Heart rate      notify
```

- A **service** is a group of related values.
- A **characteristic** is one value, with properties that say what can be done with it.
- Both are identified by a **UUID**. Standard ones have a short form: `180F` stands for
  `0000180F-0000-1000-8000-00805F9B34FB`.

The app uses two operations:

| Operation | How it works | Used for |
| --- | --- | --- |
| **Read** | The app asks, the watch answers once | Manufacturer, model, battery level |
| **Notify** | The app subscribes once, then the watch sends every new value by itself | Heart rate, battery changes |

Notifying saves power, because nobody has to keep asking.

The app knows these characteristics:

| Service | Characteristic | Value |
| --- | --- | --- |
| `180A` Device Information | `2A29` | Manufacturer |
| | `2A24` | Model |
| | `2A25` | Serial number |
| | `2A26` / `2A27` / `2A28` | Firmware / hardware / software version |
| `180F` Battery | `2A19` | Battery level |
| `180D` Heart Rate | `2A37` | Heart rate |
| `1805` Current Time | `2A2B` | Date and time |

## 4. Decoding the bytes

A characteristic is only a row of bytes. The Bluetooth standard defines what they mean. Numbers with more
than one byte are *little-endian*: the lowest byte comes first.

**Text** (`2A29`, `2A24` and others) is UTF-8:

```
41 70 70 6C 65 20 49 6E 63 2E   →  "Apple Inc."
```

**Battery level** (`2A19`) is one byte from 0 to 100:

```
37   →  55 %
```

**Heart rate** (`2A37`) starts with a byte of flags. Its lowest bit says how long the value is:

```
00 48      flag bit 0 = 0, value in one byte    →   72 bpm
01 2C 01   flag bit 0 = 1, value in two bytes   →  300 bpm   (0x012C)
```

**Current time** (`2A2B`) is a two-byte year, then month, day, hours, minutes and seconds:

```
EA 07  0C  10  17  05  1E   →  2026-12-16 23:05:30   (0x07EA = 2026)
```

Data from outside can be wrong or cut off. The decoder checks the length and the range of every value and
returns nothing instead of crashing or showing a wrong number.

## 5. A whole connection, step by step

```
   Pulsera (central, client)                     Watch (peripheral, server)
            │                                              │
            │ ◄──────────── advertising ────────────────── │   GAP
            │ ───────────── connect ─────────────────────► │
            │ ◄──────────── connected ──────────────────── │
            │                                              │
            │ ───────────── which services? ─────────────► │   GATT
            │ ◄──────────── 180A ───────────────────────── │
            │ ───────────── which characteristics? ──────► │
            │ ◄──────────── 2A29, 2A24 ─────────────────── │
            │ ───────────── read 2A29 ───────────────────► │
            │ ◄──────────── "Apple Inc." ───────────────── │
            │ ───────────── read 2A24 ───────────────────► │
            │ ◄──────────── "Watch7,9" ─────────────────── │
```

This is what happened with the Apple Watch used for testing. It offered only Device Information out of
the four services. The log of the app shows the same steps:

```
Scanning for watches
Found a watch
Connecting
Link established, discovering services
Supported services found: 1
Connected and ready
Manufacturer: Apple Inc.
Model: Watch7,9
```

If the connection is not ready after 15 seconds, the app stops the attempt and tries again.

## 6. When the connection is lost

A radio connection can end at any time, for example when the watch is too far away. The app then tries
again, and waits longer each time to give the watch time to come back:

```
 connected ──lost──► wait 1 s ──► try ──► wait 2 s ──► try ──► wait 4 s ──► try ──► give up
     ▲                             │                    │                    │
     └─────────────────────────────┴──── success ───────┴────────────────────┘
```

- After giving up, it tries again when the user returns to the app.
- If the user pressed **Disconnect**, it does not reconnect by itself.
- If Bluetooth is switched off or not allowed, the app says so.

## 7. WatchConnectivity: health data from the watch

An Apple Watch does not offer health data as GATT services. A program **on the watch** has to read it, so
Pulsera has an app there too. The two apps talk through WatchConnectivity, Apple's channel between a
paired iPhone and Apple Watch. The system chooses Bluetooth or Wi-Fi for it; the apps do not see which.

```
 Sensors ──► HealthKit ──► Pulsera on the watch ──JSON──► Pulsera on the iPhone
            (on the watch)         ▲                              │
                                   └── request, language, settings ┘
```

Two kinds of transfer are used, because each covers what the other cannot do:

| Transfer | Behavior | Used for |
| --- | --- | --- |
| **Message** (`sendMessageData`) | Arrives at once, but only if the other device can be reached now | New values while the devices are together |
| **Application context** (`updateApplicationContext`) | Waits until it can be delivered; a newer one replaces the older one | The latest values if the iPhone is away, and requests to the watch |

**From the iPhone to the watch.** The app sends a context with the time of the request, the language and
the settings. If the watch app is not running, watchOS starts it in the background to receive this.

**From the watch to the iPhone.** The watch app reads HealthKit and sends one JSON document. Shortened, with
sample values:

```json
{
  "date": 819763200,
  "measured": 819763200,
  "appVersion": "1.4",
  "batteryLevel": 83,
  "isCharging": false,
  "summary": {
    "steps": 7384,
    "heartRate": { "value": 72, "date": 819762960 },
    "move": { "value": 412, "goal": 500 }
  }
}
```

- Times are seconds since 1 January 2001, the usual form in Swift.
- Values that the watch has not measured are left out.
- `date` is when the message was sent and `measured` when the health data was read. They differ when
  the watch is locked, for example on its charger: only the battery is new then.
- A message older than the one already shown is ignored.

**When values are sent:**

| Situation | How often |
| --- | --- |
| One of the apps is on screen | Every minute, or every 5 or 15 minutes if chosen |
| The battery level changes while the watch app is open | Within 15 seconds |
| Both apps are closed | About every 15 to 60 minutes; watchOS decides the exact time |

## 8. Security and privacy

- **Permission:** iOS asks the user before an app may use Bluetooth, and watchOS before an app may read
  health data.
- **One watch:** the app stores the identifier of the first watch it connects to and ignores all others.
- **Paired devices only:** WatchConnectivity works only between an iPhone and the Apple Watch paired with it.
- **Local data:** health data goes from the watch to the iPhone and nowhere else. The stored history is
  left out of backups.
- **Log:** it never contains the name of the watch or its serial number.

## 9. Where to find it in the code

| Topic | File |
| --- | --- |
| Scanning, connecting, reading | [WatchManager.swift](../WatchCore/Sources/WatchCore/WatchManager.swift) |
| UUIDs and decoding | [GATT.swift](../WatchCore/Sources/WatchCore/GATT.swift) |
| Watch detection, waiting times | [ConnectionRules.swift](../WatchCore/Sources/WatchCore/ConnectionRules.swift) |
| Reading HealthKit on the watch | [HealthStore.swift](../WatchLinkWatch/HealthStore.swift) |
| Sending from the watch | [WatchModel.swift](../WatchLinkWatch/WatchModel.swift) |
| Receiving on the iPhone | [WatchReceiver.swift](../WatchLink/WatchReceiver.swift) |
| The JSON document | [WatchSnapshot.swift](../Shared/WatchSnapshot.swift) |
| Tests of the examples above | [WatchCoreTests.swift](../WatchCore/Tests/WatchCoreTests/WatchCoreTests.swift) |
