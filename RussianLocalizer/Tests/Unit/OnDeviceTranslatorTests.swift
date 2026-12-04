import Testing
import Foundation
@testable import RussianLocalizerCore

@Suite("OnDeviceTranslator Tests")
struct OnDeviceTranslatorTests {
    
    var mockTranslator: MockOnDeviceTranslator!
    
    init() {
        mockTranslator = MockOnDeviceTranslator()
    }
    
    @Test("OnDeviceTranslator basic translation")
    func onDeviceTranslatorBasic() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", to: "ru")
        
        let result = try await mockTranslator.translate("Hello", from: "en", to: "ru")
        
        #expect(result == "Привет")
        #expect(mockTranslator.translateCallCount == 1)
        #expect(mockTranslator.lastRequest?.text == "Hello")
        #expect(mockTranslator.lastRequest?.from == "en")
        #expect(mockTranslator.lastRequest?.to == "ru")
    }
    
    @Test("OnDeviceTranslator auto-detect source language")
    func onDeviceTranslatorAutoDetect() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", from: nil, to: "ru")
        
        let result = try await mockTranslator.translate("Hello", from: nil, to: "ru")
        
        #expect(result == "Привет")
        #expect(mockTranslator.lastRequest?.from == nil)
    }
    
    @Test("OnDeviceTranslator returns default when no mock set")
    func onDeviceTranslatorDefaultTranslation() async throws {
        let result = try await mockTranslator.translate("Unknown text", from: "en", to: "ru")
        
        #expect(result == "Translated: Unknown text")
    }
    
    @Test("OnDeviceTranslator throws when configured")
    func onDeviceTranslatorThrows() async {
        mockTranslator.shouldThrow = true
        
        await #expect(throws: LocalizerError.translationUnavailable) {
            try await mockTranslator.translate("Hello", from: "en", to: "ru")
        }
    }
    
    @Test("OnDeviceTranslator language support check")
    func onDeviceTranslatorLanguageSupport() {
        #expect(mockTranslator.isLanguageSupported("ru") == true)
        #expect(mockTranslator.isLanguageSupported("en") == true)
        #expect(mockTranslator.isLanguageSupported("es") == true)
        #expect(mockTranslator.isLanguageSupported("fr") == false)
    }
    
    @Test("OnDeviceTranslator model loaded status")
    func onDeviceTranslatorModelLoaded() {
        #expect(mockTranslator.isModelLoaded == true)
        
        mockTranslator.isModelLoadedValue = false
        #expect(mockTranslator.isModelLoaded == false)
    }
    
    @Test("OnDeviceTranslator supported languages")
    func onDeviceTranslatorSupportedLanguages() {
        let languages = mockTranslator.supportedLanguages
        #expect(languages.contains("ru"))
        #expect(languages.contains("en"))
        #expect(languages.count == 3)
    }
    
    @Test("OnDeviceTranslator preload model")
    func onDeviceTranslatorPreloadModel() async throws {
        try await mockTranslator.preloadModel(for: "ru")
        #expect(mockTranslator.isModelLoadedValue == true)
    }
    
    @Test("OnDeviceTranslator preload unsupported model throws")
    func onDeviceTranslatorPreloadUnsupported() async {
        await #expect(throws: LocalizerError.modelNotLoaded) {
            try await mockTranslator.preloadModel(for: "unsupported")
        }
    }
    
    @Test("OnDeviceTranslator translate delay simulation")
    func onDeviceTranslatorDelay() async throws {
        mockTranslator.translateDelay = 0.1
        mockTranslator.setTranslation("Test", translation: "Тест")
        
        let start = Date()
        _ = try await mockTranslator.translate("Test", from: "en", to: "ru")
        let elapsed = Date().timeIntervalSince(start)
        
        #expect(elapsed >= 0.1)
    }
    
    @Test("OnDeviceTranslator reset clears state")
    func onDeviceTranslatorReset() {
        mockTranslator.setTranslation("Test", translation: "Тест")
        _ = try? await mockTranslator.translate("Test", from: "en", to: "ru")
        
        mockTranslator.reset()
        
        #expect(mockTranslator.translateCallCount == 0)
        #expect(mockTranslator.mockTranslations.isEmpty)
        #expect(mockTranslator.shouldThrow == false)
    }
}

@Suite("Translator (Protocol) Tests")
struct TranslatorProtocolTests {
    
    var mockTranslator: MockTranslator!
    
    init() {
        mockTranslator = MockTranslator()
    }
    
    @Test("Translator basic translation")
    func translatorBasic() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", from: "en", to: "ru")
        
        let result = try await mockTranslator.translate("Hello", from: "en", to: "ru")
        
