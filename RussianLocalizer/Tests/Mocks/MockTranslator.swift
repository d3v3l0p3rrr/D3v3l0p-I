import Foundation
@testable import RussianLocalizerCore

/// Mock Translator for testing
public final class MockTranslator: Translator, @unchecked Sendable {
    public var translateCallCount = 0
    public var translateBatchCallCount = 0
    public var isLanguagePairSupportedCallCount = 0
    public var prepareTranslationCallCount = 0
    public var availableLanguagesCallCount = 0
    public var clearCacheCallCount = 0
    public var cacheStatisticsCallCount = 0
    public var invalidateSessionCallCount = 0
    public var invalidateAllSessionsCallCount = 0

    public var mockTranslations: [String: String] = [:]
    public var mockBatchTranslations: [String] = []
    public var shouldThrowOnTranslate = false
    public var shouldThrowOnBatchTranslate = false
    public var shouldThrowOnPrepare = false
    public var translateDelay: TimeInterval = 0
    public var lastTranslateRequest: (text: String, from: String?, to: String)?
    public var lastBatchTranslateRequest: (texts: [String], from: String?, to: String)?
    public var lastIsLanguagePairSupportedRequest: (from: String?, to: String)?
    public var lastPrepareTranslationRequest: (from: String?, to: String)?
    public var availableLanguagesValue: [String] = ["ru", "en", "es", "fr", "de"]
    public var languagePairSupportMap: [String: Bool] = [:]
    public var progressStreams: [String: AsyncStream<TranslationProgress>.Continuation] = [:]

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

    public func isLanguagePairSupported(from: String?, to: String) async -> Bool {
        isLanguagePairSupportedCallCount += 1
        lastIsLanguagePairSupportedRequest = (from, to)

        let key = "\(from ?? "auto"):\(to)"
        if let supported = languagePairSupportMap[key] {
            return supported
        }
        return availableLanguagesValue.contains(to) && (from == nil || availableLanguagesValue.contains(from!))
    }

    public func prepareTranslation(from: String?, to: String) async throws {
        prepareTranslationCallCount += 1
        lastPrepareTranslationRequest = (from, to)

        if shouldThrowOnPrepare {
            throw LocalizerError.translationUnavailable
        }

        // Simulate model preparation
        try await Task.sleep(nanoseconds: 100_000_000)
    }

    public func availableLanguages() async -> [String] {
        availableLanguagesCallCount += 1
        return availableLanguagesValue
    }

    public func progressStream(for targetLanguage: String, from sourceLanguage: String?) -> AsyncStream<TranslationProgress> {
        let pair = "\(sourceLanguage ?? "auto"):\(targetLanguage)"
        return AsyncStream { continuation in
            progressStreams[pair] = continuation
            continuation.onTermination = { @Sendable _ in
                Task { [weak self] in
                    self?.progressStreams.removeValue(forKey: pair)
                }
            }
        }
    }

    public func clearCache() async {
        clearCacheCallCount += 1
        mockTranslations.removeAll()
        mockBatchTranslations.removeAll()
    }

    public func cacheStatistics() async -> CacheStatistics {
        cacheStatisticsCallCount += 1
        return CacheStatistics(count: mockTranslations.count, maxSize: 1000, hitRate: 0.5)
    }

    public func invalidateSession(from: String?, to: String) async {
        invalidateSessionCallCount += 1
    }

    public func invalidateAllSessions() async {
        invalidateAllSessionsCallCount += 1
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

    public func setLanguagePairSupported(_ supported: Bool, from: String?, to: String) {
        let key = "\(from ?? "auto"):\(to)"
        languagePairSupportMap[key] = supported
    }

    public func reset() {
        translateCallCount = 0
        translateBatchCallCount = 0
        isLanguagePairSupportedCallCount = 0
        prepareTranslationCallCount = 0
        availableLanguagesCallCount = 0
        clearCacheCallCount = 0
        cacheStatisticsCallCount = 0
        invalidateSessionCallCount = 0
        invalidateAllSessionsCallCount = 0
        mockTranslations = [:]
        mockBatchTranslations = []
        shouldThrowOnTranslate = false
        shouldThrowOnBatchTranslate = false
        shouldThrowOnPrepare = false
        translateDelay = 0
        lastTranslateRequest = nil
        lastBatchTranslateRequest = nil
        lastIsLanguagePairSupportedRequest = nil
        lastPrepareTranslationRequest = nil
        availableLanguagesValue = ["ru", "en", "es", "fr", "de"]
        languagePairSupportMap = [:]
        progressStreams = [:]
    }
}