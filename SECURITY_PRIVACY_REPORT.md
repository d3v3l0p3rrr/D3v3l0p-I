# RussianLocalizer Security & Privacy Review Report

**Date:** 2026-12-04  
**Scope:** Complete codebase at `/workspace/app/RussianLocalizer`  
**Reviewer:** Security/Privacy Engineer  

---

## Executive Summary

**Overall Assessment: STRONG PRIVACY POSTURE** — The codebase genuinely implements local-first, zero-network architecture as claimed. No runtime network calls exist in Swift code. However, several **CRITICAL** and **HIGH** issues require remediation before release.

| Severity | Count |
|----------|-------|
| CRITICAL | 3 |
| HIGH | 5 |
| MEDIUM | 8 |
| LOW | 6 |

---

## 1. DATA PRIVACY

### 1.1 Zero Network Claim — VERIFIED ✅
**Files checked:** All Swift sources in `Sources/`  
**Finding:** Zero `URLSession`, `URLRequest`, `Network`, `NWConnection`, or socket usage in any Swift file. Translation uses Apple Translation Framework exclusively (on-device). OCR uses Vision Framework (on-device). 

**Exception:** `AboutView.swift` contains hardcoded GitHub URLs for `Link` buttons (lines 65, 69, 73, 77) — these are user-initiated external links, not automatic network calls.

### 1.2 Translation Model Downloads — LOCAL (Apple Framework) ✅
**File:** `OnDeviceTranslator.swift` (lines 248-254)  
Uses `TranslationSession.Configuration` with `Locale.Language` — models downloaded/managed by iOS system, not app. `session.prepare()` triggers system-managed download. **No app-controlled model fetching.**

### 1.3 User Data Persistence

| Storage | Content | Encryption | Risk |
|---------|---------|------------|------|
| `UserDefaults(suiteName: "group.com.russianlocalizer")` | Configuration (6 settings), keyboard layout, shared text bridge | iOS Data Protection (Class: `NSFileProtectionCompleteUntilFirstUserAuthentication` by default) | **MEDIUM** — App Group accessible by all 5 targets |
| `SwiftData (TranslationRecord)` | Translation history (original + translated text, source app, timestamps) | iOS Data Protection | **HIGH** — **Enabled by default in `RussianLocalizerApp.swift:14`**, stores PII (translated text content) |
| Keychain | Declared in entitlements (`$(AppIdentifierPrefix)com.russianlocalizer.shared`) | Hardware-backed | **LOW** — **Not actually used** (no Keychain API calls found) |
| iCloud | Declared in entitlements (`iCloud.com.russianlocalizer`, `CloudDocuments`) | — | **CRITICAL** — **Entitlements present but PRIVACY_POLICY.md claims "Nothing (disabled)"** |

### 1.4 Clipboard Access
**Files:** 
- `AccessibilityTextExtractor.swift:230-232` — Polls `UIPasteboard.general.string` every scan interval (0.2-2.0s)
- `KeyboardViewController.swift:354-382` — Reads clipboard on user action (`translateClipboardContent`)

**Risk:** **MEDIUM** — Continuous clipboard polling in background extracts ALL clipboard content (passwords, tokens, PII). No user consent per-read. **Remediation:** Add opt-in setting, reduce frequency, or remove polling entirely.

### 1.5 Screen Recording Data Handling
**File:** `VisionOCRExtractor.swift`  
- Receives `CVPixelBuffer` frames from Broadcast Upload Extension via `receiveFrame()` (line 107)
- Processes via Vision OCR on-device (Metal-accelerated)
- Frames discarded after processing — **no persistence**
- **GOOD:** User initiates/stops via Control Center (ReplayKit)

---

## 2. ENTITLEMENTS & SANDBOX

### 2.1 App Groups Configuration — ALL 5 TARGETS
| Target | Entitlements File | App Group | iCloud | Network |
|--------|-------------------|-----------|--------|---------|
| Main App | `Resources/RussianLocalizer.entitlements` | ✅ `group.com.russianlocalizer` | ✅ `iCloud.com.russianlocalizer` + `CloudDocuments` | ❌ |
| Keyboard (RLK) | `Sources/RussianLocalizerKeyboard/Resources/Keyboard.entitlements` | ✅ | ✅ | ⚠️ `networkextension` + `multicast` |
| Keyboard (dup) | `Sources/Keyboard/Resources/Keyboard.entitlements` | ✅ | ✅ | ⚠️ `networkextension` + `multicast` |
| Safari Ext | `Sources/RussianLocalizerSafari/Resources/SafariExtension.entitlements` | ✅ | ✅ | ❌ |
| Native Host | `Sources/RussianLocalizerNativeHost/Resources/NativeHost.entitlements` | ✅ | ✅ | ❌ |

