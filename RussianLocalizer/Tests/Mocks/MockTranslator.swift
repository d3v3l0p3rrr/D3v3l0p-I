import Foundation
@testable import RussianLocalizerCore

/// Mock Translator for testing
public final class MockTranslator: Translator, @unchecked Sendable {
    public var translateCallCount = 0
    public var translateBatchCallCount = 0
    public var mockTranslations: [String: String] = [:]
    public var mockBatchTranslations: [String] = []
    public var shouldThrowOnTranslate = false
    public var shouldThrowOnBatchTranslate = false
    public var translateDelay: TimeInterval = 0
    public var lastTranslateRequest: (text: String, from: String?, to: String)?
    public var lastBatchTranslateRequest: (texts: [String], from: String?, to: String)?
    public var availableLanguages: [String] = ["ru", "en", "es", "fr", "de"]
    public var isModelLoaded = true
    
    public init() {}
    
    public func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String {
        translateCallCount += 1
        lastTranslateRequest = (text, sourceLanguage, targetLanguage)
        
        if translateDelay > 0 {
            try await Task.sleep(nanoseconds: UInt64(translateDelay * 1_000_000_000))
        }
        
        if shouldThrowOnTranslate {
            throw LocalizerError.translationUnavailable
        }
        
        // Check cache first
        let cacheKey = "\(sourceLanguage ?? "auto"):\(targetLanguage):\(text)"
        if let cached = mockTranslations[cacheKey] {
            return cached
        }
        
        // Return mock or default
        return mockTranslations["default:\(text)"] ?? "Translated: \(text)"
    }
    
    public func translateBatch(
        _ texts: [String],
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> [String] {
        translateBatchCallCount += 1
        lastBatchTranslateRequest = (texts, sourceLanguage, targetLanguage)
        
        if translateDelay > 0 {
            try await Task.sleep(nanoseconds: UInt64(translateDelay * 1_000_000_000))
        }
        
        if shouldThrowOnBatchTranslate {
            throw LocalizerError.translationUnavailable
        }
        
        if !mockBatchTranslations.isEmpty {
            return mockBatchTranslations
        }
        
        return texts.map { text in
            let cacheKey = "\(sourceLanguage ?? "auto"):\(targetLanguage):\(text)"
            return mockTranslations[cacheKey] ?? "Translated: \(text)"
        }
    }
    
    public func isLanguageSupported(_ languageCode: String) -> Bool {
        availableLanguages.contains(languageCode)
    }
    
    public func preloadModel(for languageCode: String) async throws {
        if !availableLanguages.contains(languageCode) {
            throw LocalizerError.modelNotLoaded
        }
        // Simulate model loading
        try await Task.sleep(nanoseconds: 100_000_000)
    }
    
    // Test helpers
    public func setTranslation(_ text: String, translation: String, from: String? = nil, to: String = "ru") {
        let cacheKey = "\(from ?? "auto"):\(to):\(text)"
        mockTranslations[cacheKey] = translation
    }
    
    public func setDefaultTranslation(_ text: String, translation: String) {
        mockTranslations["default:\(text)"] = translation
    }
    
    public func setBatchTranslations(_ translations: [String]) {
        mockBatchTranslations = translations
    }
    
    public func reset() {
        translateCallCount = 0
        translateBatchCallCount = 0
        mockTranslations = [:]
        mockBatchTranslations = []
        shouldThrowOnTranslate = false
        shouldThrowOnBatchTranslate = false
        translateDelay = 0
        lastTranslateRequest = nil
        lastBatchTranslateRequest = nil
        availableLanguages = ["ru", "en", "es", "fr", "de"]
        isModelLoaded = true
    }
}

/// Mock OnDeviceTranslator for testing
public final class MockOnDeviceTranslator: OnDeviceTranslator, @unchecked Sendable {
    public var translateCallCount = 0
    public var mockTranslations: [String: String] = [:]
    public var shouldThrow = false
    public var translateDelay: TimeInterval = 0
    public var isModelLoadedValue = true
    public var supportedLanguagesValue: [String] = ["ru", "en", "es"]
    public var lastRequest: (text: String, from: String?, to: String)?
    
    public init() {}
    
    public func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String {
        translateCallCount += 1
        lastRequest = (text, sourceLanguage, targetLanguage)
        
        if translateDelay > 0 {
            try await Task.sleep(nanoseconds: UInt64(translateDelay * 1_000_000_000))
        }
        
        if shouldThrow {
            throw LocalizerError.translationUnavailable
        }
        
        let cacheKey = "\(sourceLanguage ?? "auto"):\(targetLanguage):\(text)"
        return mockTranslations[cacheKey] ?? "Translated: \(text)"
    }
    
    public func isLanguageSupported(_ languageCode: String) -> Bool {
        supportedLanguagesValue.contains(languageCode)
    }
    
    public var isModelLoaded: Bool {
        isModelLoadedValue
    }
    
    public var supportedLanguages: [String] {
        supportedLanguagesValue
    }
    
    public func preloadModel(for languageCode: String) async throws {
        if !supportedLanguagesValue.contains(languageCode) {
            throw LocalizerError.modelNotLoaded
        }
        try await Task.sleep(nanoseconds: 50_000_000)
    }
    
    // Test helpers
    public func setTranslation(_ text: String, translation: String, from: String? = nil, to: String = "ru") {
        let cacheKey = "\(from ?? "auto"):\(to):\(text)"
        mockTranslations[cacheKey] = translation
    }
    
    public func reset() {
        translateCallCount = 0
        mockTranslations = [:]
        shouldThrow = false
        translateDelay = 0
        isModelLoadedValue = true
        supportedLanguagesValue = ["ru", "en", "es"]
        lastRequest = nil
    }
}
