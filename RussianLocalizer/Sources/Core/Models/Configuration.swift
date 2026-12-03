import Foundation
import SwiftUI

/// Main configuration for the localizer - minimal, ergonomic, sufficient
public struct LocalizerConfiguration: Codable, Equatable, Sendable {
    /// Master toggle - single most important setting
    public var isEnabled: Bool = true
    
    /// Target language for translation (default Russian)
    public var targetLanguage: TargetLanguage = .russian
    
    /// Translation mode
    public var translationMode: TranslationMode = .automatic
    
    /// Overlay display style
    public var overlayStyle: OverlayStyle = .inline
    
    /// Performance/power balance
    public var performanceMode: PerformanceMode = .balanced
    
    /// Apps to exclude from translation
    public var excludedApps: Set<String> = []
    
    /// Minimum confidence threshold for OCR results
    public var minConfidence: Float = 0.7
    
    /// Delay before translating new text (debounce)
    public var translationDelay: TimeInterval = 0.3
    
    public init() {}
    
    public enum TargetLanguage: String, Codable, CaseIterable, Sendable {
        case russian = "ru"
        case english = "en"
        case spanish = "es"
        case french = "fr"
        case german = "de"
        case chinese = "zh"
        case japanese = "ja"
        case korean = "ko"
        
        public var displayName: String {
            switch self {
            case .russian: return "Русский"
            case .english: return "English"
            case .spanish: return "Español"
            case .french: return "Français"
            case .german: return "Deutsch"
            case .chinese: return "中文"
            case .japanese: return "日本語"
            case .korean: return "한국어"
            }
        }
        
        public var locale: Locale {
            Locale(identifier: rawValue)
        }
    }
    
    public enum TranslationMode: String, Codable, CaseIterable, Sendable {
        case automatic = "auto"      // Translate everything live
        case onDemand = "demand"     // Tap/gesture to translate
        case hybrid = "hybrid"       // Auto for web, demand for apps
        
        public var displayName: String {
            switch self {
            case .automatic: return "Автоматически"
            case .onDemand: return "По требованию"
            case .hybrid: return "Гибридный"
            }
        }
        
        public var icon: String {
            switch self {
            case .automatic: return "wand.and.stars"
            case .onDemand: return "hand.tap"
            case .hybrid: return "rectangle.lefthalf.filled"
            }
        }
    }
    
    public enum OverlayStyle: String, Codable, CaseIterable, Sendable {
        case inline = "inline"           // Replace text in-place visually
        case tooltip = "tooltip"         // Show on hover/long press
        case sidebar = "sidebar"         // Floating panel with all translations
        case minimal = "minimal"         // Small indicator, tap to expand
        
        public var displayName: String {
            switch self {
            case .inline: return "Встроенный"
            case .tooltip: return "Подсказка"
            case .sidebar: return "Панель"
            case .minimal: return "Минимальный"
            }
        }
    }
    
    public enum PerformanceMode: String, Codable, CaseIterable, Sendable {
        case powerSave = "power"      // Less frequent updates, lower accuracy
        case balanced = "balanced"    // Default - good balance
        case quality = "quality"      // Maximum accuracy, more resources
        
        public var displayName: String {
            switch self {
            case .powerSave: return "Экономия"
            case .balanced: return "Баланс"
            case .quality: return "Качество"
            }
        }
        
        public var scanInterval: TimeInterval {
            switch self {
            case .powerSave: return 2.0
            case .balanced: return 0.5
            case .quality: return 0.2
            }
        }
        
        public var ocrRevision: VNRecognizeTextRequestRevision {
            switch self {
            case .powerSave: return VNRecognizeTextRequestRevision1
            case .balanced: return VNRecognizeTextRequestRevision2
            case .quality: return VNRecognizeTextRequestRevision3
            }
        }
    }
}

/// Runtime state (not persisted)
public struct LocalizerState: Equatable, Sendable {
    public var isScanning: Bool = false
    public var currentSnapshot: ScreenTextSnapshot?
    public var lastError: LocalizerError?
    public var translatedCount: Int = 0
    public var currentApp: String?
    
    public init() {}
}

public enum LocalizerError: Error, Equatable, Sendable, LocalizedError {
    case accessibilityPermissionDenied
    case screenCapturePermissionDenied
    case translationUnavailable
    case modelNotLoaded
    case internalError(String)
    
    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "Требуется доступ в Настройки → Universal Access → RussianLocalizer"
        case .screenCapturePermissionDenied:
            return "Требуется разрешение на запись экрана"
        case .translationUnavailable:
            return "Перевод недоступен для выбранного языка"
        case .modelNotLoaded:
            return "Модель перевода не загружена"
        case .internalError(let msg):
            return "Ошибка: \(msg)"
        }
    }
}