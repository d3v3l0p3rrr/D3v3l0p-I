import Testing
import Foundation
import CustomDump
@testable import RussianLocalizerCore
@testable import RussianLocalizerUI

@Suite("RussianLocalizer Core Tests")
struct RussianLocalizerTests {
    
    @Test("Configuration default values")
    func configurationDefaults() {
        let config = LocalizerConfiguration()
        
        #expect(config.isEnabled == true)
        #expect(config.targetLanguage == .russian)
        #expect(config.translationMode == .automatic)
        #expect(config.overlayStyle == .inline)
        #expect(config.performanceMode == .balanced)
        #expect(config.excludedApps.isEmpty)
        #expect(config.minConfidence == 0.7)
        #expect(config.translationDelay == 0.3)
    }
    
    @Test("TargetLanguage display names")
    func targetLanguageDisplayNames() {
        #expect(LocalizerConfiguration.TargetLanguage.russian.displayName == "Русский")
        #expect(LocalizerConfiguration.TargetLanguage.english.displayName == "English")
        #expect(LocalizerConfiguration.TargetLanguage.spanish.displayName == "Español")
    }
    
    @Test("TargetLanguage locale")
    func targetLanguageLocale() {
        let ruLocale = LocalizerConfiguration.TargetLanguage.russian.locale
        #expect(ruLocale.identifier == "ru")
        
        let enLocale = LocalizerConfiguration.TargetLanguage.english.locale
        #expect(enLocale.identifier == "en")
    }
    
    @Test("TranslationMode icons")
    func translationModeIcons() {
        #expect(LocalizerConfiguration.TranslationMode.automatic.icon == "wand.and.stars")
        #expect(LocalizerConfiguration.TranslationMode.onDemand.icon == "hand.tap")
        #expect(LocalizerConfiguration.TranslationMode.hybrid.icon == "rectangle.lefthalf.filled")
    }
    
    @Test("PerformanceMode scan intervals")
    func performanceModeScanIntervals() {
        #expect(LocalizerConfiguration.PerformanceMode.powerSave.scanInterval == 2.0)
        #expect(LocalizerConfiguration.PerformanceMode.balanced.scanInterval == 0.5)
        #expect(LocalizerConfiguration.PerformanceMode.quality.scanInterval == 0.2)
    }
    
    @Test("PerformanceMode OCR revisions")
    func performanceModeOCRRevisions() {
        #expect(LocalizerConfiguration.PerformanceMode.powerSave.ocrRevision == VNRecognizeTextRequestRevision1)
        #expect(LocalizerConfiguration.PerformanceMode.balanced.ocrRevision == VNRecognizeTextRequestRevision2)
        #expect(LocalizerConfiguration.PerformanceMode.quality.ocrRevision == VNRecognizeTextRequestRevision3)
    }
    
    @Test("TextElement creation and properties")
    func textElementProperties() {
        let element = TextElement(
            boundingBox: CGRect(x: 10, y: 20, width: 100, height: 30),
            originalText: "Hello World",
            translatedText: "Привет Мир",
            confidence: 0.95,
            source: .accessibility(AXUIElementWrapper())
        )
        
        #expect(element.originalText == "Hello World")
        #expect(element.translatedText == "Привет Мир")
        #expect(element.displayText == "Привет Мир")
        #expect(element.isTranslated == true)
        #expect(element.confidence == 0.95)
    }
    
    @Test("TextElement without translation")
    func textElementWithoutTranslation() {
        let element = TextElement(
            boundingBox: .zero,
            originalText: "Untranslated",
            confidence: 0.8
        )
        
        #expect(element.translatedText == nil)
        #expect(element.displayText == "Untranslated")
        #expect(element.isTranslated == false)
    }
    
