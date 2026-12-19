# HP control and media answer fixtures

**Checks that the app reads the Mac's High Performance control stream and media answer safely, using synthetic replies only.**

```sh
python3 Tests/HighPerformanceAnswer/run.py
```

The runner builds synthetic binary-plist, zlib and protobuf negotiation replies in a temporary folder. No captured session bytes or SRTP keys are checked in.

| Area | What's checked |
| --- | --- |
| Control parser | Framing across partial and coalesced messages, strict bounds, unknown opcodes and encodings refused |
| Rekey | The barrier that stops decryption past a rekey |
| Media answer | Stream metadata from the encoding 1010 reply, and malformed protobuf rejected |
| Clipboard header | The 16-byte `0x1f` header, framed across records |
| Apple cursor | 1104 STORE and SELECT framing |

## Control parser

`AppleHPControlParser.append` takes **decrypted bytes**, which may hold part of a message or several messages. It frames status, Bell, plain clipboard, bounded known metadata rectangles, cursor, DesktopSize and rekey. Unknown opcodes and rectangle encodings fail closed. It doesn't decode framebuffer codecs, compressed clipboard, or answer schemas nobody has verified.

On a rekey event, install the returned 36-byte payload on the existing `AppleHPRecordCipher`, keeping its counters, **before decrypting another wire record**. The parser rejects a rekey followed by more bytes in the same plaintext segment, or by remaining rectangles. Feed the cipher one encrypted record at a time; never decrypt a coalesced buffer across a rekey.

## Media answer

Encoding 1010 has more than one schema. Version-2, kind-2 replies have an 18-byte header after their u16 length, followed by three length-delimited binary plists: audio, video1 and an optional video2. Version-1 announcements stay opaque. Confirmed reply fields are the stream SSRC, the chosen video payload type, and the video width and height. Keys come from the original offer; the reply carries no replacement SRTP keys.

Top-level protobuf field 12 is kept as `opaqueField12`. It is **not** an AudioSpecificConfig. The observed bytes `08 04 20 04` say nothing about the AAC-ELD sample rate, frame size or ASC, so don't infer them from it. The audio description's scalar fields are kept opaque on purpose.

## Wire evidence and limits

Offline protocol notes (`/tmp/apple_vnc_rfc.md`, §10.3) describe the offer flags word at +6 as host order, little endian: `screensharingd` loads the word unswapped at `0x10003ce84` and forwards it to the agent, which tests bits 1, 2, 4 and 8. The live trials below overturned this reading. Bit 1 advertises 60 fps support for the first stream; a successful negotiation doesn't prove the frame rate you get. No keys or generated offer bytes are logged.

§8.2.1 specifies the clipboard header. The parser bounds both the compressed and the declared expanded size, frames across records, and emits an opaque archive event. It doesn't decompress or apply clipboard contents. §8.3 specifies 1104 STORE and SELECT framing; the SELECT test checks that zero compressed bytes don't swallow the next message.

Encoding 1011 stays unsupported. §8.9.4 describes a TCP DCT codec with a u32 length, while the reference proxy's comments describe a u16-length sibling of 1010. With evidence that conflicting, guessing the framing isn't safe. Don't advertise 1011 until its wire variant and decoder are validated. No live connection was used for these checks.

## Live correction: offer flags are big endian

The runtime reference `negotiation.py` (`build_0x1c`) contradicts the older notes: the agent's IPC/NDR boundary swaps the flags, so the wire builder sends big-endian `00000005`. The earlier little-endian fixture was a wrong inference from the daemon's load alone. The code now keeps big endian and the tests check those bytes.

The Mac returned an answer for both byte orders during live trials, but neither produced 6K H.264 video on its own, so parsing an answer doesn't prove the requested frame rate. A separate comparison with the native encoder also failed to produce H.264 at 6016 pixels wide.
