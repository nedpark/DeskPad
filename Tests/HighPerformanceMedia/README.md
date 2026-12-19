# High Performance media packets and clock

**Checks RTP and RTCP packet parsing and the media clock with synthetic packets.**

```sh
Tests/HighPerformanceMedia/run.sh
```

It's a plain Foundation executable. It doesn't connect to a server or change any display settings.

`HighPerformanceRTPPacket` takes RTP that is **already authenticated and decrypted**. `HighPerformanceSenderReport.parseCompound` takes authenticated, decrypted RTCP with the SRTCP trailer removed. Neither does SRTP decryption, replay protection or RTP/RTCP multiplex classification; the caller does those first.

`HighPerformanceMediaClock` turns RTCP Sender Reports into presentation times relative to the sender. Each SSRC's clock rate comes from negotiation; don't assume audio and video share one. A stream with no Sender Report has no presentation time. Reports have to keep arriving so RTP deltas stay within half the 32-bit timestamp range. Reset the clock on reconnect, renegotiation or SSRC reuse. The decoder or renderer anchors these times to a local monotonic playout clock and handles jitter and loss itself.

The app's datagram transport feeds these types after SRTP. The tests use synthetic packets, so they prove packet bounds and clock arithmetic, not live Apple interoperability or audio and video staying in sync to the eye and ear.
