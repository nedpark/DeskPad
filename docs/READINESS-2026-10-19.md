# DeskPad fixes and integration record, 2026-10-19

## Baseline and what was kept

At review time, local HEAD was `cca257c`, but remote main had `1467afa`, which replaced the whole app structure. Three fix branches were cut from the latest upstream structure, and the existing IME and authentication requirements were carried over to it. Bringing back the whole earlier implementation would have duplicated the new structure, so the local history was joined with a merge that keeps the new structure.

The uncommitted authentication fixes and the first review document were kept on `codex/preserve-local-auth-20261019` (`7ba99b0`). Authentication fixes added to the same folder later were kept separately on `codex/preserve-local-auth-latest-20261019` (`4fa4445`). The original code can be checked on these branches. The cost of both choices is that behavior found only in the old implementation has to be ported to the new structure on its own. IME regression tests and authentication wire-format tests verified the core behavior.

## PR

- [#2 Safe migration of saved data](https://github.com/nedpark/DeskPad/pull/2): existing JSON and AppStorage to Keychain, recovery from interruption and failure, existing values kept, no overwriting of damaged files.
- [#3 Connection and protocol stability](https://github.com/nedpark/DeskPad/pull/3): session isolation, cancel and shutdown, real first pixel and timeout, authentication failure, input order, explicit clipboard API, input released during resize.
- [#4 iPad input and screen control](https://github.com/nedpark/DeskPad/pull/4): IME, Unicode, physical keyboard, viewport control, clipboard UI, error display, test target. Depends on #3 and includes its commits.

The remote PRs are open and weren't merged into remote main. As requested, they are integrated into local main. The earlier PR #1 wasn't closed automatically.

## Verification and limits

- 11 storage failure recovery scenarios.
- 12 real loopback TCP session scenarios: authentication, cancel and reconnect, real first frame, invalid coordinates, deadline, clipboard, guaranteed order, release during resize.
- 16 UIKit input cases: 5 XCTest cases and 11 parameterized IME cases.
- Unsigned Release device build on Xcode 27.1 with the original iOS 27 deployment setting.
- The installed simulator was iOS 26.5, so the deployment target was changed for the UIKit tests only and then restored.

These results don't cover Korean IME, keyboard or trackpad on a real iPad, a real Mac Screen Sharing session, or a signed install package. Compressed encodings, server cursor shapes and extended Unicode clipboard aren't supported yet. The UI states the basic clipboard's Latin-1 and 1 MiB limit. Long sessions at high resolution need measuring in a real setup.

Commands to reproduce these checks are in `docs/TESTING.md`, `Tests/Storage/README.md` and `Tests/Session/README.md`.

## Follow-up live connection QA

This document's earlier verification record stays as it is. Input behavior confirmed after integrating PR #5 and #6 and connecting to a real Mac, plus the remaining performance issues and deferred items, are in [live connection QA on 2026-10-20](LIVE-QA-2026-10-20.md).
