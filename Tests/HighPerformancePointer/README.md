# Native HP pointer envelope

**Checks that High Performance pointer events are encrypted and framed the way the Mac expects.**

Run from the repository root:

```sh
swiftc -swift-version 6 Yonder/HighPerformance/AppleHPRecordCipher.swift Tests/HighPerformancePointer/Harness.swift -o /tmp/yonder-hp-pointer-test
/tmp/yonder-hp-pointer-test
```

## Wire format

An HP pointer event is inner type 0x10 plus one AES-128-ECB block, wrapped in the existing outer authenticated control record. The 16-byte inner plaintext is ten zero bytes for timing and padding, the sentinel 0xff, the button mask, and two big-endian unsigned 16-bit desktop coordinates. After a rekey, the inner block uses the current control key. The cipher never exports a key.

Standard VNC keeps its six-byte type 0x05 pointer message, and keyboard type 0x04 is unchanged.

## What the test covers

The harness decrypts both layers and checks the exact plaintext at the edges of the coordinate and button ranges. It sends several records in a row and through a rekey, and it refuses use before a key is installed. No live input is sent.

The protocol facts were checked against the reference input controller; none of its code was copied. The reference notes that type 0x10 has side effects on cursor tracking. This change doesn't prove that every earlier input failure came from using type 0x05.
