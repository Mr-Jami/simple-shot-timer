# Apple Watch companion

Use Apple Watch (watchOS 11+) to control the timer and view results. The iPhone plays the beep, detects shots and saves runs.

## Start and stop

1. On iPhone, allow microphone access, choose a drill and delay, and leave the **Timer** tab open. Keep the phone awake and unlocked.
2. Tap **START** on the watch or use Double Tap. The watch buzz confirms that the iPhone accepted your start request. **The drill begins when the iPhone beeps, not when the watch buzzes.**
3. Tap **STOP** or use Double Tap again. This cancels a countdown or ends an active run.

The watch shows shot count, first shot time, total time and, after two shots, the last split.

After a completed run, scroll below the results for the Double Tap tip. **Got it** dismisses the tip permanently. **Learn how** opens Help without dismissing the tip. Timer controls are disabled while Help is open.

## Lost connection

After three seconds without an update, the watch marks prior results as stale and disables controls. Check the phone before trying again. **Retry Connection** refreshes the display without repeating a command.

## Development

Add `watch.*` translations to all eight files in `assets/i18n/`. The watch bundles them for offline use and follows its own language preferences, falling back to English.

```sh
flutter test test/watch*_test.dart test/i18n_parity_test.dart
```

Dart tests check phone behavior and inspect Swift and Xcode files. They don't run watchOS. On a paired watch, check Double Tap, reconnect, tip dismissal after relaunch and translated Help at larger text sizes. Verify the embedded app and icon in the release archive.
