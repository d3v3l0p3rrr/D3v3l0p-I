# RussianLocalizer — Системный переводчик для iOS

Полностью локальный, приватный системный переводчик. Весь текст на экране — на русском. Мгновенно. Невидимо для глаза.

[![iOS](https://img.shields.io/badge/iOS-18.0%2B-blue.svg)](https://developer.apple.com/ios/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org/)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Privacy](https://img.shields.io/badge/Privacy-First-purple.svg)](PRIVACY_POLICY.md)

---

## 🎯 Возможности

| Возможность | Описание |
|-------------|----------|
| **Универсальное покрытие** | Safari, системные меню, приложения с доступом к Accessibility |
| **Два движка извлечения** | Accessibility API (основной) + Vision OCR (fallback для веб-вью) |
| **On-device перевод** | Apple Translation Framework — никакие данные не покидают устройство |
| **4 стиля наложения** | Inline, Tooltip, Sidebar, Minimal |
| **Приватность first** | Zero network (текст не покидает устройство), zero telemetry, zero cloud |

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
│              │  - LRU cache (2000 entries, 2MB)               │
│              │  - Concurrent batch (4)                        │
│              │  - Progress streaming                          │
│              └────────┬──────────┘                            │
│                       ▼                                      │
│              ┌─────────────────┐                            │
│              │ OverlayController │  (SwiftUI, Passthrough) │
│              │  - 4 styles: inline/tooltip/sidebar/minimal  │
│              │  - Touch forwarding for interactive modes    │
│              └─────────────────┘                            │
└─────────────────────────────────────────────────────────────┘
```

### Таргеты (6 в одном Xcode проекте)

| Таргет | Назначение |
|--------|------------|
| `RussianLocalizer` | Main App (SwiftUI) |
| `RussianLocalizerCore` | Shared Framework (iOS/macOS) |
| `RussianLocalizerKeyboard` | Keyboard Extension (system-wide input) |
| `RussianLocalizerSafari` | Safari Web Extension (Manifest V3) |
| `RussianLocalizerNativeHost` | Native Messaging Host (CLI, macOS) |
| `RussianLocalizerUI` | UI Framework |

---

## ⚙️ Настройки

```swift
struct LocalizerConfiguration {
    var isEnabled: Bool = true                     // Главный тумблер
    var targetLanguage: TargetLanguage = .russian  // 36 языков
    var translationMode: TranslationMode = .automatic // automatic / onDemand / hybrid
    var overlayStyle: OverlayStyle = .inline       // 4 стиля
    var performanceMode: PerformanceMode = .balanced // powerSave / balanced / quality / adaptive
    var excludedApps: Set<String> = []             // Bundle ID исключений
    var minConfidence: Float = 0.7                 // Порог OCR
    var translationDelay: TimeInterval = 0.3       // Дебаунс
    var enableClipboardMonitoring: Bool = false    // Опциональный мониторинг буфера
}
```

### Языки (36)
🇷🇺 Русский · 🇺🇸 English · 🇪🇸 Español · 🇫🇷 Français · 🇩🇪 Deutsch · 🇨🇳 中文 · 🇯🇵 日本語 · 🇰🇷 한국어 · 🇸🇦 العربية · 🇮🇳 हिन्दी · 🇹🇭 ไทย · 🇮🇩 Bahasa Indonesia · 🇲🇾 Bahasa Melayu · 🇹🇷 Türkçe · 🇵🇱 Polski · 🇳🇱 Nederlands · 🇸🇪 Svenska · 🇳🇴 Norsk · 🇩🇰 Dansk · 🇫🇮 Suomi · 🇨🇿 Čeština · 🇭🇺 Magyar · 🇬🇷 Ελληνικά · 🇮🇱 עברית · 🇺🇦 Українська · 🇷🇴 Română · 🇧🇬 Български · 🇭🇷 Hrvatski · 🇸🇰 Slovenčina · 🇸🇮 Slovenščina · 🇪🇪 Eesti · 🇱🇻 Latviešu · 🇱🇹 Lietuvių

### Режимы перевода
| Режим | Иконка | Описание |
|-------|--------|----------|
| `automatic` | 🪄 | Переводит всё сразу, постоянно |
| `onDemand` | 👆 | Переводит по тапу/жесту |
| `hybrid` | 📱 | Авто для веба, тап для приложений |

### Стили наложения
| Стиль | Визуал | Кейс |
|-------|--------|------|
| `inline` | Текст заменяется на месте | Чтение статей, чатов |
| `tooltip` | Перевод при наведении/долгом тапе | Изучение языка |
| `sidebar` | Панель сбоку | Работа с документами |
| `minimal` | Иконка 💬, тап — развернуть | Минимализм |

### Производительность
| Режим | Интервал сканирования | OCR Level | Ревизия |
|-------|----------------------|-----------|---------|
| `powerSave` | 2.0s | .fast | Revision 3 |
| `balanced` | 0.5s | .fast | Revision 3 |
| `quality` | 0.2s | .accurate | Revision 3 |
| `adaptive` | 0.5s (base) | .fast | Revision 3 |

> **Важно**: "Zero network" означает, что текст не покидает устройство. Модели Apple Translation скачиваются по сети при первом использовании.

---

## 🚀 Быстрый старт

### Требования
- Xcode 16.0+
- iOS 18.0+ / macOS 15.0+
- Swift 6.0

### Установка через Swift Package Manager
```swift
dependencies: [
    .package(url: "https://github.com/your-org/RussianLocalizer.git", from: "1.0.0")
]
```

### Сборка
```bash
# Используя Xcode
xcodebuild -project RussianLocalizer.xcodeproj -scheme RussianLocalizer -configuration Debug

# Используя Swift Package Manager
swift build
```

---

## 📱 Расширения

### Keyboard Extension
Системная клавиатура с встроенным переводом выделенного текста.
- Требование: Full Access в настройках клавиатуры
- Перевод через App Groups + Darwin notifications

### Safari Web Extension
Перевод выделенного текста на веб-страницах.
- Native Messaging Host для коммуникации
- Manifest V3

---

## 🔒 Приватность

- **App Groups** для межпроцессного обмена конфигурацией
- **Darwin Notifications** для сигнализации об изменениях (без payload)
- **UserDefaults** с PrivacyInfo.xcprivacy для соответствия App Store
- Никакой телеметрии, аналитики или облачной синхронизации

---

## 📄 Лицензия

MIT License — см. [LICENSE](LICENSE)

---

## 🤝 Вклад

PRы приветствуются! Пожалуйста, следуйте [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

---

## 📞 Поддержка

- Issues: [GitHub Issues](https://github.com/your-org/RussianLocalizer/issues)
- Документация: [Wiki](https://github.com/your-org/RussianLocalizer/wiki)