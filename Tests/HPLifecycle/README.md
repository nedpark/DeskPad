# HP session lifetime

**Checks that a High Performance session starts, times out and shuts down in order, and never changes the Mac's display.**

Run from the repository root. No remote connection is needed:

```sh
swiftc -swift-version 6 Yonder/AppleHPSessionLifecycle.swift Tests/HPLifecycle/Harness.swift -o /tmp/yonder-hp-lifecycle-test
/tmp/yonder-hp-lifecycle-test
```

| Check | What it proves |
| --- | --- |
| Startup timeout | A session that never shows output gives up |
| Presentation | Showing output cancels the timeout |
| Reuse | A finished session can't be started again |
| Cancellation | Cleanup runs once, in order, however many times it's asked for |
| Display policy | Any request to change the Mac's display is refused, since there is no verified way to restore it |

## Rules for code that uses the lifecycle

- Create a lifecycle for every attempt, and call `begin` before network startup.
- Cancellation closures must not block. The control closure must call `NWConnection.forceCancel()` (an abortive TCP close), not just cancel a reader.
- Stop on user disconnect, moving to the background, an error, the peer closing, and the parent being cancelled.
- Call `presentationConfirmed` only once output is actually on screen. Authentication, received media, enqueued buffers or `pipeline.isPlaying` don't prove a frame was shown or a sound was played.
- Call `validateDisplayPolicy` before any 0x1d display configuration or curtain path. The current code refuses these on purpose. A baseline RFB size can't restore the physical screen's mode, identity, scale or arrangement.

## Protocol evidence

These were read, not run:

- In the local reference `src/isharescreen/proxy/session.py`, `_teardown_negotiation_tcp` and `close` set SO_LINGER {1,0} and then close, which sends a TCP RST. Its comments report that the native client sends no goodbye and that a FIN teardown is slow. That justifies an abortive close. It says nothing about restoring the display.
- `src/isharescreen/proxy/protocol/rfb.py:build_virtual_display` builds the 0x1d message that creates or resizes a virtual display. It offers no documented message to restore the physical display, and no verified count-zero removal.
- An earlier live prototype changed the Mac's display and didn't restore it after the session ended. So this code sends no invented rollback packets and doesn't claim the Mac is restored when local cleanup finishes.

The reference source is AGPL. This implementation was written independently from protocol facts; no code was copied. No live-host test was run.

## Mirror-only bootstrap

```sh
swiftc -swift-version 6 Yonder/AppleHPMirrorHandshake.swift Tests/HPLifecycle/MirrorHarness.swift -o /tmp/yonder-hp-mirror-test
/tmp/yonder-hp-mirror-test
```

Mirror and curtain sessions both send ClientInit 0xC1. In the reference, `protocol/negotiation.py:_phase_handshake_plaintext` turns on curtain mode by sending 0x1d SetDisplayConfiguration, and the `curtain=False` branch skips that message. The mirror builder keeps ClientInit, ViewerInfo, encryption setup and the caller's chosen encodings, and has no way to change the display. Its wire profile constants are compatibility identifiers; they don't claim that Yonder Remote is Screen Sharing.app.

This is code and protocol evidence only. Mirror playback hasn't been checked live, and leaving out the display configuration doesn't by itself prove the Mac's display is untouched.

## Server identity

`AppleHPAuthentication.verifyKey` runs right after the RSA DER is parsed and before credentials are wrapped and sent. Never replace it with an empty closure.

The app pins each Mac's key in its own Keychain service, `com.shayonpal.yonder.hp-server-pins`, separate from passwords. A pin is keyed by the normalized endpoint (host plus port, not the resolved IP and not the username) and holds the SHA-256 of the validated DER.

On first contact the app shows the host, port and fingerprint and holds authentication until you trust or cancel. That is trust on first use, not independent proof of identity. If the key changes, authentication stops; a saved pin is never overwritten silently. An approval saves the exact key hash before authentication continues, and it applies only to the connection attempt it was shown for, so a late approval can't trust a later connection. Pins can be revoked separately from passwords, and having a password saved is not consent to trust a key you haven't seen. DER and credentials are never logged.

## Server pin helper

```sh
swiftc -swift-version 6 Yonder/AppleHPServerTrust.swift Yonder/Connections/ConnectionStore.swift Tests/HPLifecycle/TrustHarness.swift -o /tmp/yonder-hp-trust-test
/tmp/yonder-hp-trust-test
```

`AppleHPServerTrust.inspect(der:host:port:)` returns `.trusted` or `.approvalRequired(Challenge)`. The UI shows the challenge's endpoint and fingerprint, then calls `approve(challenge)` only when you accept in the same live connection attempt. On rejection or disconnect it calls `cancel`.

The helper rejects superseded challenges and changed keys, and writes pins with an insert-only Keychain operation so two approvals can't overwrite each other. A changed key has no automatic approval path.

The harness injects its own store, so it never touches your Keychain. DER must already have passed the authentication helper's RSA parser. Pins use a device-only Keychain service that doesn't sync. The account is the SHA-256 of the normalized host plus port; the value is the SHA-256 of the DER. Password records are left alone, and the code logs no key material, credentials or fingerprints.

## Connection mode and datagram inbox

Two smaller harnesses live here too. The first checks that Standard mode is the default, that High Performance is an explicit saved choice, and that switching modes leaves the color-quality preference alone. The second checks the bounded datagram inbox.

```sh
swiftc -swift-version 6 Yonder/YonderConnectionMode.swift Tests/HPLifecycle/ConnectionModeHarness.swift -o /tmp/yonder-connection-mode-test
/tmp/yonder-connection-mode-test
swiftc -swift-version 6 -parse-as-library Yonder/AppleHPDatagramInbox.swift Tests/HPLifecycle/InboxHarness.swift -o /tmp/yonder-hp-inbox-test
/tmp/yonder-hp-inbox-test
```
