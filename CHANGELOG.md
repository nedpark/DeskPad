# Changelog

Changes in Shayon's fork of DeskPad. Upstream changes merged in are noted by their upstream commit. This file is fork-only and never goes into an upstream pull request.

## 2026-12-19

- The QA notes in `docs/` cite upstream pull requests by number instead of linking to them
- App version set to 0.1, build 1, for the fork's first GitHub release. Upstream's project said 1.1.1
- DeskPad's screens, menus, alerts and error messages are now in English. Upstream wrote them in Korean. The Korean README is gone, and upstream's QA notes in `docs/` are now in English. Hangul stays only as typed input in the Korean IME tests
- Minimum iOS and iPadOS raised to 27.3, built with Xcode 27.3, and the README updated to match (fork only; upstream still targets 26.0)

## 2026-12-18

- Removed upstream's English and Korean `ToDo` files, a prompt written for coding agents; its project-specific rules now live in the fork's private agent tooling
- AI agent instructions moved to a private companion repo and removed from this fork's history; the fork now carries only app code and fork notes
- Sponsor button pointing to PayPal (`.github/FUNDING.yml`), so people can support work on this fork
- Fork set up from upstream `6389b74`, with a README note on how the fork and upstream relate, and this changelog
