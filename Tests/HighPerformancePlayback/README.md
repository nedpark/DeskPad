# Native synchronized compressed playback

**Checks that iOS's own decoders turn H.264, HEVC and AAC-ELD samples into a picture and sound on one shared clock.**

```sh
Tests/HighPerformancePlayback/run.sh
```

The script builds and runs offline native decoder tests on the Mac, then typechecks the playback code for the iOS 27.3 simulator. Nothing plays through the speaker and nothing touches the network.

## Sample factory

The factory turns complete H.264 Annex-B access units into AVCC `CMSampleBuffer`s, and AAC-ELD access units into compressed audio `CMSampleBuffer`s. The MPEG-4 AudioSpecificConfig is wrapped in ESDS descriptors, because CoreAudio rejects a raw ASC as a magic cookie. CoreAudio works out the real sample rate, channel count and frame duration. It accepts the experimental Apple ASC `f8e65132e000` as 48 kHz stereo AAC-ELD with 480 frames per packet. Unsupported cookies fail closed.

`HighPerformancePlayback` attaches native audio and video renderers to one `AVSampleBufferRenderSynchronizer`. The caller supplies timestamps from authenticated Sender Reports, enqueues the first samples and starts the shared clock. Backpressure goes back to the caller, and no unbounded queue is allocated. A reconnect resets the factory, the clock and playback. This code doesn't depacketize RTP or negotiate a codec. HEVC enters through `hevcAccessUnit`, covered under [Single-picture HEVC](#single-picture-hevc).

## Fixtures

The fixtures are a black 64×64 H.264 frame and one 440 Hz AAC-ELD access unit, generated locally:

```sh
ffmpeg -f lavfi -i 'color=c=black:s=64x64:r=1' -frames:v 1 -c:v libx264 -preset ultrafast -tune zerolatency -f h264 black.h264
ffmpeg -f lavfi -i 'sine=frequency=440:sample_rate=48000:duration=0.1' -ac 2 -c:a aac_at -profile:a 38 -b:a 32k tone.m4a
```

The first AAC packet was pulled out with ffprobe; its generated ASC is `f8e64000`. The test decodes that packet with AudioToolbox and checks for non-zero PCM. VideoToolbox decodes the H.264 fixture to a 64-pixel-wide image. Together these show the native decoders can do the job. They don't prove playback of audio from an Apple server, or that audio and video look and sound in sync. No live screen content or recorded audio is included.

## Simulator tests

`HighPerformancePlaybackTests` in `YonderTests/` runs in the iOS simulator with the unit test suite ([docs/TESTING.md](../../docs/TESTING.md)).

| Test | What it proves |
| --- | --- |
| `silentAudioDoesNotBlockFirstVideoFrame` | A red H.264 frame shows in a real test window with no audio, decoded pixels are available, and the shared clock moves |
| `nonIDRIntraPictureDisplaysWithFreshDecoder` | A fresh decoder and the display layer both show an intra picture that isn't an IDR |
| `redHEVCDisplays`, `red444HEVCDisplays` | Single-picture HEVC shows in 4:2:0 and 4:4:4 |
| `delayedSenderReportPreserves120FrameChain` | A 120-frame HEVC chain survives a late Sender Report |
| `audioMeterContinuesAfterSilenceIntoTone` | The Debug PCM meter keeps counting after silence |
| `wireProfileSilenceDecodesToPCM`, `syntheticAACELDDecodesToPCM` | The Apple wire ASC and the synthetic fixture decode to PCM |

The red H.264 fixture is libx264 baseline, 64×64, yuv420p. The audio fixture's ASC is still `f8e64000`, so this doesn't validate the Apple wire cookie, RTP audio framing, or sync you could see and hear.

Video starts after its own authenticated Sender Report, even if the Mac sends no sound. Audio waits for its own Sender Report and keeps its NTP offset; stale audio preroll that arrives late is dropped. The native renderers' sufficient-data gating is off, because an empty audio renderer must not stall video. `hasDisplayedVideoFrame` reports a pixel buffer that was actually shown, which isn't the same as scheduled playback.

