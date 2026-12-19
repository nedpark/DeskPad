# VNC session over loopback TCP

**Checks the real session model and transport against scripted RFB servers on loopback, with no simulator or real Mac.**

Run from the repository root on macOS with the Xcode command-line tools installed:

```sh
python3 Tests/Session/run.py
```

The runner compiles the session model and transport with `swiftc`, opens loopback TCP listeners and plays RFB 3.8 exchanges against them. It needs no app test target, simulator, outside VNC service or Python packages. Each first-frame deadline case takes about 21 seconds, and the full suite about 100. Add `--quick` to skip the slow Raw case and the timeout cases, or `--case=NAME` to run one case.

| Harness | Command |
| --- | --- |
| Session suite | `python3 Tests/Session/run.py` |
| ZRLE and pixel conversion | `python3 Tests/Session/run-zrle.py` |
| Input queue | `Tests/Session/run-input-queue.sh` |
| HP record cipher | `Tests/Session/run-hp-records.sh` |
| Cursor decoder | See [Cursors](#cursors) |

## What the session suite covers

- Empty updates before the first pixels, and exact pixel conversion
- Reconnecting while a read is pending, and the model being freed during an active read
- Framebuffer bounds that are out of range
- Terminal errors followed by late network activity
- A first-frame deadline that holds despite continuous bells, empty updates, zero-area Raw rectangles or repeated DesktopSize messages
- Latin-1 clipboard in both directions, and refusing Unicode
- RFB 3.5 falling back to 3.3, with DES authentication verified and SecurityResult consumed
- 50 key-down and key-up pairs arriving in order
- A resize while Control and a pointer button are held: new presses are refused while releases still reach the server, and the next Raw frame arrives

A delayed 4 MiB Raw payload takes over 20 seconds and must still connect with exact pixels. Raw reads get a fixed 20 seconds plus one second per MiB, capped at 120 seconds. Only a validated, non-empty Raw header can replace the initial 20-second first-frame deadline, and a steady trickle of payload doesn't renew the budget.

The tests wait on bounded state checks and explicit first-frame and input acknowledgments, not sleeps that depend on machine speed. Apple sign-in is checked against an RFC 2409 group with a known server exponent: Python derives the shared secret from the client's public key, and the system's OpenSSL decrypts and checks the credentials. A rejected Apple sign-in with no reason string must fail promptly. The server harness passes unexpected EOF up and requires every assertion to complete. Together these validate the production Montgomery code and fixed-width secret encoding without exposing a real private key.

The clipboard uses classic RFB Latin-1 and reports a non-fatal `clipboardError` for text it can't send. Extended Unicode clipboard isn't negotiated. Cursor and XCursor pseudo-encodings are negotiated separately from framebuffer compression. The tests don't claim encrypted transport or server identity checks; classic RFB and Apple screen-sharing sign-in keep their own protocol properties.

### When the server goes away

Server termination cases cover a clean EOF while connected, a TCP reset, and an EOF partway through the first Raw payload.

An established session that loses the server — a clean EOF or a TCP reset — reconnects automatically: the model retries up to three times (one, then two, then four seconds) and delivers fresh input to the replacement connection. Input sent while the reconnect is pending is dropped, so it can't reach either the old or the new connection.

An EOF partway through the first Raw payload ends the session: no first frame was ever established, so nothing reconnects, and the model reaches the ended state with the frame, dimensions and clipboard cleared.

Deadlines the app triggers itself — a first-frame deadline, a Raw or ZRLE payload deadline, or a response read or send that times out — keep the failed state. They are never reported as the server ending the session, and they never start an automatic reconnect.

These loopback tests can't tell why a real server stopped sharing, and they can't detect a network that silently drops packets.

## Compressed frames and pixel conversion

```sh
python3 Tests/Session/run-zrle.py
```

This builds the production decoder with optimization; add `--debug` for an unoptimized benchmark. Python's own zlib compressor supplies every ZRLE tile mode, row padding, 65×65 edge tiles, rectangles sharing one stream, invalid palettes and runs, oversized and truncated data, a compression bomb, and decode budgets that have expired or are in progress. Synthetic 6016×3384 solid and incompressible frames check the full RGBA output (with SHA-256 for the noise frame) and time the decode. The Raw benchmark compares every output byte with the previous conversion and checks the neighbors around an inset rectangle.

The TCP suite also checks that ZRLE is preferred, that rectangles share a stream, that malformed ZRLE bounds, lengths, palettes and bombs are rejected, and that a stalled payload hits a fixed timeout. Raw is still advertised and every Raw test still runs. ZRLE uses one persistent zlib stream per connection, 64×64 tiles, and three-byte BGR CPIXELs for the client's pixel format. The [RFB protocol specification](https://github.com/rfbproto/rfbproto/blob/master/rfbproto.rst#zrle-encoding) and [RFC 6143](https://datatracker.ietf.org/doc/html/rfc6143) define the format. Whether a real Mac supports it is settled by seeing encoding 16 from that Mac, not by assuming the standard.

Compressed data is capped by the rectangle size and by an absolute 128 MiB. Inflated bytes are capped at the largest legal tile payload, and the decoder checks the same fixed receive deadline while inflating and processing tiles. Neither progress nor repeated messages renew a payload budget. Debug logs hold only sizes, rectangle counts and receive, decode and update timings.

## Input latency and ordering

```sh
Tests/Session/run-input-queue.sh
```

These tests suspend the transport to stay deterministic. A burst of 4,000 movements must keep only the latest pending motion between button edges, keys, clipboard commands and wheel events. The harness also checks that cancelling removes pending input, that an old suspended sender can't drain a new session's queue, and that a suspended send doesn't keep the queue's owner alive.

## Color depth and interactive TCP

`VNCSessionModel.connect(..., colorQuality:)` picks one of two formats for the life of a connection: `.fullColor` (RGB888 in 32-bit words) or `.lowLatency` (RGB565 in 16-bit words). The API defaults to full color, and the interface passes your preference explicitly. ZRLE CPIXELs are 3 or 2 bytes; Raw pixels are 4 or 2. RGB565 deliberately loses some color precision, while the output stays RGBA. Changing quality needs a reconnect, so an old compressed stream is never read with a new format.

The test Mac accepted RGB565 but reset the connection for both native 8-bit RGB332 and RGB332 padded to 32 bits. Neither RGB332 variant is offered by the quality API or retried automatically; their codec-only tests stay as format coverage. The TCP RGB565 case checks the exact SetPixelFormat bytes, uneven channel values, and the Raw fallback that follows. Decoder fixtures repeat the raw, solid, packed-palette, RLE, edge, shared-stream and malformed cases at the lower depths. Raw conversion tests check all 65,536 RGB565 values and all 256 RGB332 values (including non-zero padding) against color components rounded independently. Actual latency depends on what's on screen, the network and the server.

TCP `noDelay` turns off Nagle buffering for small interactive input events ([Apple API documentation](https://developer.apple.com/documentation/network/nwprotocoltcp/options/nodelay)). No measured gain in milliseconds is credited to that flag alone. No server helper, proprietary streaming codec or server scaling command is added. The standard SetDesktopSize extension needs ExtendedDesktopSize support first and may change the shared desktop layout; it has nothing to do with color depth.

## Cursors

`python3 Tests/Session/run.py --case=cursor` checks negotiation, a cursor that arrives before the first framebuffer, an explicitly hidden cursor, XCursor updates that don't republish the framebuffer, and cleanup on disconnect. The decoder fixture runs on its own:

```sh
swiftc -parse-as-library Yonder/VNC/RFBZRLEDecoder.swift Yonder/VNC/RFBCursorShape.swift Tests/Session/CursorHarness.swift -o /tmp/yonder-cursor-tests
/tmp/yonder-cursor-tests
```

Cursor formats follow the Cursor and X Cursor pseudo-encodings in the [RFB protocol specification](https://github.com/rfbproto/rfbproto/blob/master/rfbproto.rst). Servers don't have to support them, and advertising these encodings doesn't mean a given Mac sends cursor shapes.

`--case=apple-cursor` covers Apple CursorImage (0x450) STORE and SELECT framing, references to shapes that aren't cached, alignment of the message that follows, and an unchanged framebuffer revision. The decoder uses its own bounded zlib stream for each STORE and caches at most 64 shapes or 16 MiB per connection. Pixel data is BGRA plus a separate alpha plane, whatever the framebuffer depth.

For servers that announce Apple's 3.889 banner, the client negotiates 3.889, sends ClientInit C1 and ViewerInfo, and advertises only cached Apple cursors. The test asserts those exact handshake bytes and consumes a bounded status heartbeat before the cursor updates. Other VNC servers keep the standard handshake and the Cursor and XCursor encodings. No encrypted record layer, virtual display or automatic framebuffer streaming is turned on. A live test against a Mac saw 1104 STORE and SELECT updates with this combination.