        #expect(result == "Привет")
        #expect(mockTranslator.translateCallCount == 1)
    }
    
    @Test("Translator batch translation")
    func translatorBatch() async throws {
        mockTranslator.setBatchTranslations(["Привет", "Мир"])
        
        let results = try await mockTranslator.translateBatch(["Hello", "World"], from: "en", to: "ru")
        
        #expect(results == ["Привет", "Мир"])
        #expect(mockTranslator.translateBatchCallCount == 1)
        #expect(mockTranslator.lastBatchTranslateRequest?.texts == ["Hello", "World"])
    }
    
    @Test("Translator batch uses individual mocks when batch not set")
    func translatorBatchIndividualMocks() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", from: "en", to: "ru")
        mockTranslator.setTranslation("World", translation: "Мир", from: "en", to: "ru")
        
        let results = try await mockTranslator.translateBatch(["Hello", "World"], from: "en", to: "ru")
        
        #expect(results == ["Привет", "Мир"])
    }
    
    @Test("Translator throws on batch when configured")
    func translatorBatchThrows() async {
        mockTranslator.shouldThrowOnBatchTranslate = true
        
        await #expect(throws: LocalizerError.translationUnavailable) {
            try await mockTranslator.translateBatch(["Hello"], from: "en", to: "ru")
        }
    }
    
    @Test("Translator language support")
    func translatorLanguageSupport() {
        #expect(mockTranslator.isLanguageSupported("ru") == true)
        #expect(mockTranslator.isLanguageSupported("en") == true)
        #expect(mockTranslator.isLanguageSupported("xx") == false)
    }
    
    @Test("Translator preload model")
    func translatorPreloadModel() async throws {
        try await mockTranslator.preloadModel(for: "ru")
    }
    
    @Test("Translator preload unsupported throws")
    func translatorPreloadUnsupported() async {
        await #expect(throws: LocalizerError.modelNotLoaded) {
            try await mockTranslator.preloadModel(for: "unsupported")
        }
    }
    
    @Test("Translator translate delay")
    func translatorDelay() async throws {
        mockTranslator.translateDelay = 0.05
        mockTranslator.setTranslation("Test", translation: "Тест")
        
        let start = Date()
        _ = try await mockTranslator.translate("Test", from: "en", to: "ru")
        let elapsed = Date().timeIntervalSince(start)
        
        #expect(elapsed >= 0.05)
    }
    
    @Test("Translator cache behavior")
    func translatorCache() async throws {
        mockTranslator.setTranslation("Cached", translation: "Кэшировано", from: "en", to: "ru")
        
        let result1 = try await mockTranslator.translate("Cached", from: "en", to: "ru")
        let result2 = try await mockTranslator.translate("Cached", from: "en", to: "ru")
        
        #expect(result1 == "Кэшировано")
        #expect(result2 == "Кэшировано")
        #expect(mockTranslator.translateCallCount == 2)
    }
    
    @Test("Translator fallback to default when no specific mock")
    func translatorFallback() async throws {
        mockTranslator.setDefaultTranslation("Default text", translation: "Текст по умолчанию")
        
        let result = try await mockTranslator.translate("Default text", from: "en", to: "ru")
        
        #expect(result == "Текст по умолчанию")
    }
    
    @Test("Translator reset")
    func translatorReset() {
        mockTranslator.setTranslation("Test", translation: "Тест")
        _ = try? await mockTranslator.translate("Test", from: "en", to: "ru")
        
        mockTranslator.reset()
        
        #expect(mockTranslator.translateCallCount == 0)
        #expect(mockTranslator.translateBatchCallCount == 0)
        #expect(mockTranslator.mockTranslations.isEmpty)
    }
}

@Suite("Translation Caching Tests")
struct TranslationCachingTests {
    
    var mockTranslator: MockTranslator!
    
    init() {
        mockTranslator = MockTranslator()
    }
    
    @Test("Translation cache hit")
    func translationCacheHit() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", from: "en", to: "ru")
        
        let result1 = try await mockTranslator.translate("Hello", from: "en", to: "ru")
        let result2 = try await mockTranslator.translate("Hello", from: "en", to: "ru")
        
        #expect(result1 == result2)
        #expect(result1 == "Привет")
    }
    
    @Test("Translation cache miss falls back to default")
    func translationCacheMiss() async throws {
        mockTranslator.setDefaultTranslation("Fallback", translation: "Резервный")
        
        let result = try await mockTranslator.translate("Fallback", from: "en", to: "ru")
        
        #expect(result == "Резервный")
    }
    
    @Test("Batch translation uses cache")
    func batchTranslationCache() async throws {
        mockTranslator.setTranslation("Text 1", translation: "Текст 1", from: "en", to: "ru")
        mockTranslator.setTranslation("Text 2", translation: "Текст 2", from: "en", to: "ru")
        
        let results = try await mockTranslator.translateBatch(["Text 1", "Text 2"], from: "en", to: "ru")
        
        #expect(results == ["Текст 1", "Текст 2"])
    }
    
    @Test("Cache key includes source and target language")
    func cacheKeyIncludesLanguages() async throws {
        mockTranslator.setTranslation("Same", translation: "Один", from: "en", to: "ru")
        mockTranslator.setTranslation("Same", translation: "Uno", from: "en", to: "es")
        
        let resultRu = try await mockTranslator.translate("Same", from: "en", to: "ru")
        let resultEs = try await mockTranslator.translate("Same", from: "en", to: "es")
        
        #expect(resultRu == "Один")
        #expect(resultEs == "Uno")
    }
}
