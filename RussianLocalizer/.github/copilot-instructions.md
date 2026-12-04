# GitHub Copilot instructions for RussianLocalizer

## Project

This repository contains a Swift 6 iOS/macOS privacy-first system translator. The main project lives in `RussianLocalizer/`.

## Standards

- Preserve privacy-first behavior: no analytics, telemetry, third-party SDKs, or runtime network calls unless explicitly requested and reviewed.
- Keep text, screenshots, OCR frames, translation history, and clipboard content out of logs.
- Make history opt-in and default it to disabled.
- Prefer Apple frameworks and on-device processing.
- Use actors or `@MainActor` for stateful services, and avoid `@unchecked Sendable` unless every invariant and lifetime is documented.
- Keep cross-target configuration and secrets in approved App Groups or system APIs. Never commit signing credentials or private tokens.
- Use structured concurrency and always cancel or clean up tasks, streams, timers, observers, and native resources.
- Update or add tests with every behavior change.

## Build

From `RussianLocalizer/`:

```bash
swift build
swift test
swift format lint --recursive .
```

For full Apple targets, open `RussianLocalizer.xcodeproj` in Xcode and build with signing configured locally.

## Repository review rules

Before proposing a fix:

1. Inspect the relevant protocol and implementation together.
2. Confirm behavior across the app, keyboard, Safari, broadcast, and native-host targets.
3. Check retention, privacy, entitlements, and strict-concurrency implications.
4. Prefer the smallest change that fixes the root cause.
5. Do not claim a fix is production-ready until it has tests and a build result.

See `CODE_REVIEW_REPORT.md` and `SECURITY_PRIVACY_REPORT.md` for the existing issue inventory.
