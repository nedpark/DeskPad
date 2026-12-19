# Yonder Remote

**Your Mac's screen on your iPad, over your own network, for free.**

![Yonder Remote on an iPad, showing a Mac desktop over Screen Sharing](docs/images/session-ipad.jpg)

<!-- markdownlint-disable MD033 -- GitHub needs picture for theme-specific images. -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="AppIcon-dark.png" />
  <img src="AppIcon.png" alt="Yonder Remote app icon" width="120" />
</picture>
<!-- markdownlint-enable MD033 -->

Yonder Remote is a native SwiftUI VNC client for iPhone and iPad. Save your Macs once, then tap one to see its desktop and drive it with touch, a keyboard or a trackpad. It's built for Macs on your home network or your Tailscale network. Connecting over a public IP works, but isn't recommended (see [Security and limitations](#security-and-limitations)).

> [!NOTE]
> This is a fork of [nedpark/DeskPad](https://github.com/nedpark/DeskPad). It's free and open source, and today it runs on iPhone and iPad and connects to macOS.

## Quick Start

You need Xcode 27.3 or later. The app runs on iOS and iPadOS 27.3 or later.

```sh
git clone https://github.com/shayonpal/yonder-remote.git
cd yonder-remote
open Yonder.xcodeproj
```

In Xcode, pick an iPhone or iPad simulator or a connected device, then build and run the `Yonder` scheme. Add a connection to your Mac; the default port is `5900`.

To build from the command line instead:

```sh
xcodebuild build -project Yonder.xcodeproj -scheme Yonder \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO
```

Test commands, simulator caveats and the standalone protocol harnesses are in [docs/TESTING.md](docs/TESTING.md).

## Features

| Feature | What you get |
| --- | --- |
| Saved connections | Add, edit and delete Macs with a display name, host, port and optional username. Passwords live in the iOS Keychain; older saved data moves over on its own |
| Protocol | RFB 3.3, 3.7 and 3.8 |
| Sign-in | None, standard VNC password, and Apple Diffie–Hellman when the server offers it |
| Screen updates | Raw, CopyRect, DesktopSize and ZRLE, with the remote cursor drawn on the iPad |
| Viewing | Fit the desktop to the screen or view it at actual size. Pinch to zoom and pan |
| Pointer | Move, click, drag, scroll and secondary-click from touch or a pointer or trackpad |
| Keyboard | Text, shortcuts and special keys from the software or hardware keyboard, including IME composition such as Korean |
| Clipboard | Send and receive text as classic RFB Latin-1, up to 1 MiB |
| Display quality | Full color, or low latency for slower links |
| Errors | A plain message when a connection fails, with a button to try again |

## Security and limitations

Ordinary RFB sessions have no TLS or other transport encryption. Signing in doesn't encrypt the session that follows, so screen contents and input cross the network in the clear. Standard VNC password sign-in uses a weak DES-based challenge and response, and None security has no sign-in at all. Apple Diffie–Hellman sign-in doesn't encrypt all later RFB traffic either. Use Yonder Remote only on a trusted private network or through a VPN such as Tailscale, and never expose a VNC server directly to the public internet.

The clipboard carries classic RFB Latin-1 text only; the app doesn't negotiate extended Unicode clipboard. What you can type depends on RFB keysyms and on the server. Which pointer gestures work depends on the device and the input source.

The Apple-specific high-performance media code in `Yonder/HighPerformance/` is an experiment. It isn't ready for release or supported for general use. Visible playback, audio and video in sync, clean teardown and restoring the Mac's display have not been verified. Don't rely on it for normal connections.

## Project structure

| Folder | What's in it |
| --- | --- |
| `Yonder/App/` | App entry point |
| `Yonder/Connections/` | Saved connection metadata, migration of older data, and Keychain credentials |
| `Yonder/UI/` | Connection list and editor, session screen, remote display, pointer and keyboard input |
| `Yonder/VNC/` | RFB session and input queue, framebuffer decoding, cursor support and protocol handling |
| `Yonder/HighPerformance/` | Experimental Apple-specific media sign-in, transport, decoding and playback |
| `Yonder/Assets.xcassets/` | App icon and accent color |
| `YonderTests/` | Xcode tests for remote input, rendering and IME behavior |
| `Tests/` | Standalone protocol, storage and media test harnesses |

## Contributing

Issues and pull requests are welcome. For a larger change, open an issue first so we can agree on scope.

## Credits

- [Ned Park](https://africastart.com), who wrote the original app

## Author

[![Shayon Pal on GitHub](https://img.shields.io/badge/GitHub-shayonpal-181717?logo=github)](https://github.com/shayonpal) [![Support this fork on PayPal](https://img.shields.io/badge/Support-PayPal-00457C?logo=paypal)](https://paypal.me/PayShayonPal)

Yonder Remote is maintained by Shayon Pal.

## License

Licensed under the [MIT](LICENSE) license.
