# Local verification

Yonder Remote is built from the upstream project's Xcode files, so the project file (`DeskPad.xcodeproj`), the app scheme (`DeskPad`), the test target (`DeskPadTests`) and the built app (`DeskPad.app`) keep that name. The commands below use them as they are. The test sources sit in the repository-root `DeskPadTests` folder, outside the app's source group.

The app requires iOS or iPadOS 27.3 or later, so build and run the tests with the iOS 27.3 simulator runtime. To find an iPad simulator's ID:

```sh
xcrun simctl list devices available
```

## Unit tests

```sh
xcodebuild test -project DeskPad.xcodeproj -scheme DeskPad \
  -destination 'platform=iOS Simulator,id=<IPAD_SIMULATOR_UDID>' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
```

The suite covers remote input, large-desktop rendering, hardware modifier routing, high-performance playback and audio, and the Korean IME through public text-input operations and emitted key events. Real iPad keyboard and trackpad behavior, and a real Mac Screen Sharing session, still need checks on a device.

## Release build

```sh
xcodebuild build -project DeskPad.xcodeproj -scheme DeskPad \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO
```

An unsigned device build is not an installable signed IPA or a TestFlight upload.

## Standalone harnesses

The harnesses under `Tests/` exercise the protocol, session recovery and storage layers outside Xcode. Run each one as its own `run.sh` or README describes.

## Debug logging

Debug builds log a VNC session's connection state and protocol sizes under the app's bundle ID as the subsystem, in the `ControlDiagnostics` category. That is `com.shayonpal.yonder.dev` for a local build. The logs never contain key values, pointer positions, credentials, clipboard contents, host names or server-provided text.

To test how the experimental high-performance mode copes with lost video, launch a Debug build with both arguments, for example `--deskpad-hp-drop-after=5 --deskpad-hp-drop-for=2`. The first says when the loss starts and the second how long it lasts; each takes a number of seconds from 0 to 60, and one argument on its own does nothing. Its diagnostics appear under the same subsystem in the `HPDebugMediaLoss` category.

## Simulator acceptance with saved credentials

The unsigned simulator test command above suits the isolated test suite, but it doesn't show that the installed app can read its saved Keychain credentials. An unsigned simulator app once failed Keychain access with OSStatus `-34018`. Rebuilding with ad-hoc signing fixed that and let a saved connection connect.

For a live check, build and install the signed simulator product:

```sh
xcodebuild build -project DeskPad.xcodeproj -scheme DeskPad \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/LiveSimulator \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=-
xcrun simctl install <IPAD_SIMULATOR_UDID> \
  build/LiveSimulator/Build/Products/Debug-iphonesimulator/DeskPad.app
xcrun simctl launch <IPAD_SIMULATOR_UDID> com.shayonpal.yonder.dev
```

Ad-hoc simulator signing does not produce a signed device distribution package.