### 2.2 CRITICAL: iCloud Entitlements Present But Unused
**Files:** All 5 entitlements files (lines 11-14, 21-28)  
**Issue:** `com.apple.developer.icloud-container-identifiers`, `com.apple.developer.icloud-services`, `com.apple.developer.ubiquity-container-identifiers` declared in ALL targets.  
**PRIVACY_POLICY.md (line 107):** Claims "iCloud: Nothing (disabled)"  
**Contradiction:** Entitlements enable iCloud sync capability. App Store review will flag this mismatch.

### 2.3 CRITICAL: Keyboard Network Entitlements
**Files:** `Sources/RussianLocalizerKeyboard/Resources/Keyboard.entitlements:16-19` and `Sources/Keyboard/Resources/Keyboard.entitlements:16-19`  
**Entitlements:** `com.apple.developer.networking.networkextension` + `com.apple.developer.networking.multicast`  
**Comment:** "Network access for potential cloud fallback (requires user permission)"  
**Issue:** 
- Keyboard extensions run in **restricted sandbox** — network entitlements require special Apple approval
- "Potential cloud fallback" contradicts zero-network claim
- No network code exists — entitlements are dead code but expand attack surface
- **Remediation:** Remove unless justified with Apple

### 2.4 Safari Extension ATS Bypass
**File:** `SafariExtension/Resources/Info.plist:34-38`  
```xml
<key>NSAppTransportSecurity</key>
<dict>
    <key>NSAllowsArbitraryLoads</key>
    <true/>
</dict>
```
**Risk:** **HIGH** — Disables ATS for Safari Web Extension. Allows HTTP connections. No network code uses this, but entitlement exists. **Remediation:** Remove or restrict to specific domains.

### 2.5 Native Host Sandbox
**File:** `Sources/RussianLocalizerNativeHost/Resources/NativeHost.entitlements`  
- Sandbox enabled ✅
- App Groups only ✅
- iCloud entitlements present ⚠️ (unneeded for native messaging host)
- **Comment line 15:** "Native messaging host doesn't need network access for local communication" — accurate

---

## 3. CODE INJECTION / SUPPLY CHAIN

### 3.1 Dependencies (Package.swift:18-21)
| Dependency | Version | Source | Runtime? | Risk |
|------------|---------|--------|----------|------|
| `swift-dependencies` | 1.4.0 | pointfreeco | **YES** (embedded in app binary) | LOW — MIT, no network, pure Swift |
| `swift-custom-dump` | 1.3.0 | pointfreeco | **TEST ONLY** | NONE — test target only |
| `swift-snapshot-testing` | 1.15.0 | pointfreeco | **TEST ONLY** | NONE — test target only |
| `SwiftFormat` | 0.54.0 | nicklockwood | **BUILD TOOL ONLY** | NONE — not linked |

**Assessment:** All dependencies are reputable, MIT-licensed, compile into binary (no dynamic loading). `swift-dependencies` used for DI — no reflection/injection risks.

### 3.2 Dynamic Code Loading — NONE ✅
No `dlopen`, `NSBundle` loading, `NSClassFromString`, or `performSelector` found.

### 3.3 Native Messaging Host Security
**Files:** 
- `Sources/RussianLocalizerNativeHost/main.swift` (625 lines)
- `SafariExtension/Sources/NativeMessagingHost.swift` (306 lines)
- `com.russianlocalizer.nativehost.json`

**Findings:**
1. **Main host (`main.swift`):** Robust implementation — length-prefixed JSON, 10MB max message, signal handlers, heartbeat, structured concurrency. **GOOD.**
2. **Safari host (`NativeMessagingHost.swift`):** Duplicate simpler implementation using `AnyCodable` type-erasure (lines 28-66). Uses `readabilityHandler` on stdin.
3. **Manifest (`com.russianlocalizer.nativehost.json:6-10`):** `allowed_origins` includes Safari, Chrome, Firefox extensions — **correctly scoped** to extension IDs.
4. **Risk:** Two separate native messaging host implementations — maintenance burden, inconsistent security. **Consolidate to one.**

---

## 4. PERMISSION HANDLING

