# Active-video recovery guard

**Checks that a High Performance session notices when video stops updating, without reconnecting an idle desktop.**

Run from the repository root:

```sh
swiftc -D DEBUG -parse-as-library Yonder/AppleHPVideoProgressWatchdog.swift Tests/HighPerformanceVideoProgress/Harness.swift -o /tmp/hp-video-progress
/tmp/hp-video-progress
```

The guard arms only after a successful native video decode, while authenticated video RTP keeps arriving with advancing timestamps. Eight seconds without another successful decode raises `AppleHPFailure.videoStalled`. More than two seconds with no video packets resets the active interval, so an idle desktop doesn't reconnect. The separate first-frame and all-media-idle deadlines still apply, and the session model decides how many retries to allow.

## Simulating lost video

Launch a Debug build with both arguments, for example `--deskpad-hp-drop-after=5 --deskpad-hp-drop-for=5`, connect in High Performance mode, and play something that moves. During that one window, the whole process drops all incoming media and RTCP. A reconnect reuses the same expired window instead of injecting loss again. To trigger the all-media-idle timeout, use a duration over 15 seconds.

Each value is a whole number of seconds from 0 to 60. A missing, invalid or zero duration turns injection off. Release builds don't include the injector.

The policy and injection tests are deterministic. A real network check must also confirm that a new frame appears after the loss window; these tests alone don't prove recovery against a real Mac.
