# Test results

Tested on 16 December 2026 with a Mac and an Apple Watch Series 10.

## Automated tests

`swift test` in `WatchCore`: 10 tests, 0 failures. They cover decoding of text, battery,
heart rate and time, rejection of malformed data, watch detection and the retry delays.

The app builds for macOS and for the iOS Simulator.

## Tests on the real watch (Mac app)

| Step | Result |
| --- | --- |
| Scan | Passed: watch found in 2 to 3 seconds |
| Connect | Passed: ready in about 4 to 5 seconds |
| Read information | Passed: manufacturer `Apple Inc.`, model `Watch7,9` (Series 10) |
| Signal strength | Passed: value keeps updating |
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

- Battery, heart rate and watch time: this watch does not offer them over standard Bluetooth,
  so only their decoding is tested.
- Retrying after an unexpected disconnect: only the retry delays are tested.
- The app on a physical iPhone.