    @Test("ScreenTextSnapshot translatable elements")
    func screenTextSnapshotFiltering() {
        let elements = [
            TextElement(boundingBox: .zero, originalText: "Text 1", translatedText: "Текст 1"),
            TextElement(boundingBox: .zero, originalText: "", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "   ", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "Text 2", translatedText: nil),
        ]
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: CGRect(x: 0, y: 0, width: 390, height: 844)
        )
        
        let translatable = snapshot.translatableElements
        #expect(translatable.count == 2)
        #expect(translatable[0].originalText == "Text 1")
        #expect(translatable[1].originalText == "Text 2")
    }
    
    @Test("LocalizerError descriptions")
    func localizerErrorDescriptions() {
        #expect(LocalizerError.accessibilityPermissionDenied.errorDescription?.contains("Universal Access") == true)
        #expect(LocalizerError.screenCapturePermissionDenied.errorDescription?.contains("запись экрана") == true)
        #expect(LocalizerError.translationUnavailable.errorDescription?.contains("перевод недоступен") == true)
        #expect(LocalizerError.modelNotLoaded.errorDescription?.contains("не загружена") == true)
    }
    
    @Test("Configuration Codable roundtrip")
    func configurationCodable() throws {
        var config = LocalizerConfiguration()
        config.targetLanguage = .english
        config.translationMode = .onDemand
        config.overlayStyle = .tooltip
        config.performanceMode = .quality
        config.excludedApps = ["com.apple.MobileSMS", "com.whatsapp.WhatsApp"]
        config.minConfidence = 0.85
        config.translationDelay = 0.5
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(config)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(LocalizerConfiguration.self, from: data)
        
        #expect(decoded.targetLanguage == .english)
        #expect(decoded.translationMode == .onDemand)
        #expect(decoded.overlayStyle == .tooltip)
        #expect(decoded.performanceMode == .quality)
        #expect(decoded.excludedApps == ["com.apple.MobileSMS", "com.whatsapp.WhatsApp"])
        #expect(decoded.minConfidence == 0.85)
        #expect(decoded.translationDelay == 0.5)
    }
    
    @Test("PermissionStatus equality")
    func permissionStatusEquality() {
        #expect(PermissionStatus.granted == .granted)
        #expect(PermissionStatus.denied != .granted)
        #expect(PermissionStatus.notDetermined != .restricted)
    }
}

@Suite("ConfigurationStore Tests")
struct ConfigurationStoreTests {
    
    @Test("ConfigurationStore load/save")
    func configurationStorePersistence() async {
        let suiteName = "test.russianlocalizer.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        // Modify config
        await store.update { config in
            config.targetLanguage = .english
            config.performanceMode = .quality
            config.excludedApps = ["test.app"]
        }
        
        // Verify
        let config = await store.configuration
        #expect(config.targetLanguage == .english)
        #expect(config.performanceMode == .quality)
        #expect(config.excludedApps == ["test.app"])
        
        // Cleanup
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore reset")
    func configurationStoreReset() async {
        let suiteName = "test.russianlocalizer.reset.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        await store.update { config in
            config.isEnabled = false
            config.targetLanguage = .spanish
        }
        
        await store.reset()
        
        let config = await store.configuration
        #expect(config.isEnabled == true)
        #expect(config.targetLanguage == .russian)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
}

@Suite("OverlayController Tests")
struct OverlayControllerTests {
    
    @Test("OverlayController show/hide")
    func overlayControllerBasic() async {
        let controller = OverlayControllerImpl()
        
        let elements = [
            TextElement(boundingBox: CGRect(x: 0, y: 0, width: 100, height: 30), originalText: "Test", translatedText: "Тест"),
            TextElement(boundingBox: CGRect(x: 0, y: 50, width: 200, height: 40), originalText: "Another", translatedText: "Другой"),
        ]
        
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        
        // Should not crash
        controller.showTranslations(elements, in: bounds)
        controller.updateTranslations(elements)
        controller.hideAll()
        controller.setStyle(.tooltip)
    }
}