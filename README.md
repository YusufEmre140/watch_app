# Pulsera

<img src="WatchLink/Assets.xcassets/AppIcon.appiconset/mac-256.png" width="128" alt="Pulsera app icon">

An iPhone app that connects to a smartwatch over Bluetooth and shows its information, with a
companion app for Apple Watch that sends health measurements straight from the watch.
Written in Swift with SwiftUI and Apple's own frameworks, with no third-party packages.

*Pulsera* is Spanish for bracelet, and starts with the pulse it shows. The Xcode project and
its folders keep the working name WatchLink.

## Features

**Watch tab** (iPhone and Mac)

- Finds nearby watches, connects over Bluetooth Low Energy and reads what they share
- Belongs to one watch: the first one connected, until you choose a different one
- Retries a lost connection, returns to the watch on the next launch and logs every step

**Health tab** (iPhone with an Apple Watch)

- Battery, activity rings, steps, distance, heart rate, sleep, blood oxygen, workouts and more
- Live heart rate, which stops after 10 minutes to protect the watch's battery
- Measurements are read on the watch. The iPhone's own health records are never read,
  and nothing leaves your devices

## Run it

You need Xcode 16 or later, and iOS 17, watchOS 10 or macOS 14 or later.

1. Open `WatchLink.xcodeproj`.
2. In the project's build settings, change `WATCHLINK_ID` from `com.example.watchlink` to an
   identifier of your own. Select your team for both targets under **Signing & Capabilities**.
3. Turn on Developer Mode on the iPhone and the watch, and pair both with Xcode.
4. Run the `WatchLink` scheme on the iPhone and the `WatchLinkWatch` scheme on the watch.
5. Allow access to health data on the watch. The Health tab then fills in.

To try only the Bluetooth part, run `WatchLink` on **My Mac**; no changes are needed.
The Simulator has no Bluetooth. To see the Health tab there with sample data, launch the app
with the arguments `-demo YES`.

With a free Apple account, an installed app works for 7 days and then has to be installed again.

## Project layout

| Path | Contents |
| --- | --- |
| `docs/PLAN.md` | How the connections are established and supported |
| `docs/TESTING.md` | Test results |
| `WatchCore/` | Bluetooth connection, data decoding, calculations and unit tests |
| `WatchLink/` | iPhone and Mac app |
| `WatchLinkWatch/` | Apple Watch app |
| `docs/icon/` | The script that draws the app icon |
| `Shared/` | The data the watch sends to the iPhone |

Run the unit tests with `cd WatchCore && swift test`.
