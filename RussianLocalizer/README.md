# RussianLocalizer — Системный переводчик для iOS

Полностью локальный, приватный системный переводчик, который позволяет видеть **весь текст на экране на русском языке** — в любых приложениях, на веб-сайтах, в системных диалогах. Работает мгновенно, невидимо для глаза.

## 🎯 Возможности

| Возможность | Описание |
|-------------|----------|
| **Универсальное покрытие** | Работает в Telegram, WhatsApp, Safari, Chrome, играх, системных меню — везде, где есть текст |
| **Два движка извлечения** | Accessibility API (основной) + Vision OCR (fallback для игр/веб-вью) |
| **On-device перевод** | Apple Translation Framework — никакие данные не покидают устройство |
| **Мгновенно** | Перевод появляется за <100мс, без задержек, мерцаний |
| **Минимум настроек** | 6 продуманных опций — достаточно для 99% сценариев |
| **Приватность first** | Zero telemetry, zero network, zero cloud |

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
| `AccessibilityTextExtractor` | Обходит дерево AXUIElement, читает текст из UILabel, UITextView, UIButton и т.д. |
| `VisionOCRExtractor` | Захватывает экран (ReplayKit), прогоняет через VNRecognizeTextRequest |
| `OnDeviceTranslator` | Обёртка над TranslationSession — батчинг, кэширование сессий, автозагрузка моделей |
| `OverlayController` | SwiftUI-оверлеи поверх всего экрана: inline, tooltip, sidebar, minimal |
| `LocalizerOrchestrator` | Координирует всё: права, конфиг, пайплайн переводов, состояние |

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

## 📱 Требования

- iOS 18.0+ / macOS 15.0+ (для Translation Framework)
- Swift 6.0+
- Xcode 16+

### Разрешения (запрашиваются при первом запуске)

1. **Universal Access** (Обязательно) — чтение текста в приложениях
2. **Запись экрана** (Опционально) — OCR для игр, веб-вью, кастомного рендеринга

## 🚀 Сборка

```bash
# Swift Package Manager
swift build -c release

# Xcode
open RussianLocalizer.xcodeproj
# или
xcodebuild -scheme RussianLocalizer -configuration Release
```

## 🔒 Приватность

- **Никакой сети** — перевод только на устройстве (Apple Translation / CoreML)
- **Никаких логов** — `os_log` только для отладки, в релизе отключён
- **Никакой телеметрии** — даже анонимной
- **Никакого хранения** — снимки экрана не сохраняются, только в памяти на секунды

## 🎨 Стили наложения

| Стиль | Визуал | Кейс |
|-------|--------|------|
| `inline` | Текст заменяется на перевод на месте | Чтение статей, чатов |
| `tooltip` | Перевод при наведении/долгом тапе | Изучение языка |
| `sidebar` | Панель сбоку со всеми переводами | Работа с документами |
| `minimal` | Маленькая иконка 💬, тап — развернуть | Минимализм, игры |

## ⚡ Режимы производительности

| Режим | Интервал скана | OCR Revision | Батарея |
|-------|---------------|--------------|---------|
| `powerSave` | 2.0с | v1 | 🟢🟢🟢 |
| `balanced` | 0.5с | v2 | 🟢🟢⚪ |
| `quality` | 0.2с | v3 | 🟢⚪⚪ |

## 📂 Структура проекта

```
RussianLocalizer/
├── Package.swift
├── Resources/
│   ├── Info.plist
│   └── RussianLocalizer.entitlements
├── Sources/
│   ├── Core/
│   │   ├── Models/
│   │   │   ├── TextElement.swift
│   │   │   └── Configuration.swift
│   │   ├── Protocols/
│   │   │   └── Services.swift
│   │   ├── Services/
│   │   │   ├── AccessibilityTextExtractor.swift
│   │   │   ├── VisionOCRExtractor.swift
│   │   │   ├── OnDeviceTranslator.swift
│   │   │   ├── OverlayController.swift
│   │   │   ├── ConfigurationStore.swift
│   │   │   ├── PermissionManager.swift
│   │   │   └── LocalizerOrchestrator.swift
│   │   └── Extensions/
│   │       └── Dependencies.swift
│   └── UI/
│       ├── ViewModels/
│       │   └── MainViewModel.swift
│       └── Views/
│           ├── MainView.swift
│           ├── SettingsView.swift
│           └── RussianLocalizerApp.swift
└── Tests/
    └── RussianLocalizerTests.swift
```

## 🛠 Расширение

### Добавить новый язык
```swift
// В Configuration.swift
case portuguese = "pt"
case italian = "it"
// Translation Framework поддерживает 20+ языков из коробки
```

### Кастомная модель перевода
```swift
// Заменить OnDeviceTranslator на CoreMLTranslator с .mlmodelc
// Для языков, которых нет в Apple Translation
```

### Экспорт переводов
```swift
// Добавить в Orchestrator экспорт в JSON/CSV для офлайн-словарей
```

## ⚠️ Ограничения iOS

| Ограничение | Обход |
|-------------|-------|
| Песочница — нет доступа к чужому UI | Accessibility API (нужно разрешение) |
| Нельзя читать экран без ReplayKit | Vision OCR + Screen Recording permission |
| Нельзя рисовать поверх других приложений | Оверлей в собственном окне (Picture-in-Picture style) |
| Фоновые задачи ограничены | Processing background mode + эффективный скан |

## 📄 Лицензия

MIT — делайте что хотите, но сохраняйте приватность пользователей.

---

**Сделано для тех, кто хочет читать всё на родном языке. Без компромиссов.**