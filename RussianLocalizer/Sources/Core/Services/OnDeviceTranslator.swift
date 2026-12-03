import Foundation
import Translation
import os.log

/// On-device translator using Apple's Translation framework (iOS 17.4+/macOS 14.4+)
/// Fully private, no network required, supports 20+ languages
public final class OnDeviceTranslator: Translator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Translator")
    private var sessionCache: [String: TranslationSession] = [:]
    private let cacheQueue = DispatchQueue(label: "com.russianlocalizer.translator.cache", attributes: .concurrent)
    
    public init() {}
    
    public func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String {
        let session = try await getOrCreateSession(from: sourceLanguage, to: targetLanguage)
        
        do {
            let response = try await session.translate(text)
            return response.targetText
        } catch {
            logger.error("Translation failed: \(error.localizedDescription)")
            throw LocalizerError.translationUnavailable
        }
    }
    
    public func translateBatch(
        _ texts: [String],
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> [String] {
        let session = try await getOrCreateSession(from: sourceLanguage, to: targetLanguage)
        
        do {
            let responses = try await session.translate(texts)
            return responses.map { $0.targetText }
        } catch {
            logger.error("Batch translation failed: \(error.localizedDescription)")
            throw LocalizerError.translationUnavailable
        }
    }
    
    public func isTranslationAvailable(from: String?, to: String) async -> Bool {
        do {
            _ = try await getOrCreateSession(from: from, to: to)
            return true
        } catch {
            return false
        }
    }
    
    public var supportedLanguages: [String] {
        get async {
            // Translation framework doesn't expose this directly
            // Return common supported languages
            return [
                "ru", "en", "es", "fr", "de", "it", "pt", "nl",
                "pl", "tr", "zh-Hans", "zh-Hant", "ja", "ko",
                "ar", "hi", "th", "vi", "id", "ms"
            ]
        }
    }
    
    private func getOrCreateSession(from: String?, to: String) async throws -> TranslationSession {
        let key = "\(from ?? "auto"):\(to)"
        
        if let cached = cacheQueue.sync(execute: { sessionCache[key] }) {
            return cached
        }
        
        let configuration = TranslationSession.Configuration(
            source: from.map { Locale.Language(identifier: $0) },
            target: Locale.Language(identifier: to)
        )
        
        let session = TranslationSession(configuration: configuration)
        
        // Prepare the session (downloads model if needed)
        try await session.prepare()
        
        cacheQueue.async(flags: .barrier) {
            self.sessionCache[key] = session
        }
        
        return session
    }
}

/// Fallback translator using CoreML for older iOS versions or custom models
public final class CoreMLTranslator: Translator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "CoreMLTranslator")
    // Would load .mlmodelc files for custom translation models
    
    public init() {}
    
    public func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String {
        // Placeholder for CoreML-based translation
        // Would use models like mBART, MarianMT, or distilled models
        throw LocalizerError.modelNotLoaded
    }
    
    public func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String] {
        throw LocalizerError.modelNotLoaded
    }
    
    public func isTranslationAvailable(from: String?, to: String) async -> Bool {
        false
    }
    
    public var supportedLanguages: [String] {
        []
    }
}