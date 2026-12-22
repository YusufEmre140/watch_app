# Plan: connecting an app to a smartwatch over Bluetooth

## Goal

An app that finds a nearby smartwatch, connects to it over Bluetooth Low Energy (BLE),
reads information from it and shows that information on screen.

## Technology

| Choice | Reason |
| --- | --- |
| Bluetooth Low Energy | Smartwatches use it for data; it needs little power. |
| CoreBluetooth | Apple's own BLE library, the same on macOS and iOS. |
| SwiftUI | One interface for both Mac and iPhone. |
| Standard GATT services | Not tied to one brand: any watch offering them can be read. |

The app is the BLE **central** (it scans and connects). The watch is the **peripheral**
(it advertises and offers data).

## Establishing the connection

1. **Check Bluetooth.** Wait until the radio is on and the user has given permission.
   Otherwise explain what is wrong.
2. **Scan.** List nearby devices that look like watches.
   A switch shows every named device, for watches with an unusual name.
3. **Connect.** Stop scanning and connect to the chosen watch. Give up after 15 seconds.
4. **Discover.** Ask the watch for its services and their characteristics.
5. **Read.** Read each supported characteristic, and subscribe to those that send updates.

## Supporting the connection

- **Unexpected disconnect:** retry up to 3 times, waiting 1, 2 and then 4 seconds.
- **User disconnect:** do not retry.
- **Bluetooth turned off:** clear the connection and show the reason.
- **Next launch, or coming back to the app:** reconnect to the last watch, unless the user disconnected from it.
- **One watch only:** the first watch connected is remembered, and other watches are ignored
  until the user chooses to use a different one.

## Information retrieved

| Service | Characteristic | Shown as |
| --- | --- | --- |
| Device Information `180A` | `2A29`, `2A24`, `2A25`, `2A26`, `2A27`, `2A28` | Manufacturer, model, serial number, firmware, hardware, software |
| Battery `180F` | `2A19` | Battery level |
| Heart Rate `180D` | `2A37` | Live heart rate |
| Current Time `1805` | `2A2B` | Time on the watch |

A watch only offers some of these. The app shows what it receives and nothing else.

## Health data from an Apple Watch

An Apple Watch does not offer health data as standard Bluetooth services, so a second
connection is needed:

1. A companion app **on the watch** reads the measurements there with HealthKit. It leaves out
   anything the iPhone recorded and copied to the watch.
2. It sends them to the iPhone app with WatchConnectivity, which uses Bluetooth when the two
   are close. Only the watch paired with that iPhone can do this.
3. If the iPhone app is closed, or the watch is out of range, the latest values wait and are
   delivered when it opens or the watch is back. Coming back in range also starts a new request.
4. Updates are automatic:
   - every minute while the watch app is on screen (or every 5 or 15, if chosen)
   - when the iPhone app is opened, and every minute while it stays open; the request wakes
     the watch app if needed
   - every 15 minutes in the background, as a request: watchOS picks the real time to save battery

The ECG recording is averaged from 512 to 128 values per second to keep the message small.

The watch only keeps recent days, so the iPhone stores up to 30 of them in a file that is left out of
backups. Notifications are decided on the iPhone from each message of the watch: once per discharge
for a battery at 20% or less, and once a day for the move goal.

Values from an earlier day are never shown as today's: without new data, the activity and sleep cards
say so.

## Settings

The update frequency and what the watch app shows are chosen on the iPhone and sent together with
the language. System settings such as watch faces or brightness are closed to other apps, so the
Watch tab has a button that opens Apple's Watch app instead.

## Languages

The English texts are the keys, and `Shared/tr.lproj` holds the Turkish ones. The choice is
saved on the iPhone and sent to the watch.

## Testing

- **Automated:** decoding of every value, watch detection and the retry rule.
- **On a real watch:** scan, connect, read, refresh, disconnect, reconnect on launch.
- **On a real iPhone and watch:** health values arrive, also without touching the watch.
