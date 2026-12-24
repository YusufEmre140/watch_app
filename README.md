<img src="WatchLink/Assets.xcassets/AppIcon.appiconset/mac-256.png" width="110" alt="Pulsera app icon">

# Pulsera

An iPhone app that connects to a smartwatch over Bluetooth, retrieves its information and shows it
on screen. It includes a companion app for Apple Watch, which reads health measurements on the watch
and sends them to the iPhone.

<img src="docs/screenshots/health.png" width="250" alt="Health screen: activity rings and heart rate"> <img src="docs/screenshots/history.png" width="250" alt="Health screen: sleep schedule and steps of the last 30 days">

*The app is in Turkish and English. The screenshots show sample data.*

## How it works

<img src="docs/connections.svg" width="760" alt="The watch sends its standard Bluetooth data over Bluetooth Low Energy, and the health data from the Pulsera watch app over WatchConnectivity, to Pulsera on the iPhone">

There are two connections, because an Apple Watch does not offer its health data over standard
Bluetooth services:

1. **Bluetooth Low Energy** works with any watch that offers standard services. The app scans,
   connects and reads them directly.
2. **WatchConnectivity** carries the health data of an Apple Watch from the watch app to the
   iPhone app.

## Protocols

| Protocol | Used for |
| --- | --- |
| **Bluetooth Low Energy (BLE)** | The wireless link. The app is the *central*, the watch is the *peripheral*. |
| **GAP** (Generic Access Profile) | Finding the watch by its advertisements and connecting to it |
| **GATT** (Generic Attribute Profile) | Reading values from the watch and subscribing to changes |
| **WatchConnectivity** | Apple's channel between a paired iPhone and Apple Watch, over Bluetooth or Wi-Fi. Messages are encoded as JSON. |

[docs/PROTOCOLS.md](docs/PROTOCOLS.md) explains step by step how they work.

GATT services the app reads, if the watch offers them:

| Service | UUID | Information |
| --- | --- | --- |
| Device Information | `180A` | Manufacturer, model, serial number, firmware, hardware and software version |
| Battery | `180F` | Battery level |
| Heart Rate | `180D` | Live heart rate |
| Current Time | `1805` | Time on the watch |

## Technologies

| Technology | Used for |
| --- | --- |
| Swift, SwiftUI | All apps and their screens |
| CoreBluetooth | BLE scanning, connection and GATT |
| WatchConnectivity | Data transfer between the watch app and the iPhone app |
| HealthKit | Reading the measurements on the watch |
| Swift Charts | Heart rate, sleep and history charts |
| MediaPlayer, AVKit | Showing and controlling the song in Apple Music, and choosing the audio output |
| UserNotifications | Low battery and move goal notifications |
| XCTest | Unit tests |

No third-party libraries are used.

## Connection

**Establishing it:** check Bluetooth and permission → scan → connect (15-second limit) → discover
services → read values and subscribe to changes.

**Supporting it:**

- A lost connection is retried up to 3 times, after 1, 2 and 4 seconds.
- The app returns to the last watch when it is opened or brought back to the screen.
- It belongs to one watch and ignores all others until the user chooses a different one.
- Health values are updated every minute while the app is open, or every 5 or 15 minutes if chosen.
  In the background, watchOS decides when an update runs.

## Information retrieved

- **Watch:** manufacturer, model, battery level and charging
- **Activity:** rings, steps, distance and floors
- **Heart:** heart rate through the day, resting heart rate and variability
- **Sleep:** duration, stages, time awake and heart rate while asleep
- **Body:** blood oxygen and breathing rate
- **History:** steps, sleep and resting heart rate of up to 30 days, bedtimes and wake-up times
- **If the watch has recorded them:** ECG, sound level, daylight, workouts and more

If switched on, the app sends a notification when the watch battery is low or the move goal is reached.

## Test results

Tested with an iPhone 16 Pro Max, an Apple Watch Series 10 and a Mac.

| Test | Result |
| --- | --- |
| 26 unit tests (decoding, calculations, retry and alert rules) | Passed |
| Finding the watch | Passed, in 2 to 3 seconds |
| Connecting and reading manufacturer and model | Passed, in 4 to 5 seconds |
| Disconnecting, and reconnecting when the app is reopened | Passed |
| Losing the connection by moving the watch out of range | Passed, reconnected by itself |
| Receiving health data from the watch | Passed, about half a second after a request |

This Apple Watch offers only Device Information over standard Bluetooth, so reading the battery,
heart rate and time services was tested with sample bytes. All results and what was not tested are in
[docs/TESTING.md](docs/TESTING.md).

## Running the app

Requires Xcode 16 or later, and iOS 17, watchOS 10 or macOS 14 or later.

- **Bluetooth connection only:** open `WatchLink.xcodeproj`, choose **My Mac** and press **Run**.
- **iPhone and Apple Watch:** set `WATCHLINK_ID` in the build settings to an identifier of your own,
  select your team for both targets, then run `WatchLink` on the iPhone and `WatchLinkWatch` on the
  watch. Both need Developer Mode.
- **Unit tests:** `cd WatchCore && swift test`

## Project structure

| Folder | Contents |
| --- | --- |
| `WatchCore/` | Bluetooth connection, decoding, calculations and unit tests |
| `WatchLink/` | iPhone and Mac app |
| `WatchLinkWatch/` | Apple Watch app |
| `Shared/` | Code used by both apps, and translations |
| `docs/` | [Connection plan](docs/PLAN.md), [protocols](docs/PROTOCOLS.md) and [test results](docs/TESTING.md) |

WatchLink is the working name of the project.
