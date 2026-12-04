import Foundation
import Vision

/// Supported target languages for translation
public enum TargetLanguage: String, CaseIterable, Codable, Sendable {
    case russian = "ru"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case italian = "it"
    case portuguese = "pt"
    case chinese = "zh"
    case japanese = "ja"
    case korean = "ko"
    case arabic = "ar"
    case hindi = "hi"
    case thai = "th"
    case vietnamese = "vi"
    case indonesian = "id"
    case malay = "ms"
    case turkish = "tr"
    case polish = "pl"
    case dutch = "nl"
    case swedish = "sv"
    case norwegian = "no"
    case danish = "da"
    case finnish = "fi"
    case czech = "cs"
    case hungarian = "hu"
    case greek = "el"
    case hebrew = "he"
    case ukrainian = "uk"
    case romanian = "ro"
    case bulgarian = "bg"
    case croatian = "hr"
    case slovak = "sk"
    case slovenian = "sl"
    case estonian = "et"
    case latvian = "lv"
    case lithuanian = "lt"

    public var displayName: String {
        switch self {
        case .russian: return "Русский"
        case .english: return "English"
        case .spanish: return "Español"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .italian: return "Italiano"
        case .portuguese: return "Português"
        case .chinese: return "中文"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .arabic: return "العربية"
        case .hindi: return "हिन्दी"
        case .thai: return "ไทย"
        case .vietnamese: return "Tiếng Việt"
        case .indonesian: return "Bahasa Indonesia"
        case .malay: return "Bahasa Melayu"
        case .turkish: return "Türkçe"
        case .polish: return "Polski"
        case .dutch: return "Nederlands"
        case .swedish: return "Svenska"
        case .norwegian: return "Norsk"
        case .danish: return "Dansk"
        case .finnish: return "Suomi"
        case .czech: return "Čeština"
        case .hungarian: return "Magyar"
        case .greek: return "Ελληνικά"
        case .hebrew: return "עברית"
        case .ukrainian: return "Українська"
        case .romanian: return "Română"
        case .bulgarian: return "Български"
        case .croatian: return "Hrvatski"
        case .slovak: return "Slovenčina"
        case .slovenian: return "Slovenščina"
        case .estonian: return "Eesti"
        case .latvian: return "Latviešu"
        case .lithuanian: return "Lietuvių"
        }
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }

    /// Check if Apple Translation Framework supports this language pair (to Russian)
    public var isSupportedByAppleTranslation: Bool {
        // Apple Translation Framework supports 20+ languages as of iOS 17.4/macOS 14.4
        let supported: Set<String> = [
            "ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko",
            "ar", "hi", "th", "vi", "id", "ms", "tr", "pl", "nl", "sv",
            "no", "da", "fi", "cs", "hu", "el", "he", "uk", "ro", "bg",
            "hr", "sk", "sl", "et", "lv", "lt"
        ]
        return supported.contains(rawValue)
    }
}

/// Translation operation mode
public enum TranslationMode: String, CaseIterable, Codable, Sendable {
    case automatic = "automatic"
    case onDemand = "onDemand"
    case hybrid = "hybrid"

    public var displayName: String {
        switch self {
        case .automatic: return "Автоматический"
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

/// Overlay display style
public enum OverlayStyle: String, CaseIterable, Codable, Sendable {
    case inline = "inline"
    case tooltip = "tooltip"
    case sidebar = "sidebar"
    case minimal = "minimal"

    public var displayName: String {
        switch self {
        case .inline: return "В строке"
        case .tooltip: return "Подсказка"
        case .sidebar: return "Боковая панель"
        case .minimal: return "Минимальный"
        }
    }
}

/// Performance/battery mode
public enum PerformanceMode: String, CaseIterable, Codable, Sendable {
    case powerSave = "powerSave"
    case balanced = "balanced"
    case quality = "quality"
    case adaptive = "adaptive"

    public var displayName: String {
        switch self {
        case .powerSave: return "Экономия энергии"
        case .balanced: return "Сбалансированный"
        case .quality: return "Качество"
        case .adaptive: return "Адаптивный"
        }
    }

    public var scanInterval: TimeInterval {
        switch self {
        case .powerSave: return 2.0
        case .balanced: return 0.5
        case .quality: return 0.2
        case .adaptive: return 0.5 // Base interval, will adapt
        }
    }

    /// Vision OCR revision for this performance mode
    public var ocrRevision: Int {
        switch self {
        case .powerSave: return VNRecognizeTextRequestRevision3
        case .balanced: return VNRecognizeTextRequestRevision3
        case .quality: return VNRecognizeTextRequestRevision3
        case .adaptive: return VNRecognizeTextRequestRevision3
        }
    }
    
    /// Whether this mode adapts scan interval based on content changes
    public var isAdaptive: Bool {
        return self == .adaptive
    }
}

/// Main configuration for the localizer
public struct LocalizerConfiguration: Codable, Sendable, Equatable {
    public var isEnabled: Bool = true
    public var targetLanguage: TargetLanguage = .russian
    public var translationMode: TranslationMode = .automatic
    public var overlayStyle: OverlayStyle = .inline
    public var performanceMode: PerformanceMode = .balanced
    public var excludedApps: Set<String> = []
    public var minConfidence: Float = 0.7
    public var translationDelay: TimeInterval = 0.3
    public var enableClipboardMonitoring: Bool = false

    public init() {}
}

/// Permission status for system capabilities
public enum PermissionStatus: String, Codable, Sendable, Equatable {
    case notDetermined = "notDetermined"
    case granted = "granted"
    case denied = "denied"
    case restricted = "restricted"
}

/// Localizer runtime state
public struct LocalizerState: Sendable, Equatable {
    public var isScanning: Bool = false
    public var currentSnapshot: ScreenTextSnapshot?
    public var currentApp: String?
    public var translatedCount: Int = 0
    public var lastError: LocalizerError?
    public var configuration: LocalizerConfiguration?

    public init() {}
}

/// Errors that can occur in the localizer
public enum LocalizerError: LocalizedError, Sendable, Equatable {
    case accessibilityPermissionDenied
    case screenCapturePermissionDenied
    case translationUnavailable
    case modelNotLoaded(String)
    case extractorUnavailable
    case configurationError(String)

    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "Требуется доступ к Universal Access для извлечения текста"
        case .screenCapturePermissionDenied:
            return "Требуется разрешение на запись экрана для OCR"
        case .translationUnavailable:
            return "Перевод недоступен: модель не загружена или язык не поддерживается"
        case .modelNotLoaded(let language):
            return "Модель перевода для \(language) не загружена"
        case .extractorUnavailable:
            return "Извлекатель текста недоступен"
        case .configurationError(let message):
            return "Ошибка конфигурации: \(message)"
        }
    }
}
