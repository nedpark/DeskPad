# Decoupled video ingress

**Checks that a slow video decoder can't stall the UDP reader.**

Run from the repository root:

```sh
swiftc -swift-version 6 Yonder/AppleHPVideoDeliveryQueue.swift Tests/HighPerformanceDelivery/Harness.swift -o /tmp/yonder-hp-delivery-test
/tmp/yonder-hp-delivery-test
```

| Check | What it proves |
| --- | --- |
| Suspended decoder | Ingress still enqueues later packets and returns at once |
| Release | Packets come out in FIFO order |
| Overflow | The queue refuses packets past its limits |
| Close while suspended | Closing cancels cleanly |

The real transport uses this same queue. One worker keeps the pipeline in order, and no task is created per packet. The queue holds at most 8192 packets and 12 MiB, plus one packet in flight. Consumed entries release their `Data` straight away, and the array is compacted now and then so removing a packet isn't O(n).

Before this change, the only UDP reader waited on every decoder call, so a 60 ms reorder timer could expire while the missing packet was already sitting in the inbox. Now authenticated video ingress waits only for a short queue operation, not for the decoder. Audio and sender-report handling keep their existing scheduling.

That removes one source of false loss on the device. It doesn't prove that WAN loss or round-trip time stays under the unchanged repair deadline. Debug builds log the queue's current and peak packet and byte counts so a live session can be compared without recording content. No host configuration, latency or repair timeout changed.
