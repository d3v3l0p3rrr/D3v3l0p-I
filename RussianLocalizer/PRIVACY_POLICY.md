# RussianLocalizer — Privacy Policy

**Effective Date:** January 1, 2025  
**Last Updated:** January 1, 2025  
**Version:** 1.0

---

## Summary

RussianLocalizer is a **privacy-first** translation app. **No data leaves your device.** Ever.

- ✅ No network connections for translation
- ✅ No analytics or telemetry
- ✅ No user accounts or tracking
- ✅ No cloud storage
- ✅ No third-party SDKs
- ✅ Open source — verify yourself

---

## Data We Process

### On-Device Only

| Data Type | Purpose | Retention |
|-----------|---------|-----------|
| Screen text (via Accessibility/OCR) | Translate to target language | Memory only, milliseconds |
| Translated text | Display overlay | Memory only, until dismissed |
| App configuration | Remember your settings | UserDefaults (local, encrypted by iOS) |
| Permission status | Know what features work | UserDefaults (local) |

### What We NEVER Collect

- ❌ Personal identifiers (name, email, device ID)
- ❌ Usage analytics or crash reports
- ❌ Translated content history
- ❌ App usage patterns
- ❌ Location data
- ❌ Contact data
- ❌ Clipboard history (only current item, in memory)
- ❌ Keystrokes (only text sent via keyboard extension, in memory)

---

## How Translation Works

### Apple Translation Framework (Primary)

- Uses Apple's **on-device** machine learning models
- Models downloaded by iOS system, not by us
- Runs entirely on Neural Engine / CPU
- **Zero bytes** sent to Apple or any server
- Supports 20+ languages offline

### Vision OCR (Fallback)

- Runs Apple's **on-device** Vision framework
- Text recognition happens locally
- Screen frames captured via ReplayKit (user-initiated)
- Frames processed in memory, immediately discarded

---

## Permissions

| Permission | Why Required | Data Accessed |
|------------|--------------|---------------|
| **Universal Access** (macOS) / **Accessibility** | Read text in apps | UI text elements in foreground app |
| **Screen Recording** | OCR for games/web views | Screen pixels (only during active recording) |

**You control both:** Grant/revoke anytime in System Settings.

---

## Extensions

### Keyboard Extension (RussianLocalizerKeyboard)

- Receives text you type
- Sends to main app via **App Groups** (local IPC)
- Translates locally, shows suggestions above keyboard
- **No network**, no cloud sync

### Action Extension (RussianLocalizerAction)

- Receives selected text from Share Sheet
- Translates locally
- Returns translation to you
- **No data persists** after dismissal

### Broadcast Extension

- Receives screen frames you choose to share
- Processes via Vision OCR locally
- **You start/stop** via Control Center

---

## Data Storage

| Storage | Content | Encryption |
|---------|---------|------------|
| UserDefaults | Configuration (6 settings) | iOS Data Protection |
| App Groups UserDefaults | Keyboard bridge (temp text) | iOS Data Protection |
| Keychain | Nothing | — |
| iCloud | Nothing (disabled) | — |
| Network | Nothing | — |

**No Core Data, no SQLite, no Realm, no Firebase, no CloudKit.**

---

## Third Parties

**Zero third-party code runs at runtime.**

Build-time dependencies (Swift Package Manager):
- `swift-dependencies` — Testing architecture (MIT)
- `swift-custom-dump` — Test diffing (MIT)

Both compile into app binary. No runtime network calls.

---

## Children's Privacy

RussianLocalizer does not knowingly collect data from children under 13 (or local equivalent). Since we collect **no personal data at all**, COPPA/GDPR-K compliance is inherent.

---

## Your Rights

Under GDPR, CCPA, and similar laws:

- **Access**: No personal data stored → nothing to access
- **Deletion**: No personal data stored → nothing to delete
- **Portability**: No personal data stored → nothing to export
- **Opt-out**: No tracking exists → already opted out
- **Restriction**: No processing of personal data

---

## Security

- **App Sandbox**: Enforced by iOS/macOS
- **Code Signing**: Apple notarized, hardened runtime
- **Entitlements**: Minimum required (App Groups only)
- **No Jailbreak Detection**: We trust the OS
- **No Anti-Debug**: Open for inspection

---

## Changes to This Policy

We may update this policy for:
- New iOS/macOS features
- App functionality changes
- Legal requirement changes

**We will never** add data collection retroactively.  
Version history in `CHANGELOG.md` and Git tags.

---

## Contact

**Data Protection Officer:** privacy@russianlocalizer.app  
**GitHub Issues:** https://github.com/russianlocalizer/RussianLocalizer/issues  
**Source Code:** https://github.com/russianlocalizer/RussianLocalizer

---

## Legal Basis (GDPR Art. 6)

| Processing | Basis |
|------------|-------|
| Text translation | Legitimate interest (user-initiated core function) |
| Configuration storage | Contract (user settings) |
| Permission handling | Legal obligation (OS requirements) |

No consent required — no personal data processed.

---

## International Transfers

**None.** All processing on your device in your jurisdiction.

---

## Retention

| Data | Retention |
|------|-----------|
| Screen text / translations | Milliseconds (memory only) |
| Configuration | Until app deleted or reset |
| Permission cache | Until OS revokes or app deleted |

---

## Compliance

- ✅ GDPR (EU)
- ✅ CCPA/CPRA (California)
- ✅ LGPD (Brazil)
- ✅ PIPL (China) — no data leaves device
- ✅ APP (Australia)
- ✅ COPPA (US Children) — no data collected
- ✅ ePrivacy Directive — no tracking cookies/storage

---

## Open Source Verification

**Full source code:** https://github.com/russianlocalizer/RussianLocalizer

You can:
1. Audit every line
2. Build yourself
3. Verify no network calls (Little Snort, Pi-hole, etc.)
4. Modify for your needs (MIT License)

---

**RussianLocalizer — Your text, your language, your device.**