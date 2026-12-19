# Saved connections and passwords

**Checks that saved connections and passwords survive migrations, failures and renames without touching your real Keychain.**

Run from any folder on macOS with the Xcode command-line tools installed:

```sh
Tests/Storage/run.sh
```

The script compiles the real `Yonder/Connections/ConnectionStore.swift` with Foundation, Observation and Security, treats compiler warnings as errors, and runs twenty-one isolated scenarios. It uses temporary JSON files, private UserDefaults suites and an injected credential store, so it never reads or changes real Keychain items.

| Area | Scenarios |
| --- | --- |
| Older data | Migration from legacy JSON and AppStorage, merging into existing metadata without replacing newer credentials, importing from two sources at once |
| Passwords | None written to the new JSON, deleted with their connection |
| Failures | Failed credential and metadata writes, retry after a partial migration or cleanup, rollback of saves and deletes, reporting a rollback error |
| Damaged files | Protection against a corrupt connections file |
| Input | Port number boundaries |
| Keychain rename | Finding passwords and server pins saved under the old Keychain service names and moving them, surviving an interrupted move, never bringing back a removed password, never replacing a saved pin |
| File rename | Moving `deskpad-connections.json` to `yonder-remote-connections.json`: on its own, alongside the older `connections.json`, when the old file can't be read, and when the move fails and the next launch tries again |

The legacy migration and two-source import tests were seen failing before those features were written. The other scenarios exercise failure handling and existing validation.

This harness doesn't cover iOS Keychain entitlements, how the device handles Keychain accessibility, or how SwiftUI shows errors. Build the iOS app and check those on a device. It needs no Xcode project changes.
