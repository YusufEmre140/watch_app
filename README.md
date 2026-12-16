# Pulsera

<img src="WatchLink/Assets.xcassets/AppIcon.appiconset/mac-256.png" width="128" alt="Pulsera app icon">

An iPhone app that connects to a smartwatch over Bluetooth and shows its information, with a
companion app for Apple Watch that sends health measurements straight from the watch.
Written in Swift with SwiftUI and Apple's own frameworks, with no third-party packages.

*Pulsera* is Spanish for bracelet, and starts with the pulse it shows. The Xcode project and
its folders keep the working name WatchLink.

<img src="docs/screenshots/health.png" width="260" alt="Health tab in Turkish: activity rings and heart rate"> <img src="docs/screenshots/sleep.png" width="260" alt="Health tab in Turkish: sleep and heart rate while asleep">

*Sample data, not real measurements.*

## Features

**Watch tab** (iPhone and Mac)

- Finds nearby watches, connects over Bluetooth Low Energy and reads what they share
- Belongs to one watch: the first one connected, until you choose a different one
- Retries a lost connection, returns to the watch on the next launch and logs every step
- On the iPhone: settings for the watch app, such as how often it updates

**Health tab** (iPhone with an Apple Watch)

- Battery, activity rings, steps, distance, heart rate, sleep, blood oxygen, workouts and more
- Heart rate during the last sleep, as a chart of hourly averages with the lowest and highest values
- Sound level around you through the day, in decibels
- The last recording made with the watch's ECG app, drawn on ECG paper
- New values arrive by themselves: every minute while the iPhone or the watch app is open, and
  in the background when watchOS allows it
- Values the watch has not measured are left out, and appear once it measures them
- Measurements are read on the watch. The iPhone's own health records are never read,
  and nothing leaves your devices

**Music tab** (iPhone)

- Shows and controls the song playing in Apple Music on the iPhone
- Apple gives apps no access to songs from other music apps. The watch app has a second page,
  Apple's own Now Playing view, which controls whatever is playing

**Turkish and English**

- The globe button switches the language inside the app, and the watch follows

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
| `Shared/` | The data the watch sends to the iPhone, the language setting and translations |

Run the unit tests with `cd WatchCore && swift test`.
