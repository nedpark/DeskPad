# Local verification

The project file is `Yonder.xcodeproj`, the app scheme is `Yonder`, the test target is `YonderTests` and the built app is `Yonder.app`. The test sources sit in the repository-root `YonderTests` folder, outside the app's source group.

You need Xcode 27.3 or later. The app requires iOS or iPadOS 27.3 or later, so build and run the tests with the iOS 27.3 simulator runtime. To find an iPad simulator's ID:

```sh
xcrun simctl list devices available
```

## Unit tests

```sh
xcodebuild test -project Yonder.xcodeproj -scheme Yonder \
  -destination 'platform=iOS Simulator,id=<IPAD_SIMULATOR_UDID>' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

The suite covers remote input, rendering of large desktops, hardware modifier keys, high-performance playback and audio, and the Korean IME, through public text-input operations and the key events they send. Real iPad keyboard and trackpad behavior, and a real Mac Screen Sharing session, still need checking on a device.

## Release build

```sh
xcodebuild build -project Yonder.xcodeproj -scheme Yonder \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO
```

An unsigned device build can't be installed and can't be uploaded to TestFlight.

## Standalone harnesses

The harnesses under `Tests/` exercise the protocol, session recovery, media and storage code outside Xcode. Each one runs from its own `run.sh` or the command in its README.

## Debug logging

Debug builds log a VNC session's connection state and protocol sizes under the app's bundle ID as the subsystem, in the `ControlDiagnostics` category. That is `com.shayonpal.yonder.dev` for a local build. The logs never contain key values, pointer positions, credentials, clipboard contents, host names or server-provided text.

To test how the experimental high-performance mode copes with lost video, launch a Debug build with both arguments, for example `--deskpad-hp-drop-after=5 --deskpad-hp-drop-for=2`. The first says when the loss starts and the second how long it lasts; each takes a number of seconds from 0 to 60, and one argument on its own does nothing. Its diagnostics appear under the same subsystem in the `HPDebugMediaLoss` category.

## Simulator acceptance with saved credentials

The unsigned test command above is fine for the isolated test suite, but it doesn't show that the installed app can read its saved Keychain credentials. An unsigned simulator app once failed Keychain access with OSStatus `-34018`. Rebuilding with ad-hoc signing fixed that and let a saved connection connect.

For a live check, build and install the signed simulator product:

```sh
xcodebuild build -project Yonder.xcodeproj -scheme Yonder \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/LiveSimulator \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-
xcrun simctl install <IPAD_SIMULATOR_UDID> \
  build/LiveSimulator/Build/Products/Debug-iphonesimulator/Yonder.app
xcrun simctl launch <IPAD_SIMULATOR_UDID> com.shayonpal.yonder.dev
```

Ad-hoc signing for the simulator doesn't produce a build you can install on a device.
