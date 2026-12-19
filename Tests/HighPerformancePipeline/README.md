# Single-display media coordinator

**Checks that the media pipeline holds playback until audio and video share a clock, stays bounded, and recovers from loss.**

```sh
Tests/HighPerformancePipeline/run.sh
```

The tests use a recording output sink, so nothing plays through the speaker and nothing touches the network or a display. The script also typechecks the pipeline for the iOS 27.3 simulator.

The coordinator runs on the main actor. It turns packets into access units and then native samples, and feeds any `HighPerformanceMediaOutput`, including `HighPerformancePlayback`. Callers must first authenticate and decrypt with SRTP and SRTCP, reorder video packets, strip the negotiated AAC payload wrapper, and pass the clock rates from negotiation. The API accepts no raw-socket or unauthenticated input.

| Behavior | Detail |
| --- | --- |
| Startup | Audio and video both need an RTCP Sender Report first |
| Buffering | At most two complete video frames and 200 ms of audio, by packet count and by RTP duration |
| No overlap | If audio and video preroll don't overlap, it waits or asks for an IDR through `onNeedsKeyframe`. It never falls back to packet arrival times |
| Loss | After video loss or overflow it drops dependent frames until the next keyframe |
| Backpressure | Reported to the caller |
| Latency | A first keyframe and its dependent frames are never dropped one by one to fake low latency |

## Codecs and streams

The H.264 path is negotiated as **single-display H.264 with 48 kHz, 480-frame AAC-ELD audio**. Four video depacketizers are bounded, but only the first video SSRC is shown. `videoPayloadType` comes from negotiation and defaults to 100; pass 123 when the session negotiates that H.264 payload type. Other video payload types are rejected, not guessed, and so are values outside the 7-bit RTP range and the audio payload type 101. None of this proves that an arbitrary payload type carries H.264.

Pass `videoCodec: .hevc` to select single-picture HEVC; [the Playback README](../HighPerformancePlayback/README.md#single-picture-hevc) covers that path. Tiled HEVC across several SSRCs isn't composited.

A reconnect must reset the coordinator and replace the transport receivers with freshly negotiated keys. The caller attaches the native output's `videoLayer` to the app's UI.

The tests prove the shared sender-time alignment, that playback waits for both Sender Reports, the preroll and SSRC bounds, loss-recovery signals and reset. They don't prove live Apple interoperability or that audio and video look and sound in sync.