### 4.1 Accessibility Permission
**File:** `PermissionManager.swift:10-22, 35-46`  
**Issue:** `accessibilityStatus` returns `.granted` if **any** accessibility feature is running (VoiceOver, Switch Control, AssistiveTouch) — **false positives**. Does not actually verify *this app's* accessibility permission.
- iOS has no direct API to check keyboard extension enablement
- Current heuristic is unreliable
- **Remediation:** Use `UIAccessibility.isVoiceOverRunning` only as hint; rely on try/catch when accessing AX APIs

### 4.2 Screen Recording Permission
**File:** `PermissionManager.swift:24-33, 48-69`  
Uses `RPScreenRecorder.shared().isAvailable` — returns true if *system* allows screen recording generally, not if *this app* has permission.
- `requestScreenCapturePermission()` calls `startCapture` then immediately `stopCapture` — **correct pattern** for permission prompt
- **GOOD:** Minimal scope — stops immediately after permission grant

### 4.3 User Consent Flows
**Files:** `PermissionsView.swift`, `SettingsView.swift`  
- Clear explanations for each permission
- "Continue without optional" for screen recording
- Settings link to system preferences
- **GOOD:** No dark patterns, transparent purpose strings in Info.plist

---

## 5. DATA LEAKAGE

### 5.1 Logging — PII Exposure Risk
**Pattern:** `logger.debug("Translated: \(trimmed.prefix(50))... → \(translated.prefix(50))...")` (OnDeviceTranslator.swift:50)
- Logs **original text + translation** (up to 50 chars each)
- `os.log` with `subsystem: "com.russianlocalizer"` — **visible in Console.app, syslog, device logs**
- **Risk:** **HIGH** — Translated text (passwords, messages, PII) written to system logs
- **Remediation:** Use `logger.trace` (not collected by default) or remove text content from logs

**Other instances:**
- `AccessibilityTextExtractor.swift:155` — `continuation.yield` with snapshot (includes sourceApp)
- `VisionOCRExtractor.swift:302` — Metrics only (counts, timing) — **SAFE**

### 5.2 Crash Reporting — NONE ✅
No third-party crash SDKs (Sentry, Crashlytics, etc.). Relies on Apple's built-in crash reports (user-consented).

### 5.3 Analytics — NONE ✅
No analytics code found. `PRIVACY_POLICY.md` claim verified.

### 5.4 SwiftData Translation History — ENABLED BY DEFAULT
**Files:** 
- `RussianLocalizerApp.swift:12-20` — Creates `ModelContainer` with `isStoredInMemoryOnly: false` at app launch
- `TranslationHistoryView.swift` — Full CRUD UI for history
- **No user consent** before enabling — history records created implicitly

**Risk:** **HIGH** — Stores original text, translated text, source app, timestamps. This IS personal data (messages, passwords, emails translated). GDPR/CCPA applies.

---

## DETAILED FINDINGS BY SEVERITY

---

### 🔴 CRITICAL (Must Fix Before Release)

#### C1: iCloud Entitlements Contradict Privacy Policy
**Files:** All 5 `.entitlements` files (lines 11-14, 21-28)  
**Issue:** `com.apple.developer.icloud-container-identifiers`, `com.apple.developer.icloud-services`, `com.apple.developer.ubiquity-container-identifiers` declared but `PRIVACY_POLICY.md:107` claims "iCloud: Nothing (disabled)"  
**Impact:** App Store rejection; user trust violation; potential unintended sync  
**Remediation:** Remove all iCloud entitlements from all targets OR implement iCloud sync and update privacy policy

#### C2: Keyboard Extension Network Entitlements
**Files:** `Sources/RussianLocalizerKeyboard/Resources/Keyboard.entitlements:16-19`, `Sources/Keyboard/Resources/Keyboard.entitlements:16-19`  
**Issue:** `com.apple.developer.networking.networkextension` + `multicast` for "potential cloud fallback" — no code uses this  
**Impact:** Expanded attack surface; Apple may reject keyboard extension; contradicts zero-network claim  
**Remediation:** Remove network entitlements from keyboard targets

#### C3: SwiftData Translation History Enabled By Default Without Consent
**Files:** `RussianLocalizerApp.swift:12-20`, `TranslationHistoryView.swift`  
**Issue:** Persistent `ModelContainer` created at launch; stores original + translated text (PII)  
**Impact:** GDPR/CCPA non-compliance; unauthorized personal data processing  
**Remediation:** Make history opt-in (disabled by default); add clear toggle in Settings; purge on opt-out

---

### 🟠 HIGH (Fix Before Release)

