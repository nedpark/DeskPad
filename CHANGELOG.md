# Changelog

Changes in Yonder Remote, Shayon's fork of upstream. Upstream changes merged in are noted by their upstream commit. This file belongs to the fork only.

## 2026-12-19

- App version set to 0.2, build 2, for the second GitHub release and its matching TestFlight build (fork only)
- The macOS session harness (`Tests/Session/run.py`) builds and passes all 30 cases again. `VNCSession.swift` no longer imports UIKit: its background grace period now runs behind a small injected seam the app backs with UIKit. The runner collects its sources the way the app does, so new dependencies can't break it again. A deadline the app sets itself — first frame, a Raw or ZRLE payload, a response read or send — now ends the session in the failed state instead of starting a reconnect, and the harness documents that losing the server mid-session reconnects automatically (fork only)
- The README is rewritten: a screenshot of a real session on an iPad, a copy-paste Quick Start, feature tables and an author badge. Every harness README under `Tests/` now opens with what it checks and how to run it, and outdated facts are fixed. `docs/TESTING.md` names Xcode 27.3, and the Playback and Pipeline harnesses typecheck for iOS 27.3. The public docs had a plain-English pass, and a finished hand-off note in `Tests/HPLifecycle/` is gone (fork only)
- Saved passwords and trusted High Performance servers from builds before the Keychain rename work again. The first time the app reads one under its old Keychain name, it moves it to the new one. If the old copy can't be deleted, the app tries again on the next read, and deleting a connection removes the old copy before the current one. Without this, a connection saved by an earlier build had no password, and High Performance mode refused to sign in with "High Performance experiment authentication isn't supported." (fork only)
- High Performance sign-in now says what is missing: the Mac user name, the password, or the Mac's support for High Performance sign-in, with the sign-in types the Mac offered (fork only)
- In High Performance mode the app now introduces itself to the Mac as "Yonder 1.1", using the fork's own name where it used upstream's. The virtual-display request defaults to the name "Yonder Virtual Display". The app does not send that request, so the name reaches no Mac (fork only)
- The Xcode project, both targets, the scheme and the source folders take the Yonder name: `Yonder.xcodeproj`, the `Yonder` scheme, `YonderTests`, the `Yonder/` and `YonderTests/` folders, and the built `Yonder.app`. The GitHub repo moves to `shayonpal/yonder-remote`, and the old address still redirects. The test harnesses under `Tests/` use the new paths (fork only)
- Yonder's name replaces DeskPad's on the connections screen, in its alerts and messages, and in the code names behind them. Saved connections now live in `yonder-remote-connections.json`. The first launch of this build moves an existing `deskpad-connections.json` to the new name and keeps every connection. If that file can't be read or moved, it is left alone and the app shows the usual error for a damaged file (fork only)
- The app stores saved passwords under `com.shayonpal.yonder.credentials` and trusted high-performance servers under `com.shayonpal.yonder.hp-server-pins`, instead of upstream's names. Debug logs use the app's bundle ID as their subsystem (fork only)
- Upstream's template model, its two "Created by" headers and its five QA notes in `docs/` are gone. `docs/` now holds only `TESTING.md`, and the README no longer links to the removed notes (fork only)
- `LICENSE` now names me as the only copyright holder
- `docs/TESTING.md` now describes the fork's own setup: the iOS 27.3 simulator runtime, how to find a simulator ID, and the debug launch arguments for testing lost high-performance video. Upstream's temporary deployment-target workaround is gone
- Removed the empty app icon set. Yonder Remote keeps the same light and dark icons from Icon Composer.
- The README now shows the light or dark Yonder Remote icon to match your GitHub theme.
- Centred the pair of windows in both the light and dark app icons.
- Yonder Remote now shows two overlapping windows and a sunset on the Home Screen. The dark icon uses brighter window frames against a navy background.
- The app shows as Yonder on the home screen. Its full name, Yonder Remote, stays on TestFlight and the App Store (fork only)
- The README and docs now call the app Yonder Remote, its name on TestFlight and App Store Connect, since DeskPad was taken there. The repo keeps its name and URL for now. `docs/TESTING.md` launches the simulator build under the fork's Debug bundle ID, `com.shayonpal.yonder.dev`
- The app is now signed with my own Apple developer team, ready for TestFlight. It's listed in App Store Connect as Yonder Remote, with bundle ID `com.shayonpal.yonder` (`.dev` for local builds, `.tests` for the tests). Saved connections don't carry over from a copy installed under an older bundle ID. Builds also tell App Store Connect the app uses only exempt encryption, so TestFlight skips the compliance question (fork only)
- The QA notes in `docs/` cite upstream pull requests by number instead of linking to them
- App version set to 0.1, build 1, for the fork's first GitHub release. Upstream's project said 1.1.1
- DeskPad's screens, menus, alerts and error messages are now in English. Upstream wrote them in Korean. The Korean README is gone, and upstream's QA notes in `docs/` are now in English. Hangul stays only as typed input in the Korean IME tests
- Minimum iOS and iPadOS raised to 27.3, built with Xcode 27.3, and the README updated to match (fork only; upstream still targets 26.0)

## 2026-12-18

- Removed upstream's English and Korean `ToDo` files, a prompt written for coding agents; its project-specific rules now live in the fork's private agent tooling
- AI agent instructions moved to a private companion repo and removed from this fork's history; the fork now carries only app code and fork notes
- Sponsor button pointing to PayPal (`.github/FUNDING.yml`), so people can support work on this fork
- Fork set up from upstream `6389b74`, with a README note on how the fork and upstream relate, and this changelog
