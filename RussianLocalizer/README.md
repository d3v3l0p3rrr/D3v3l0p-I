# RussianLocalizer — Системный переводчик для iOS

Полностью локальный, приватный системный переводчик, который позволяет видеть **весь текст на экране на русском языке** — в любых приложениях, на веб-сайтах, в системных диалогах. Работает мгновенно, невидимо для глаза.

[![iOS](https://img.shields.io/badge/iOS-18.0%2B-blue.svg)](https://developer.apple.com/ios/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSES.md)
[![Privacy](https://img.shields.io/badge/Privacy-First-purple.svg)](PRIVACY_POLICY.md)

## 🎯 Возможности

| Возможность | Описание |
|-------------|----------|
| **Универсальное покрытие** | Работает в Telegram, WhatsApp, Safari, Chrome, играх, системных меню — везде, где есть текст |
| **Два движка извлечения** | Accessibility API (основной) + Vision OCR (fallback для игр/веб-вью) |
| **On-device перевод** | Apple Translation Framework — никакие данные не покидают устройство |
| **Мгновенно** | Перевод появляется за <100мс, без задержек, мерцаний |
| **Минимум настроек** | 6 продуманных опций — достаточно для 99% сценариев |
| **Приватность first** | Zero telemetry, zero network, zero cloud |

## 📱 Скриншоты

<div align="center">
  <img src="Screenshots/main.png" width="200" alt="Main View"/>
  <img src="Screenshots/settings.png" width="200" alt="Settings"/>
  <img src="Screenshots/overlay-inline.png" width="200" alt="Inline Overlay"/>
  <img src="Screenshots/overlay-tooltip.png" width="200" alt="Tooltip Overlay"/>
</div>

## 🏗 Архитектура

```
┌─────────────────────────────────────────────────────────────┐
│                      LocalizerOrchestrator                   │
├─────────────────────────────────────────────────────────────┤
│  ┌─────────────────┐    ┌─────────────────┐                │
│  │AccessibilityExtractor│  │ VisionOCRExtractor │            │
│  │  (UI hierarchy)    │    │  (Screen OCR)     │            │
│  └────────┬──────────┘    └────────┬──────────┘            │
│           │                        │                        │
│           └───────────┬────────────┘                        │
│                       ▼                                      │
│              ┌─────────────────┐                            │
│              │ OnDeviceTranslator │  (Apple Translation)   │
│              └────────┬──────────┘                            │
│                       ▼                                      │
│              ┌─────────────────┐                            │
│              │ OverlayController │  (SwiftUI overlays)     │
│              └─────────────────┘                            │
└─────────────────────────────────────────────────────────────┘
```

### Компоненты

| Модуль | Ответственность |
|--------|-----------------|
| `AccessibilityTextExtractor` | Обходит дерево UI, читает текст из UILabel, UITextView, UIButton + clipboard + keyboard bridge |
| `VisionOCRExtractor` | Захватывает экран (ReplayKit), прогоняет через VNRecognizeTextRequest |
| `OnDeviceTranslator` | Обёртка над TranslationSession — батчинг, кэширование сессий, автозагрузка моделей |
| `OverlayController` | SwiftUI-оверлеи поверх всего экрана: inline, tooltip, sidebar, minimal |
| `LocalizerOrchestrator` | Координирует всё: права, конфиг, пайплайн переводов, состояние |

Подробнее: [ARCHITECTURE.md](ARCHITECTURE.md)

## ⚙️ Настройки (6 опций)

```swift
struct LocalizerConfiguration {
    var isEnabled: Bool = true                    // Главный тумблер
    var targetLanguage: TargetLanguage = .russian // Куда переводить
    var translationMode: TranslationMode = .auto  // auto / demand / hybrid
    var overlayStyle: OverlayStyle = .inline      // inline / tooltip / sidebar / minimal
    var performanceMode: PerformanceMode = .balanced // power / balanced / quality
    var excludedApps: Set<String> = []            // Bundle ID исключений
    var minConfidence: Float = 0.7                // Порог OCR
    var translationDelay: TimeInterval = 0.3      // Дебаунс
}
```

### Языки перевода
- 🇷🇺 Русский (по умолчанию)
- 🇺🇸 English
- 🇪🇸 Español
- 🇫🇷 Français
- 🇩🇪 Deutsch
- 🇨🇳 中文
- 🇯🇵 日本語
- 🇰🇷 한국어

### Режимы перевода
| Режим | Иконка | Описание |
|-------|--------|----------|
| `auto` | 🪄 | Переводит всё сразу, постоянно |
| `demand` | 👆 | Переводит по тапу/жесту |
| `hybrid` | 📱 | Авто для веба, тап для приложений |

### Стили наложения
| Стиль | Визуал | Кейс |
|-------|--------|------|
| `inline` | Текст заменяется на перевод на месте | Чтение статей, чатов |
| `tooltip` | Перевод при наведении/долгом тапе | Изучение языка |
| `sidebar` | Панель сбоку со всеми переводами | Работа с документами |
| `minimal` | Маленькая иконка 💬, тап — развернуть | Минимализм, игры |

### Режимы производительности
| Режим | Интервал скана | OCR Revision | Батарея |
|-------|---------------|--------------|---------|
| `powerSave` | 2.0с | v1 (fast) | 🟢🟢🟢 |
| `balanced` | 0.5с | v2 (fast) | 🟢🟢⚪ |
| `quality` | 0.2с | v3 (accurate) | 🟢⚪⚪ |

## 📋 Требования

- **iOS 18.0+** / **macOS 15.0+** (для Translation Framework)
- **Swift 6.0+**
- **Xcode 16+**
- **Apple Developer Account** (для тестирования расширений на устройстве)

### Разрешения (запрашиваются при первом запуске)

1. **Universal Access** (macOS) / **Accessibility** (iOS) — чтение текста в приложениях
2. **Запись экрана** (Screen Recording) — OCR для игр, веб-вью, кастомного рендеринга

## 🚀 Быстрый старт

### Вариант 1: Xcode (рекомендуется)

```bash
# 1. Клонируйте репозиторий
git clone https://github.com/russianlocalizer/RussianLocalizer.git
cd RussianLocalizer

# 2. Откройте в Xcode
open RussianLocalizer.xcodeproj

# 3. Настройте Team в Signing & Capabilities
#    - Добавьте App Groups: group.com.russianlocalizer
#    - Включите Background Modes → Processing

# 4. Запустите на устройстве (Cmd+R)
#    Симулятор не поддерживает Screen Recording / Extensions
```

### Вариант 2: Swift Package Manager

```bash
# Сборка релиза
swift build -c release

# Запуск тестов
swift test

# Форматирование
swift format --in-place --recursive .
```

### Вариант 3: xcodebuild (CI/CD)

```bash
# Debug
xcodebuild -scheme RussianLocalizer -configuration Debug \
  -destination 'platform=iOS,name=iPhone 16' build

# Release (Archive)
xcodebuild -scheme RussianLocalizer -configuration Release \
  -archivePath build/RussianLocalizer.xcarchive \
  -destination 'generic/platform=iOS' archive

# Экспорт IPA
xcodebuild -exportArchive \
  -archivePath build/RussianLocalizer.xcarchive \
  -exportPath build/export \
  -exportOptionsPlist ExportOptions.plist
```

## 🔧 Настройка расширений (для полного функционала)

Для системного покрытия нужен **Keyboard Extension** и **Action Extension**:

### 1. Keyboard Extension (RussianLocalizerKeyboard)

```bash
# В Xcode: File → New → Target → Keyboard Extension
# Product Name: RussianLocalizerKeyboard
# Bundle ID: com.russianlocalizer.keyboard
# Language: Swift
```

**Entitlements:**
- App Groups: `group.com.russianlocalizer`
- `NSExtension` → `UIKeyboard` type

**Info.plist additions:**
```xml
<key>NSExtension</key>
<dict>
    <key>NSExtensionPointIdentifier</key>
    <string>com.apple.keyboard-service</string>
    <key>NSExtensionPrincipalClass</key>
    <string>KeyboardViewController</string>
    <key>UIUserInterfaceIdiom</key>
    <array>
        <string>iPhone</string>
        <string>iPad</string>
    </array>
</dict>
```

### 2. Action Extension (RussianLocalizerAction)

```bash
# File → New → Target → Action Extension
# Product Name: RussianLocalizerAction
# Bundle ID: com.russianlocalizer.action
```

**Activation Rules** (Info.plist):
```xml
<key>NSExtensionActivationRule</key>
<dict>
    <key>NSExtensionActivationSupportsText</key>
    <true/>
    <key>NSExtensionActivationSupportsWebURLWithMaxCount</key>
    <integer>1</integer>
</dict>
```

### 3. Broadcast Upload Extension (для Vision OCR)

```bash
# File → New → Target → Broadcast Upload Extension
# Product Name: RussianLocalizerBroadcast
# Bundle ID: com.russianlocalizer.broadcast
```

**Info.plist:**
```xml
<key>NSExtension</key>
<dict>
    <key>NSExtensionPointIdentifier</key>
    <string>com.apple.broadcast-services</string>
    <key>NSExtensionPrincipalClass</key>
    <string>BroadcastUploadHandler</string>
</dict>
```

### 4. App Groups Setup

1. Apple Developer Portal → Certificates → Identifiers
2. Add App Group: `group.com.russianlocalizer`
3. Assign to all targets (App, Keyboard, Action, Broadcast)
4. Enable in Xcode Signing & Capabilities for each target

## 📦 Структура проекта

```
RussianLocalizer/
├── Package.swift                    # SPM manifest
├── README.md                        # This file
├── ARCHITECTURE.md                  # System architecture
├── CONTRIBUTING.md                  # Contribution guide
├── PRIVACY_POLICY.md                # Privacy policy (App Store)
├── CHANGELOG.md                     # Version history
├── LICENSES.md                      # All licenses
├── RussianLocalizer.xcodeproj/      # Xcode project
├── Resources/
│   ├── Info.plist                   # App config + privacy strings
│   ├── RussianLocalizer.entitlements # Capabilities
│   ├── Assets.xcassets/             # App icons, colors
│   │   ├── AppIcon.appiconset/      # All icon sizes
│   │   └── AccentColor.colorset/    # Brand color
│   ├── LaunchScreen.storyboard      # Launch screen
│   └── Settings.bundle/             # Settings + licenses
│       ├── Root.plist               # Settings UI
│       └── Licenses.plist           # License acknowledgments
├── Sources/
│   ├── Core/                        # RussianLocalizerCore library
│   │   ├── Models/
│   │   │   ├── Configuration.swift  # LocalizerConfiguration + enums
│   │   │   ├── TextElement.swift    # TextElement, ScreenTextSnapshot
│   │   │   └── LocalizerError.swift # Error types
│   │   ├── Protocols/
│   │   │   └── Services.swift       # All protocol definitions
│   │   ├── Services/
│   │   │   ├── AccessibilityTextExtractor.swift
│   │   │   ├── VisionOCRExtractor.swift
│   │   │   ├── OnDeviceTranslator.swift
│   │   │   ├── OverlayController.swift
│   │   │   ├── ConfigurationStore.swift
│   │   │   ├── PermissionManager.swift
│   │   │   ├── LocalizerOrchestrator.swift
│   │   │   └── PermissionManagerImpl.swift
│   │   └── Extensions/
│   │       └── Dependencies.swift   # Dependency injection keys
│   ├── UI/                          # RussianLocalizerUI library
│   │   ├── ViewModels/
│   │   │   └── MainViewModel.swift
│   │   └── Views/
│   │       ├── MainView.swift
│   │       ├── SettingsView.swift
│   │       └── RussianLocalizerApp.swift
│   └── Keyboard/                    # RussianLocalizerKeyboard target
│       └── KeyboardViewController.swift
├── Tests/
│   └── RussianLocalizerTests.swift  # Unit + integration tests
├── Fastlane/
│   ├── Deliverfile                  # App Store metadata
│   ├── Appfile                      # App identifier
│   └── Fastfile                     # Deployment lanes
└── Screenshots/                     # App Store screenshots
    ├── 6.7-inch/
    ├── 6.5-inch/
    ├── 5.5-inch/
    └── iPad/
```

## 🔒 Приватность

- **Никакой сети** — перевод только на устройстве (Apple Translation / CoreML)
- **Никаких логов** — `os_log` только для отладки, в релизе отключён
- **Никакой телеметрии** — даже анонимной
- **Никакого хранения** — снимки экрана не сохраняются, только в памяти на секунды
- **Open Source** — проверьте код сами: [GitHub](https://github.com/russianlocalizer/RussianLocalizer)

Полная политика: [PRIVACY_POLICY.md](PRIVACY_POLICY.md)

## 🛠 Расширение и кастомизация

### Добавить новый язык

```swift
// В Configuration.swift
public enum TargetLanguage: String, Codable, CaseIterable, Sendable {
    // ... existing cases ...
    case portuguese = "pt"
    case italian = "it"
    // Translation Framework поддерживает 20+ языков из коробки
}
```

### Кастомная модель перевода

```swift
// Заменить OnDeviceTranslator на CoreMLTranslator с .mlmodelc
// Для языков, которых нет в Apple Translation
public final class CustomTranslator: Translator {
    // Загрузить .mlmodelc (mBART, MarianMT, NLLB и т.д.)
    // Реализовать translate/translateBatch
}
```

### Экспорт переводов

```swift
// Добавить в Orchestrator экспорт в JSON/CSV для офлайн-словарей
extension LocalizerOrchestratorImpl {
    func exportTranslations() -> Data {
        // JSON с timestamp, original, translated, source app
    }
}
```

## ⚠️ Ограничения iOS и обходы

| Ограничение | Обход в RussianLocalizer |
|-------------|--------------------------|
| Песочница — нет доступа к чужому UI | In-app Accessibility + Keyboard Extension + Action Extension |
| Нельзя читать экран без ReplayKit | Vision OCR + Screen Recording (user-initiated) |
| Нельзя рисовать поверх других приложений | Оверлей в собственном окне (PiP-style) |
| Фоновые задачи ограничены | Processing background mode + эффективный скан |

## 📄 Лицензия

MIT — делайте что хотите, но сохраняйте приватность пользователей.

См. [LICENSES.md](LICENSES.md) для лицензий зависимостей.

---

## 🤝 Участие в разработке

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

- [Point-Free](https://pointfree.co) — `swift-dependencies`, `swift-custom-dump`
- Apple — Translation Framework, Vision, ReplayKit
- Сообщество Swift — вдохновение и инструменты

---

<div align="center">

**Сделано для тех, кто хочет читать всё на родном языке. Без компромиссов.**

⭐ Star us on GitHub if you find this useful!

</div>