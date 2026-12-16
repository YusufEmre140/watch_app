# WatchLink

A Mac and iPhone app that connects to a smartwatch over Bluetooth Low Energy, reads
information from it and shows it on screen. Written in Swift with SwiftUI and CoreBluetooth,
with no third-party packages.

## Features

- Finds nearby watches and shows their signal strength
- Connects, reads the watch's information and can refresh it
- Retries a lost connection, and returns to the last watch on the next launch
- Shows a log of every connection step

## Run it

You need Xcode 16 or later, and macOS 14 or iOS 17 or later.

1. Open `WatchLink.xcodeproj`.
2. Choose **My Mac** and press **Run**. For an iPhone, first select your team under
   **Signing & Capabilities** and change the bundle identifier to one of your own.
   The iOS Simulator has no Bluetooth, so it cannot connect to a watch.
3. Allow Bluetooth when asked.
4. Press **Scan for Watches**, then **Connect** next to your watch.

## What a watch shares

The app reads the standard Device Information, Battery, Heart Rate and Current Time services.
Each watch decides which of them to offer. The Apple Watch used for testing shared only its
manufacturer and model. Apple keeps its heart rate and other health data behind HealthKit.

## Project layout

| Path | Contents |
| --- | --- |
| `docs/PLAN.md` | How the connection is established and supported |
| `docs/TESTING.md` | Test results |
| `WatchCore/` | Bluetooth connection, data decoding and unit tests |
| `WatchLink/` | App screens |

Run the unit tests with `cd WatchCore && swift test`.