`intra-nonidr.h264` is a type-1 I picture plus SPS and PPS, generated independently and cut from a seven-frame x264 stream made with `open-gop=1:keyint=2:min-keyint=2:scenecut=0:bframes=1:aud=1` at 64×64 and 30 fps. The startup gate reads every VCL slice's bounded Exp-Golomb `slice_type` and looks for I (2 or 7). It requires a slice that starts at macroblock zero, and rejects mixed P and I slices, truncated headers and partitioned slices, which aren't supported. That proves the intra picture itself decodes. It doesn't prove that every later frame in an open GOP is safe.

The simulator tests also show that the four-byte payloads `00000000` and `00683400` both decode with ASC `f8e65132e000` to 480 PCM frames of zeros. Don't discard a payload just because it's four bytes long. The reference protocol notes describe payload type 101 as raw AAC-ELD-SBR with no AU headers and no RED, and the payload length alone can't tell real silence from a heartbeat. These silence fixtures don't prove that sound from an Apple server decodes.

## Single-picture HEVC

`HighPerformanceMediaPipeline(..., videoPayloadType: 100, videoCodec: .hevc)` selects HEVC explicitly; the payload type alone never picks the codec. The bounded receiver accepts Apple DONL single NALs, aggregation packets (one DONL, no DOND) and fragmentation units (DONL in every fragment), checks sequence numbers and loss, and caps a picture at 8 MiB and 256 NALs. VPS, SPS and PPS arrive in-band and create a native HEVC format description. BLA and IDR pictures start playback. CRA and RASL recovery and tiled compositing across several SSRCs aren't supported and must not be negotiated; an extra video SSRC fails explicitly.

```sh
sh Tests/HighPerformanceHEVC/run.sh
```

That harness checks DON removal, aggregation and fragment assembly, sequence wrap and loss, malformed lengths, a DON mismatch between fragments, and the pipeline waiting for a Sender Report.

`red.hevc` and `red444.hevc` are red 64×64 x265 fixtures generated locally in 4:2:0 and 4:4:4, with the encoder's metadata SEI removed:

```sh
ffmpeg -f lavfi -i color=c=red:s=64x64:r=30 -frames:v 1 -c:v libx265 -x265-params log-level=error:pools=1 -pix_fmt yuv420p -f hevc red.hevc
```

Use `-pix_fmt yuv444p` for the second fixture. Both show correctly in the iOS 27.3 simulator. That isn't evidence of 6K performance on a physical iPad, or that the Mac honors single-picture negotiation. No AGPL source was copied.

### Packet layout detection

By default the receiver picks the HEVC packet layout from the first complete, authenticated VPS/SPS/PPS aggregation packet. It tries two layouts: no DON, with NALs from offset 2, and Apple DON, from offset 4. A layout counts only if it uses up the packet exactly and yields one valid base-layer parameter set of each type, and exactly one layout must succeed. Ambiguous or incomplete evidence is rejected. Once chosen, the layout stays fixed for that SSRC.

A real Mac sent an 88-byte aggregation packet with no DON, holding parameter sets of 23, 50 and 7 bytes at offsets 2, 27 and 79. Always stripping an Apple DON corrupted that stream. The tests cover both layouts and the single NALs that follow, without the layout changing.

### Startup buffering

While waiting for the first Sender Report, startup keeps a coherent IDR dependency chain of up to 120 frames or 12 MiB; once playing, it buffers 2 frames. The clock starts at the newest buffered timestamp. Older reference samples are marked DoNotDisplay and stale audio is removed, so the wait doesn't become permanent latency. A generated 120-frame 64×64 HEVC chain (x265 `bframes=0,keyint=240,aud=1`) is covered by a simulator display test with a delayed Sender Report. That small fixture proves queue and dependency behavior, not 6K decode speed or memory headroom.

### Debug audio meter

The Debug PCM meter must not signal end-of-file between RTP packets. It asks for exactly one codec packet's worth of PCM frames, and returns a temporary no-input status if the converter wants another access unit. `tone-sequence.aac-au` holds 30 length-prefixed AAC-ELD access units, made with `aac_at` from a 0.3-second 880 Hz tone (48 kHz stereo, 32 kbps, ASC `f8e64000`, 512 frames). The test feeds 20 silent units and then all 30 tone units through one meter and checks that the frame count advances and the PCM isn't zero.

The old end-of-file callback stopped after the first silent packet, so the meter wrongly reported zero for the rest of a live session. That bug was in the diagnostic only; the native audio renderer was never affected.
