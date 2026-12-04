import Foundation
import SwiftData

/// SwiftData model for translation history
@Model
public final class TranslationRecord {
    public var id: UUID
    public var originalText: String
    public var translatedText: String
    public var sourceApp: String?
    public var sourceLanguage: String?
    public var targetLanguage: String
    public var timestamp: Date
    public var confidence: Float

    public init(
        originalText: String,
        translatedText: String,
        sourceApp: String? = nil,
        sourceLanguage: String? = nil,
        targetLanguage: String,
        confidence: Float = 1.0
    ) {
        self.id = UUID()
        self.originalText = originalText
        self.translatedText = translatedText
        self.sourceApp = sourceApp
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.timestamp = Date()
        self.confidence = confidence
    }
}