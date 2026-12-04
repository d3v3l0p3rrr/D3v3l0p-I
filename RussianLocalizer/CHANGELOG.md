# Changelog

All notable changes to RussianLocalizer will be documented in this format.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.0.0] - 2025-01-XX

### Added

#### Core Architecture
- **LocalizerOrchestrator** — Central coordinator managing full translation pipeline
- **Dual Extraction Engine**:
  - `AccessibilityTextExtractor` — In-app UI hierarchy, clipboard, keyboard bridge
  - `VisionOCRExtractor` — ReplayKit screen capture + Vision Framework OCR
- **OnDeviceTranslator** — Apple Translation Framework wrapper with session caching
- **CoreMLTranslator** — Placeholder for custom CoreML models (future)
- **OverlayController** — SwiftUI overlays with 4 styles (inline, tooltip, sidebar, minimal)
- **ConfigurationStore** — UserDefaults persistence with Combine publisher
- **PermissionManager** — Cross-platform accessibility & screen capture permissions

#### Configuration System
- `LocalizerConfiguration` with 8 settings:
  - Master toggle (`isEnabled`)
  - Target language (8 languages: ru, en, es, fr, de, zh, ja, ko)
  - Translation mode (automatic, on-demand, hybrid)
  - Overlay style (inline, tooltip, sidebar, minimal)
  - Performance mode (power save, balanced, quality)
  - Excluded apps (bundle ID set)
  - Min OCR confidence (0.3–0.95)
  - Translation delay/debounce (0.1–2.0s)

#### iOS-Specific Features
- **In-app accessibility scanning** — UIView hierarchy traversal
- **Clipboard monitoring** — UIPasteboard change detection
- **Keyboard Extension bridge** — App Groups UserDefaults communication
- **ReplayKit screen recording** — User-initiated broadcast for OCR
- **RPSystemBroadcastPickerView** — In-app screen recording trigger
- **Orientation handling** — Coordinate conversion for Vision results

#### UI Layer
- **MainView** — Clean dashboard with status, toggle, stats
- **SettingsView** — Form-based configuration (6 sections)
- **MainViewModel** — @Observable state management
- **Permission badges** — Visual status with one-tap settings
- **Overlay views** — 4 distinct translation display styles

#### Privacy & Security
- Zero network dependencies
- Zero analytics/telemetry
- Zero persistent screen data
- On-device only translation (Apple Translation Framework)
- Local-only configuration storage
- App Sandbox compliant
- Hardened runtime, notarized build

#### Developer Experience
- Swift 6.0 with strict concurrency
- `swift-dependencies` for testable architecture
- `swift-custom-dump` for readable test failures
- DocC-ready public API documentation
- Comprehensive inline documentation

### Infrastructure
- Swift Package Manager manifest with 3 targets (Core, UI, Keyboard)
- Xcode project with iOS 18.0+ deployment target
- Entitlements: App Groups, Background Processing
- Info.plist with privacy descriptions
- ExportOptions.plist for App Store distribution

### Documentation
- README.md — Complete setup and usage guide
- ARCHITECTURE.md — System diagrams and component details
- CONTRIBUTING.md — Development guidelines
- PRIVACY_POLICY.md — App Store compliant privacy policy
- CHANGELOG.md — This file
- LICENSES.md — Dependency licenses
- Inline DocC comments on all public APIs

---

## [Unreleased] - Upcoming

### Planned
- Keyboard Extension target (UIKeyboard)
- Action Extension target (UIAction)
- Broadcast Upload Extension target
- Shortcuts / App Intents integration
- Translation history (local, optional)
- Widget for quick toggle
- WatchOS companion app
- VisionOS support (visionOS 2.0+)
- Custom CoreML model support for unsupported languages
- Export translations (JSON/CSV)
- Sync configuration via iCloud (opt-in)

---

## Versioning Policy

- **Major** (X.0.0): Breaking API changes, architecture overhaul
- **Minor** (0.X.0): New features, backward compatible
- **Patch** (0.0.X): Bug fixes, performance, documentation

Pre-1.0 versions may have breaking changes in minor versions.

---

## Release Checklist

Before each release:
- [ ] Update version in `Package.swift` and `Info.plist`
- [ ] Update `CHANGELOG.md`
- [ ] Run full test suite (`swift test`)
- [ ] Build release archive in Xcode
- [ ] Test on physical device with extensions
- [ ] Verify App Store Connect upload
- [ ] Create git tag: `git tag -a X.Y.Z -m "Release X.Y.Z"`
- [ ] Push tag: `git push origin X.Y.Z`
- [ ] GitHub Release with notes from CHANGELOG