#### H1: Logging Exposes Translated Text to System Logs
**File:** `OnDeviceTranslator.swift:50`  
```swift
logger.debug("Translated: \(trimmed.prefix(50))... → \(translated.prefix(50))...")
```
**Remediation:** Change to `logger.trace` or log only metadata (length, language pair, latency)

#### H2: Safari Extension ATS Disabled
**File:** `SafariExtension/Resources/Info.plist:34-38`  
**Remediation:** Remove `NSAllowsArbitraryLoads` or restrict to specific domains

#### H3: Clipboard Polling Without User Consent
**File:** `AccessibilityTextExtractor.swift:117-124, 230-232`  
Polls `UIPasteboard.general.string` every 0.2-2.0s in background  
**Remediation:** Add "Monitor Clipboard" toggle in Settings (default OFF); or remove polling, keep only user-initiated

#### H4: Accessibility Permission Check Returns False Positives
**File:** `PermissionManager.swift:10-22`  
Returns `.granted` if VoiceOver/SwitchControl/AssistiveTouch running — not app-specific  
**Remediation:** Implement proper check via AX API try/catch; document limitation

#### H5: Duplicate Native Messaging Host Implementations
**Files:** `Sources/RussianLocalizerNativeHost/main.swift`, `SafariExtension/Sources/NativeMessagingHost.swift`  
Two different protocol implementations — inconsistent security, maintenance burden  
**Remediation:** Consolidate to single implementation (prefer `main.swift`)

---

### 🟡 MEDIUM (Fix Soon)

#### M1: App Group Accessible by 5 Targets — Over-Privileged
**File:** `ConfigurationStoreImpl.swift:22` — `UserDefaults(suiteName: "group.com.russianlocalizer")`  
All targets (main, keyboard×2, Safari, native host) share same App Group. Keyboard extension doesn't need config write access.  
**Remediation:** Separate App Groups: `group.com.russianlocalizer.config` (read-only for extensions), `group.com.russianlocalizer.keyboard` (keyboard↔main bridge)

#### M2: Keychain Access Group Declared But Unused
**File:** `Resources/RussianLocalizer.entitlements:17-20`  
`keychain-access-groups` with `$(AppIdentifierPrefix)com.russianlocalizer.shared` — no Keychain API calls found  
**Remediation:** Remove unused entitlement

#### M3: Darwin Notifications — Unencrypted IPC
**File:** `DarwinNotificationCenter.swift` — `CFNotificationCenterPostNotification` with userInfo dictionary  
Configuration changes and translation requests broadcast to all processes in App Group. No authentication/encryption.  
**Risk:** Low (local-only, same App Group), but could be spoofed by malicious app with same group ID (impossible without Apple cert)  
**Remediation:** Acceptable for local IPC; document assumption

#### M4: Translation Cache No Size Limit Enforcement Persistence
**File:** `OnDeviceTranslator.swift:278-326` — `TranslationCache` actor with `maxSize: 2000` but in-memory only  
Cache lost on app restart — acceptable, but 2000 entries × ~100 chars = ~200KB text in memory (PII)  
**Remediation:** Add cache clearing on app background/termination; consider encryption if persisted

#### M5: Broadcast Extension Frame Handling — No Validation
**File:** `VisionOCRExtractor.swift:107-111` — `receiveFrame` accepts any `CVPixelBuffer`  
Called from Broadcast Upload Extension. No validation of buffer format/origin.  
**Remediation:** Validate `CVPixelBuffer` format (32BGRA, expected dimensions)

#### M6: Keyboard Extension Reads `textDocumentProxy.documentContextBeforeInput/AfterInput`
**File:** `KeyboardViewController.swift:223-224`  
Reads surrounding text context — may capture passwords if text field not `secureTextEntry`  
**Remediation:** Document; consider filtering known sensitive field types

#### M7: Native Host Manifest Allows 3 Browser Extension Origins
**File:** `com.russianlocalizer.nativehost.json:6-10`  
Chrome/Firefox extensions listed but not implemented  
**Remediation:** Remove unused origins or implement

#### M8: `NSLocalNetworkUsageDescription` Claims "Not Used" But Local Network Entitlement Absent
**File:** `Resources/Info.plist:47-48` — Description says "Не используется. Перевод полностью локальный."  
No `com.apple.developer.networking.localnetwork` entitlement — consistent but description unnecessary  
**Remediation:** Remove key or keep for transparency

---

### 🟢 LOW (Nice to Have)

#### L1: Duplicate Keyboard Extension Targets
**Paths:** `Sources/RussianLocalizerKeyboard/` and `Sources/Keyboard/` — identical entitlements, likely duplicate  
**Remediation:** Remove unused target

