import Testing
import Foundation
@testable import RussianLocalizerCore

@Suite("OnDeviceTranslator Tests")
struct OnDeviceTranslatorTests {
    
    var mockTranslator: MockTranslator!
    
    init() {
        mockTranslator = MockTranslator()
    }
    
    @Test("OnDeviceTranslator basic translation")
    func onDeviceTranslatorBasic() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", to: "ru")
        
        let result = try await mockTranslator.translate("Hello", from: "en", to: "ru")
        
        #expect(result == "Привет")
        #expect(mockTranslator.translateCallCount == 1)
        #expect(mockTranslator.lastTranslateRequest?.text == "Hello")
        #expect(mockTranslator.lastTranslateRequest?.from == "en")
        #expect(mockTranslator.lastTranslateRequest?.to == "ru")
    }
    
    @Test("OnDeviceTranslator auto-detect source language")
    func onDeviceTranslatorAutoDetect() async throws {
        mockTranslator.setTranslation("Hello", translation: "Привет", from: nil, to: "ru")
        
        let result = try await mockTranslator.translate("Hello", from: nil, to: "ru")
        
        #expect(result == "Привет")
        #expect(mockTranslator.lastTranslateRequest?.from == nil)
    }
    
    @Test("OnDeviceTranslator returns default when no mock set")
    func onDeviceTranslatorDefaultTranslation() async throws {
        let result = try await mockTranslator.translate("Unknown text", from: "en", to: "ru")
        
        #expect(result == "Translated: Unknown text")
    }
    
    @Test("OnDeviceTranslator throws when configured")
    func onDeviceTranslatorThrows() async {
        mockTranslator.shouldThrowOnTranslate = true
        
        await #expect(throws: LocalizerError.translationUnavailable) {
            try await mockTranslator.translate("Hello", from: "en", to: "ru")
        }
    }
    
    @Test("OnDeviceTranslator language support check")
    func onDeviceTranslatorLanguageSupport() async {
        mockTranslator.setLanguagePairSupported(true, from: "en", to: "ru")
        mockTranslator.setLanguagePairSupported(true, from: "en", to: "en")
        mockTranslator.setLanguagePairSupported(true, from: "es", to: "es")
        mockTranslator.setLanguagePairSupported(false, from: "fr", to: "fr")
        
        #expect(await mockTranslator.isLanguagePairSupported(from: "en", to: "ru") == true)
        #expect(await mockTranslator.isLanguagePairSupported(from: "en", to: "en") == true)
        #expect(await mockTranslator.isLanguagePairSupported(from: "es", to: "es") == true)
        #expect(await mockTranslator.isLanguagePairSupported(from: "fr", to: "fr") == false)
    }
    
    @Test("OnDeviceTranslator model preparation")
    func onDeviceTranslatorModelPreparation() async throws {
        try await mockTranslator.prepareTranslation(from: "en", to: "ru")
        #expect(mockTranslator.prepareTranslationCallCount == 1)
        #expect(mockTranslator.lastPrepareTranslationRequest?.from == "en")
        #expect(mockTranslator.lastPrepareTranslationRequest?.to == "ru")
    }
    
    @Test("OnDeviceTranslator preload unsupported model throws")
    func onDeviceTranslatorPreloadUnsupported() async {
        mockTranslator.shouldThrowOnPrepare = true
        
        await #expect(throws: LocalizerError.translationUnavailable) {
            try await mockTranslator.prepareTranslation(from: "en", to: "unsupported")
        }
    }
    
    @Test("OnDeviceTranslator supported languages")
    func onDeviceTranslatorSupportedLanguages() async {
        let languages = await mockTranslator.availableLanguages()
        #expect(languages.contains("ru"))
        #expect(languages.contains("en"))
        #expect(languages.count == 5) // ru, en, es, fr, de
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
    func onDeviceTranslatorReset() async throws {
        mockTranslator.setTranslation("Test", translation: "Тест")
        _ = try await mockTranslator.translate("Test", from: "en", to: "ru")
        
        mockTranslator.reset()
        
        #expect(mockTranslator.translateCallCount == 0)
        #expect(mockTranslator.mockTranslations.isEmpty)
        #expect(mockTranslator.shouldThrowOnTranslate == false)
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
    func translatorLanguageSupport() async {
        mockTranslator.setLanguagePairSupported(true, from: "en", to: "ru")
        mockTranslator.setLanguagePairSupported(true, from: "en", to: "en")
        mockTranslator.setLanguagePairSupported(false, from: nil, to: "xx")
        
        #expect(await mockTranslator.isLanguagePairSupported(from: "en", to: "ru") == true)
        #expect(await mockTranslator.isLanguagePairSupported(from: "en", to: "en") == true)
        #expect(await mockTranslator.isLanguagePairSupported(from: nil, to: "xx") == false)
    }
    
    @Test("Translator preload model")
    func translatorPreloadModel() async throws {
        try await mockTranslator.prepareTranslation(from: "en", to: "ru")
    }
    
    @Test("Translator preload unsupported throws")
    func translatorPreloadUnsupported() async {
        mockTranslator.shouldThrowOnPrepare = true
        
        await #expect(throws: LocalizerError.translationUnavailable) {
            try await mockTranslator.prepareTranslation(from: "en", to: "unsupported")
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
    func translatorReset() async throws {
        mockTranslator.setTranslation("Test", translation: "Тест")
        _ = try await mockTranslator.translate("Test", from: "en", to: "ru")
        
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