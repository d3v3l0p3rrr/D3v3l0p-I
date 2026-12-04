# RussianLocalizer Architecture

## Overview

RussianLocalizer is a privacy-first, on-device system translator for iOS. It translates all visible text on screen to Russian (or other target languages) using Apple's on-device Translation Framework and dual extraction engines.

## System Architecture

```mermaid
graph TB
    subgraph "App Layer"
        App[RussianLocalizerApp]
        MainView[MainView]
        SettingsView[SettingsView]
        MainVM[MainViewModel]
    end
    
    subgraph "Core Orchestration"
        Orchestrator[LocalizerOrchestratorImpl]
        State[LocalizerState]
        Config[LocalizerConfiguration]
    end
    
    subgraph "Extraction Layer"
        Accessibility[AccessibilityTextExtractor]
        Vision[VisionOCRExtractor]
        TextExtractor[TextExtractor Protocol]
    end
    
    subgraph "Translation Layer"
        OnDevice[OnDeviceTranslator]
        CoreML[CoreMLTranslator]
        Translator[Translator Protocol]
    end
    
    subgraph "Display Layer"
        Overlay[OverlayControllerImpl]
        OverlayView[OverlayView + Styles]
        OverlayController[OverlayController Protocol]
    end
    
    subgraph "Infrastructure"
        ConfigStore[ConfigurationStoreImpl]
        Permissions[PermissionManagerImpl]
        Dependencies[Dependency Injection]
    end
    
    App --> MainView
    App --> AppDelegate
    AppDelegate --> Orchestrator
    MainView --> MainVM
    MainVM --> Orchestrator
    MainVM --> ConfigStore
    MainVM --> Permissions
    
    Orchestrator --> Accessibility
    Orchestrator --> Vision
    Orchestrator --> OnDevice
    Orchestrator --> Overlay
    Orchestrator --> ConfigStore
    Orchestrator --> Permissions
    
    Accessibility -.-> TextExtractor
    Vision -.-> TextExtractor
    OnDevice -.-> Translator
    CoreML -.-> Translator
    Overlay -.-> OverlayController
    
    ConfigStore --> Config
    Permissions --> PermissionStatus
    Dependencies --> Orchestrator
    Dependencies --> Accessibility
    Dependencies --> Vision
    Dependencies --> OnDevice
    Dependencies --> Overlay
    Dependencies --> ConfigStore
    Dependencies --> Permissions
```

## Component Responsibilities

### LocalizerOrchestratorImpl
Central coordinator managing the translation pipeline lifecycle.
- Starts/stops extractors based on configuration
- Merges snapshots from multiple extractors
- Runs translation pipeline with batching
- Manages overlay updates
- Watches configuration changes

### AccessibilityTextExtractor (Primary)
Extracts text from the app's own UI hierarchy and system bridges.
- **In-app UI scanning**: Traverses UIView hierarchy for UILabel, UITextField, etc.
- **Clipboard monitoring**: Detects copied text via UIPasteboard
- **Keyboard extension bridge**: Receives typed text via App Groups UserDefaults
- **Accessibility notifications**: Responds to UI changes in real-time

### VisionOCRExtractor (Fallback)
Screen capture + OCR for content inaccessible via Accessibility.
- **ReplayKit screen recording**: Captures screen frames (user-initiated)
- **Vision Framework OCR**: VNRecognizeTextRequest with configurable revision
- **Multi-language support**: Recognizes 20+ languages simultaneously
- **Performance modes**: Adjusts scan interval, OCR revision, region of interest

### OnDeviceTranslator
Apple Translation Framework wrapper (iOS 17.4+/macOS 14.4+).
- **Session caching**: Reuses TranslationSession per language pair
- **Model auto-download**: Prepares sessions on-demand
- **Batch translation**: Efficient multi-string translation
- **20+ languages**: ru, en, es, fr, de, it, pt, zh, ja, ko, ar, hi, th, vi, id, ms...

### OverlayControllerImpl
SwiftUI-based overlay rendering system.
- **Inline**: Replaces text visually in-place
- **Tooltip**: Shows translation on hover/long-press
- **Sidebar**: Floating panel with all translations
- **Minimal**: Small indicator, tap to expand
- **Hit-testing disabled**: Touches pass through to underlying apps

## Data Flow

```
┌─────────────┐     ┌──────────────┐     ┌─────────────┐     ┌──────────────┐
│  Extractor  │────▶│  Snapshot    │────▶│ Translator  │────▶│   Overlay    │
│ (Access/OCR)│     │ (TextElement)│     │ (Batch)     │     │ (Style)      │
└─────────────┘     └──────────────┘     └─────────────┘     └──────────────┘
       │                   │                   │                   │
       ▼                   ▼                   ▼                   ▼
  AsyncStream        ScreenTextSnapshot   TranslationSession   OverlayWindow
  snapshots          + bounding boxes     + model caching      + NSHostingController
```

## iOS Sandbox Constraints & Solutions

| Limitation | Solution |
|------------|----------|
| No cross-app AXUIElement | In-app scanning + Keyboard Extension + Action Extension |
| No background screen capture | User-initiated ReplayKit broadcast |
| No overlay on other apps | Overlay in own window (PiP-style) |
| Limited background execution | Processing background mode + efficient scan loops |

## Extension Architecture

```
RussianLocalizer (Main App)
├── RussianLocalizerKeyboard (UIKeyboard Extension)
│   └── Sends typed text via App Groups UserDefaults
├── RussianLocalizerAction (UIAction Extension)  
│   └── Receives selected text from any app
├── RussianLocalizerBroadcast (Broadcast Upload Extension)
│   └── Receives screen frames for Vision OCR
└── Shortcuts Intents
    └── "Translate Clipboard", "Translate Selection"
```

## Configuration System

```swift
LocalizerConfiguration {
    isEnabled: Bool              // Master toggle
    targetLanguage: TargetLanguage  // ru, en, es, fr, de, zh, ja, ko
    translationMode: TranslationMode // auto / demand / hybrid
    overlayStyle: OverlayStyle   // inline / tooltip / sidebar / minimal
    performanceMode: PerformanceMode // power / balanced / quality
    excludedApps: Set<String>    // Bundle ID exclusions
    minConfidence: Float         // OCR threshold (0.3-0.95)
    translationDelay: TimeInterval // Debounce (0.1-2.0s)
}
```

## Performance Modes

| Mode | Scan Interval | OCR Revision | Recognition Level | Battery |
|------|---------------|--------------|-------------------|---------|
| Power Save | 2.0s | v1 | Fast | 🟢🟢🟢 |
| Balanced | 0.5s | v2 | Fast | 🟢🟢⚪ |
| Quality | 0.2s | v3 | Accurate | 🟢⚪⚪ |

## Privacy Guarantees

- **Zero network**: All translation on-device via Apple Translation Framework
- **Zero telemetry**: No analytics, crash reporting, or usage tracking
- **Zero storage**: Screen frames held only in memory during processing
- **Zero cloud**: No model downloads beyond Apple's on-device models
- **Local persistence only**: Configuration stored in UserDefaults/App Groups

## Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| swift-dependencies | 1.4+ | Dependency injection / testing |
| swift-custom-dump | 1.3+ | Test assertions / debugging |

Both are MIT licensed, no runtime cost, pure Swift.