#### L2: `TranslationRecord` SwiftData Model Defined But Never Written
**File:** `TranslationRecord.swift` — `@Model` class with no `modelContext.insert` calls  
**Remediation:** Remove if history feature abandoned; or implement writes

#### L3: `com.russianlocalizer.nativehost.json` Hardcoded Path
**Line 4:** `"path": "/Applications/RussianLocalizer.app/Contents/Helpers/RussianLocalizerNativeHost"`  
macOS-specific; won't work on iOS  
**Remediation:** Use build-time variable or separate manifests per platform

#### L4: Native Host Heartbeat Every 30s
**File:** `main.swift:156, 223` — Sends ping every 30s even if idle  
**Remediation:** Configurable interval; stop if no pending requests

#### L5: Vision OCR Languages Hardcoded per Performance Mode
**File:** `VisionOCRExtractor.swift:323-344` — Language arrays fixed per mode  
**Remediation:** Make configurable; respect `configuration.targetLanguage`

#### L6: No App Transport Security in Main App Info.plist
**File:** `Resources/Info.plist` — No `NSAppTransportSecurity` key (defaults to secure)  
**Remediation:** Explicitly set `NSAllowsArbitraryLoads = false` for clarity

---

## REMEDIATION PRIORITY ROADMAP

### Phase 1: Pre-Release Blockers (Week 1)
1. **C1** — Remove iCloud entitlements from all 5 targets
2. **C2** — Remove keyboard network entitlements
3. **C3** — Make SwiftData history opt-in (default OFF)
4. **H1** — Fix logging (remove text content from debug logs)
5. **H2** — Remove Safari ATS bypass

### Phase 2: Privacy Hardening (Week 2)
6. **H3** — Add clipboard monitoring toggle (default OFF)
7. **H4** — Fix accessibility permission check
8. **H5** — Consolidate native messaging hosts
9. **M1** — Split App Groups by privilege
10. **M2** — Remove unused Keychain entitlement

### Phase 3: Defense in Depth (Week 3)
11. **M3-M8** — Address medium findings
12. **L1-L6** — Clean up low findings
13. Update `PRIVACY_POLICY.md` to match actual implementation
14. Add privacy nutrition labels for App Store

---

## COMPLIANCE CHECKLIST

| Regulation | Status | Gaps |
|------------|--------|------|
| **GDPR Art. 5** (Data minimization) | ⚠️ Partial | History enabled by default (C3); clipboard polling (H3) |
| **GDPR Art. 7** (Consent) | ❌ Fail | No consent for history (C3); no consent for clipboard (H3) |
| **GDPR Art. 25** (Privacy by design) | ✅ Pass | Local-first architecture |
| **GDPR Art. 32** (Security) | ⚠️ Partial | Logging PII (H1); over-privileged App Group (M1) |
| **CCPA** (Opt-out) | ⚠️ Partial | No "Do Not Sell" needed (no sale), but no deletion API for history |
| **ePrivacy** (Cookies/Storage) | ✅ Pass | No tracking |
| **App Store Guidelines** | ❌ Fail | iCloud entitlement mismatch (C1); keyboard network entitlement (C2); ATS bypass (H2) |

---

## VERIFICATION COMMANDS

```bash
# Verify no network calls in Swift sources
grep -r "URLSession\|URLRequest\|Network\|NWConnection" Sources/ --include="*.swift"

# Verify entitlements match policy
for f in **/*.entitlements; do echo "=== $f ==="; cat "$f"; done

# Verify SwiftData usage
grep -r "modelContext\.insert\|TranslationRecord(" Sources/ --include="*.swift"

# Verify logging safety
grep -r 'logger\.(debug|info|warning|error).*\(text\|translated\|original\)' Sources/ --include="*.swift"
```

---

## CONCLUSION

RussianLocalizer's **core architecture is genuinely privacy-preserving**: on-device translation, zero runtime network dependencies, no analytics, no third-party SDKs at runtime. The privacy claims in `PRIVACY_POLICY.md` are **mostly accurate** for the translation pipeline.

**However, three CRITICAL mismatches between code and policy must be resolved:**
1. iCloud entitlements declared but policy says disabled
2. Keyboard network entitlements for "cloud fallback" that doesn't exist
3. Translation history (SwiftData) enabled by default without consent — stores PII

**Fix these three, plus the HIGH logging/ATS/clipboard issues, and the app meets a high privacy standard suitable for App Store release.**