# RussianLocalizer — Системный переводчик для iOS/macOS

Полностью локальный, приватный системный переводчик. Весь текст на экране — на русском. Мгновенно. Невидимо для глаза.

[![iOS](https://img.shields.io/badge/iOS-18.0%2B-blue.svg)](https://developer.apple.com/ios/)
[![macOS](https://img.shields.io/badge/macOS-15.0%2B-blue.svg)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSES.md)
[![Privacy](https://img.shields.io/badge/Privacy-First-purple.svg)](PRIVACY_POLICY.md)

---

## 🎯 Возможности

| Возможность | Описание |
|-------------|----------|
| **Универсальное покрытие** | Telegram, WhatsApp, Safari, Chrome, игры, системные меню — везде, где есть текст |
| **Два движка извлечения** | Accessibility API (основной) + Vision OCR (fallback для игр/веб-вью) |
| **On-device перевод** | Apple Translation Framework — никакие данные не покидают устройство |
| **Мгновенно** | <100мс задержки, 60fps оверлеи, без мерцаний |
| **4 стиля наложения** | Inline, Tooltip, Sidebar, Minimal |
| **Приватность first** | Zero network, zero telemetry, zero cloud |

---

## 🏗 Архитектура

```
┌─────────────────────────────────────────────────────────────┐
│                      LocalizerOrchestrator                   │
├─────────────────────────────────────────────────────────────┤
│  ┌─────────────────┐    ┌─────────────────┐                │
│  │AccessibilityExtractor│  │ VisionOCRExtractor │            │
│  │  (UI hierarchy + clipboard + keyboard)    │            │
│  └────────┬──────────┘    └────────┬──────────┘            │
│           │                        │                        │
│           └───────────┬────────────┘                        │
│                       ▼                                      │
│              ┌─────────────────┐                            │
│              │ OnDeviceTranslator │  (Apple Translation)   │
│              │  - Session pooling                             │
│              │  - LRU cache (2000 entries)                    │
│              │  - Concurrent batch (4)                        │
│              │  - Progress streaming                          │
│              └────────┬──────────┘                            │
│                       ▼                                      │
│              ┌─────────────────┐                            │
│              │ OverlayController │  (SwiftUI, Metal)       │
│              │  - 4 styles: inline/tooltip/sidebar/minimal  │
│              │  - 60fps, touch forwarding                    │
│              └─────────────────┘                            │
└─────────────────────────────────────────────────────────────┘
```

### Таргеты (5 в одном Xcode проекте)

| Таргет | Назначение |
|--------|------------|
| `RussianLocalizer` | Main App (SwiftUI, SwiftData) |
| `RussianLocalizerCore` | Shared Framework (iOS/macOS/visionOS) |
| `RussianLocalizerKeyboard` | Keyboard Extension (system-wide) |
| `RussianLocalizerSafari` | Safari Web Extension (Manifest V3) |
| `RussianLocalizerNativeHost` | Native Messaging Host (CLI) |

---

## ⚙️ Настройки (6 опций)

```swift
struct LocalizerConfiguration {
    var isEnabled: Bool = true                    // Главный тумблер
    var targetLanguage: TargetLanguage = .russian // 8 языков
    var translationMode: TranslationMode = .auto  // auto / demand / hybrid
    var overlayStyle: OverlayStyle = .inline      // 4 стиля
    var performanceMode: PerformanceMode = .balanced // power / balanced / quality
    var excludedApps: Set<String> = []            // Bundle ID исключений
    var minConfidence: Float = 0.7                // Порог OCR
    var translationDelay: TimeInterval = 0.3      // Дебаунс
}
```

### Языки
🇷🇺 Русский · 🇺🇸 English · 🇪🇸 Español · 🇫🇷 Français · 🇩🇪 Deutsch · 🇨🇳 中文 · 🇯🇵 日本語 · 🇰🇷 한국어

### Режимы перевода
| Режим | Иконка | Описание |
|-------|--------|----------|
| `auto` | 🪄 | Переводит всё сразу, постоянно |
| `demand` | 👆 | Переводит по тапу/жесту |
| `hybrid` | 📱 | Авто для веба, тап для приложений |

### Стили наложения
| Стиль | Визуал | Кейс |
|-------|--------|------|
| `inline` | Текст заменяется на месте | Чтение статей, чатов |
| `tooltip` | Перевод при наведении/долгом тапе | Изучение языка |
| `sidebar` | Панель сбоку | Работа с документами |
| `minimal` | Иконка 💬, тап — развернуть | Минимализм, игры |

### Производительность
| Режим | Интервал | OCR Level | Батарея |
|-------|----------|-----------|---------|
| `powerSave` | 2.0с | fast (v1) | 🟢🟢🟢 |
| `balanced` | 0.5с | fast (v2) | 🟢🟢⚪ |
| `quality` | 0.2с | accurate (v3) | 🟢⚪⚪ |

---

## 🚀 Быстрый старт

### Xcode (рекомендуется)

```bash
# 1. Клонируйте
git clone https://github.com/russianlocalizer/RussianLocalizer.git
cd RussianLocalizer

# 2. Откройте
open RussianLocalizer.xcodeproj

# 3. Настройте Signing & Capabilities для ВСЕХ 5 таргетов:
#    - Team: ваш Apple Developer Team
#    - App Groups: group.com.russianlocalizer
#    - Background Modes → Processing

# 4. Запустите на УСТРОЙСТВЕ (Cmd+R)
#    Симулятор НЕ поддерживает Screen Recording / Extensions
```

### Swift Package Manager

```bash
# Сборка релиза
swift build -c release

# Тесты
swift test

# Форматирование
swift format --in-place --recursive .
```

### xcodebuild (CI/CD)

```bash
# Debug
xcodebuild -scheme RussianLocalizer -configuration Debug \
  -destination 'platform=iOS,name=iPhone 16' build

# Release Archive
xcodebuild -scheme RussianLocalizer -configuration Release \
  -archivePath build/RussianLocalizer.xcarchive \
  -destination 'generic/platform=iOS' archive

# Export IPA
xcodebuild -exportArchive \
  -archivePath build/RussianLocalizer.xcarchive \
  -exportPath build/export \
  -exportOptionsPlist ExportOptions.plist
```

---

## 🔧 Настройка расширений (для полного функционала)

Все таргеты уже созданы в проекте. Нужно только настроить подпись:

### 1. Keyboard Extension (`RussianLocalizerKeyboard`)
- **Bundle ID**: `com.russianlocalizer.keyboard`
- **NSExtensionPointIdentifier**: `com.apple.keyboard-service`
- **App Groups**: `group.com.russianlocalizer`
- **Entitlements**: `com.apple.security.application-groups`

### 2. Safari Web Extension (`RussianLocalizerSafari`)
- **Bundle ID**: `com.russianlocalizer.safari`
- **NSExtensionPointIdentifier**: `com.apple.Safari.web-extension`
- **Manifest V3** с native messaging
- **App Groups**: `group.com.russianlocalizer`

### 3. Native Messaging Host (`RussianLocalizerNativeHost`)
```bash
# Сборка и установка
cd Scripts
./build_native_host.sh release
./install_native_host.sh

# Удаление
./uninstall_native_host.sh
```
Манифест ставится в `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/`
и Safari bundle.

### 4. App Groups (обязательно для всех таргетов)
1. Apple Developer Portal → Identifiers → Add App Group: `group.com.russianlocalizer`
2. Xcode → Signing & Capabilities → + App Groups → `group.com.russianlocalizer`
3. Повторить для всех 5 таргетов

---

## 📦 Структура проекта

```
RussianLocalizer/
├── Package.swift                    # SPM manifest
├── README.md                        # This file
├── ARCHITECTURE.md                  # System architecture deep-dive
├── CONTRIBUTING.md                  # Contribution guide
├── PRIVACY_POLICY.md                # Privacy policy (App Store)
├── CHANGELOG.md                     # Version history
├── LICENSES.md                      # All licenses
├── RussianLocalizer.xcodeproj/      # Xcode project (5 targets)
├── Configs/
│   ├── Common.xcconfig              # Shared build settings
│   ├── Debug.xcconfig               # Debug config
│   └── Release.xcconfig             # Release config
├── Resources/
│   ├── Info.plist                   # App config + privacy strings
│   ├── RussianLocalizer.entitlements
│   ├── Assets.xcassets/             # App icons (31 sizes), colors
│   ├── LaunchScreen.storyboard
│   └── Settings.bundle/             # Settings + licenses
├── Scripts/
│   ├── build_native_host.sh         # Build native host
│   ├── install_native_host.sh       # Install manifests
│   └── uninstall_native_host.sh
├── Sources/
│   ├── Core/                        # RussianLocalizerCore library
│   │   ├── Models/
│   │   │   ├── Configuration.swift  # LocalizerConfiguration + enums
│   │   │   ├── TextElement.swift    # TextElement, ScreenTextSnapshot
│   │   │   └── TranslationRecord.swift # SwiftData model
│   │   ├── Protocols/
│   │   │   └── Services.swift       # All protocol definitions
│   │   ├── Services/
│   │   │   ├── AccessibilityTextExtractor.swift # UI + clipboard + keyboard
│   │   │   ├── VisionOCRExtractor.swift         # ReplayKit + Vision + Metal
│   │   │   ├── OnDeviceTranslator.swift         # Apple Translation + cache + batch
│   │   │   ├── OverlayController.swift          # SwiftUI overlays (4 styles)
│   │   │   ├── ConfigurationStore.swift         # App Groups + Darwin notifications
│   │   │   ├── PermissionManager.swift          # iOS permissions
│   │   │   ├── LocalizerOrchestrator.swift      # Actor-based coordination
│   │   │   └── DarwinNotificationCenter.swift   # IPC
│   │   └── Extensions/
│   │       └── Dependencies.swift   # Dependency injection
│   ├── UI/                          # RussianLocalizerUI library
│   │   ├── ViewModels/
│   │   │   └── MainViewModel.swift
│   │   └── Views/
│   │       ├── MainView.swift
│   │       ├── SettingsView.swift
│   │       ├── OnboardingView.swift
│   │       ├── PermissionsView.swift
│   │       ├── TranslationHistoryView.swift
│   │       ├── ExcludedAppsView.swift
│   │       ├── AboutView.swift
│   │       └── RussianLocalizerApp.swift
│   ├── Keyboard/                    # RussianLocalizerKeyboard target
│   │   ├── Sources/
│   │   │   ├── KeyboardViewController.swift
│   │   │   ├── KeyboardView.swift
│   │   │   └── TranslationToolbar.swift
│   │   └── Resources/
│   ├── Safari/                      # RussianLocalizerSafari target
│   │   ├── Resources/
│   │   │   ├── manifest.json
│   │   │   ├── content.js
│   │   │   ├── background.js
│   │   │   ├── popup/
│   │   │   └── options/
│   │   └── Sources/
│   └── NativeHost/                  # RussianLocalizerNativeHost target
│       ├── main.swift               # CLI entry point
│       └── Resources/
├── Tests/
│   ├── Unit/                        # 8 service test suites
│   ├── Integration/                 # Pipeline + extension tests
│   ├── UI/                          # XCUITest
│   ├── Performance/                 # Benchmarks
│   ├── Mocks/                       # Mock implementations
│   └── TestHelpers/
└── Screenshots/                     # App Store screenshots
```

---

## 🔒 Приватность

- **Никакой сети** — перевод только на устройстве (Apple Translation / CoreML)
- **Никаких логов** — `os_log` только для отладки, в релизе отключён
- **Никакой телеметрии** — даже анонимной
- **Никакого хранения** — снимки экрана не сохраняются, только в памяти на секунды
- **Open Source** — проверьте код: [GitHub](https://github.com/russianlocalizer/RussianLocalizer)

Полная политика: [PRIVACY_POLICY.md](PRIVACY_POLICY.md)

---

## 🛠 Расширение

### Добавить язык
```swift
// Sources/Core/Models/Configuration.swift
public enum TargetLanguage: String, Codable, CaseIterable, Sendable {
    // ... existing ...
    case portuguese = "pt"
    case italian = "it"
    // Translation Framework поддерживает 20+ языков
}
```

### Кастомная модель (CoreML)
```swift
// Заменить OnDeviceTranslator на CoreMLTranslator
public final class CustomTranslator: Translator {
    // Загрузить .mlmodelc (mBART, MarianMT, NLLB)
    // Реализовать translate/translateBatch
}
```

---

## ⚠️ Ограничения iOS и обходы

| Ограничение | Решение в RussianLocalizer |
|-------------|--------------------------|
| Песочница — нет доступа к чужому UI | In-app Accessibility + Keyboard Extension + Action Extension + Safari Extension |
| Нельзя читать экран без ReplayKit | Vision OCR + Screen Recording (user-initiated broadcast) |
| Нельзя рисовать поверх других приложений | Оверлей в собственном UIWindow (.alert+100), touch forwarding |
| Фоновые задачи ограничены | Processing background mode + эффективный скан |

---

## 📄 Лицензия

MIT — делайте что хотите, но сохраняйте приватность пользователей.

См. [LICENSES.md](LICENSES.md) для лицензий зависимостей.

---

## 🤝 Участие

Приветствуются PR с:
- Исправлениями багов
- Новыми языками/моделями
- Улучшениями производительности
- Документацией
- Тестами

См. [CONTRIBUTING.md](CONTRIBUTING.md)

---

## 📞 Поддержка

- **Issues:** [GitHub Issues](https://github.com/russianlocalizer/RussianLocalizer/issues)
- **Discussions:** [GitHub Discussions](https://github.com/russianlocalizer/RussianLocalizer/discussions)
- **Email:** support@russianlocalizer.app
- **Privacy:** privacy@russianlocalizer.app

---

## 🙏 Благодарности

- [Point-Free](https://pointfree.co) — `swift-dependencies`, `swift-custom-dump`, `swift-snapshot-testing`
- Apple — Translation Framework, Vision, ReplayKit, Metal
- Сообщество Swift — вдохновение и инструменты

---

<div align="center">

**Сделано для тех, кто хочет читать всё на родном языке. Без компромиссов.**

⭐ Star us on GitHub if you find this useful!

</div>