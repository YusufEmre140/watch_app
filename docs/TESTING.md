# Test results

Tested on 16, 17 and 22 December 2026 with a Mac, an iPhone 16 Pro Max and an Apple Watch Series 10.

## Automated tests

`swift test` in `WatchCore`: 26 tests, 0 failures. They cover decoding of every value,
rejection of malformed data, watch detection, the retry delays, remembering one watch, leaving
out data from other devices, hourly ranges, sleep time, shortening an ECG recording and
translatable messages. All 193 texts have a Turkish translation.

The app builds for macOS, iOS and watchOS.

## Health data on the real iPhone and watch

| Step | Result |
| --- | --- |
| Install on iPhone and watch | Passed |
| Values arrive from the watch | Passed: battery, rings, steps, distance, flights and heart data |
| History of the last 7 days | Passed: 5 days of steps, 3 nights of sleep and 3 days of resting heart rate arrived |
| Storing the history on the iPhone | Passed: 7 days stored, 1 of them with a bedtime |
| Notifications on the iPhone | Passed with sample values: low battery and move goal both appeared |
| Changing the language on the iPhone | Passed: the watch app saved the same language |
| Version 1.4 on both devices | Passed: the iPhone received values from version 1.4 of the watch app |
| Values requested by the iPhone app | Passed: the watch answered in about half a second |
| The same with the watch app stopped | Passed: new values arrived after about 34 seconds |
| The same right after installing, before the watch app was opened once | No answer within 25 seconds; it works after opening it once |
| Watch tab on the iPhone | Passed: connected and read the manufacturer and model |
| Connection lost by moving the watch out of range | Passed: the app reconnected by itself when the watch came back |
| Move calories just after midnight | Fixed: an old 0 stayed on screen, so values are now requested every minute instead of every 5 |

The Music tab crashed on the iPhone whenever the song changed. Crash reports showed that comparing
two Apple Music items was the cause, so the app now keeps its own copy of the song's details.
After the fix, the app stayed open on the iPhone while songs were changed.

The audio output button first showed the iPhone while the music played on a Mac, because it read the
app's own output. It now shares the output of the Music app: on the iPhone it reported AirPlay, and
its list showed the Mac as selected. A Bluetooth speaker appeared with its name. For some AirPlay
outputs the system gives no name; the button then says "AirPlay device".

The layout was also checked in the iPhone Simulator with sample data, including the sound and
ECG charts and switching between Turkish and English.

## Bluetooth on the real watch (Mac app)

These were run before the app was limited to one watch.
After the redesign, connecting, disconnecting and connecting to the paired watch with one press
were checked again and passed.

| Step | Result |
| --- | --- |
| Scan | Passed: watch found in 2 to 3 seconds |
| Connect | Passed: ready in about 4 to 5 seconds |
| Read information | Passed: manufacturer `Apple Inc.`, model `Watch7,9` (Series 10) |
| Refresh | Passed: values read again |
| Disconnect | Passed: returns to the scan screen and does not reconnect |
| Scan and connect again | Passed |
| Restart the app | Passed: returned to the watch in about 1.5 seconds |

Log of one connection:

```
23:04:12 Scanning for watches
23:04:15 Found a watch
23:04:33 Connecting
23:04:37 Link established, discovering services
23:04:37 Found 1 supported service(s)
23:04:37 Connected and ready
23:04:37 Manufacturer: Apple Inc.
23:04:37 Model: Watch7,9
```

## Not tested on hardware

- Battery, heart rate and time over standard Bluetooth services: this watch does not offer
  them that way, so only their decoding is tested.
- Choosing a different watch.
- ECG, sound level, time in daylight, walking heart rate, wrist temperature, cardio fitness and
  workouts: the test watch gave the app no such records, so the app leaves them out. They have only
  been checked with sample data.
- The look of the sleep and history charts with real data: only checked in the Simulator with sample data.
- The charging symbol has only been checked with sample data, not with the watch on its charger.
- A real night without the watch: the sleep card should then say "No sleep data". Only checked in the
  Simulator.
- Battery changes sent within 15 seconds while the watch app is open: installed, but not observed.
- Values arriving as soon as the watch comes back in range: installed, but not observed.
- Notifications while the iPhone app is closed: only seen with the app open.
- The sleep schedule with real data: it needs two recorded nights, and only one was available.
- A day on which the watch sends nothing: that the activity and sleep cards then say so.
- Reconnecting over Bluetooth when returning to the app after it had given up.
- How often watchOS runs the background updates while both apps are closed.
