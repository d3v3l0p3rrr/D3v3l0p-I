import Foundation
import Combine
import os.log

/// Main orchestrator coordinating all localizer components
public final class LocalizerOrchestratorImpl: LocalizerOrchestrator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Orchestrator")
    
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager
    private let accessibilityExtractor: AccessibilityTextExtractor
    private let visionExtractor: VisionOCRExtractor
    private let translator: Translator
    private let overlayController: OverlayController
    
    private let stateSubject = CurrentValueSubject<LocalizerState, Never>(LocalizerState())
    private var extractorTasks: [Task<Void, Never>] = []
    private var translationTask: Task<Void, Never>?
    private var currentConfig: LocalizerConfiguration
    
    public var state: LocalizerState {
        get async { stateSubject.value }
    }
    
    public var statePublisher: AnyPublisher<LocalizerState, Never> {
        stateSubject.eraseToAnyPublisher()
    }
    
    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager,
        accessibilityExtractor: AccessibilityTextExtractor,
        visionExtractor: VisionOCRExtractor,
        translator: Translator,
        overlayController: OverlayController
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager
        self.accessibilityExtractor = accessibilityExtractor
        self.visionExtractor = visionExtractor
        self.translator = translator
        self.overlayController = overlayController
        self.currentConfig = LocalizerConfiguration()
    }
    
    public func start() async throws {
        logger.info("Starting localizer orchestrator")
        
        // Load initial config
        currentConfig = await configurationStore.configuration
        
        // Check permissions
        let accessibilityStatus = await permissionManager.accessibilityStatus
        guard accessibilityStatus == .granted else {
            logger.error("Accessibility permission required")
            await updateState { $0.lastError = .accessibilityPermissionDenied }
            throw LocalizerError.accessibilityPermissionDenied
        }
        
        // Start accessibility extractor (primary)
        try await accessibilityExtractor.start()
        
        // Start vision extractor (fallback) if enabled
        if currentConfig.performanceMode != .powerSave {
            let visionStatus = await permissionManager.screenCaptureStatus
            if visionStatus == .granted {
                try? await visionExtractor.start()
            }
        }
        
        // Start translation pipeline
        startTranslationPipeline()
        
        // Watch config changes
        Task { [weak self] in
            await self?.watchConfiguration()
        }
        
        await updateState { $0.isScanning = true }
        logger.info("Localizer started successfully")
    }
    
    public func stop() async {
        logger.info("Stopping localizer orchestrator")
        
        for task in extractorTasks {
            task.cancel()
        }
        extractorTasks.removeAll()
        
        translationTask?.cancel()
        translationTask = nil
        
        await accessibilityExtractor.stop()
        await visionExtractor.stop()
        overlayController.hideAll()
        
        await updateState { $0.isScanning = false }
        logger.info("Localizer stopped")
    }
    
    public func toggle() async {
        let newValue = !(await configurationStore.configuration).isEnabled
        await configurationStore.update { $0.isEnabled = newValue }
    }
    
    public func translateSelection(at point: CGPoint) async -> String? {
        // For on-demand mode: find element at point and translate
        guard let snapshot = await accessibilityExtractor.snapshots.first(where: { _ in true }) else {
            return nil
        }
        
        let element = snapshot.translatableElements.first { element in
            element.boundingBox.contains(point)
        }
        
        guard let element = element else { return nil }
        
        do {
            let translated = try await translator.translate(
                element.originalText,
                from: nil, // auto-detect
                to: currentConfig.targetLanguage.rawValue
            )
            return translated
        } catch {
            logger.error("On-demand translation failed: \(error.localizedDescription)")
            return nil
        }
    }
    
    private func watchConfiguration() async {
        for await config in await configurationStore.configurationPublisher.values {
            currentConfig = config
            
            if !config.isEnabled {
                await stop()
                break
            }
            
            // Update overlay style
            overlayController.setStyle(config.overlayStyle)
            
            // Restart extractors if performance mode changed
            // (simplified - would need proper restart logic)
        }
    }
    
    private func startTranslationPipeline() {
        translationTask = Task { [weak self] in
            await self?.runTranslationPipeline()
        }
    }
    
    private func runTranslationPipeline() async {
        // Merge snapshots from both extractors
        let accessibilityStream = accessibilityExtractor.snapshots
        let visionStream = visionExtractor.snapshots
        
        // For simplicity, use accessibility as primary, vision as supplement
        for await snapshot in accessibilityStream {
            guard !Task.isCancelled else { break }
            await processSnapshot(snapshot)
        }
    }
    
    private func processSnapshot(_ snapshot: ScreenTextSnapshot) async {
        let config = currentConfig
        
        // Filter elements needing translation
        let needsTranslation = snapshot.translatableElements.filter { element in
            element.translatedText == nil && element.confidence >= config.minConfidence
        }
        
        guard !needsTranslation.isEmpty else {
            // Update overlay with existing translations
            overlayController.showTranslations(snapshot.elements, in: snapshot.screenBounds)
            return
        }
        
        // Translate in batches
        let texts = needsTranslation.map { $0.originalText }
        
        do {
            let translations = try await translator.translateBatch(
                texts,
                from: nil, // auto-detect
                to: config.targetLanguage.rawValue
            )
            
            // Merge translations back
            var updatedElements = snapshot.elements
            for (index, element) in needsTranslation.enumerated() {
                if index < translations.count {
                    if let elementIndex = updatedElements.firstIndex(where: { $0.id == element.id }) {
                        updatedElements[elementIndex] = TextElement(
                            boundingBox: element.boundingBox,
                            originalText: element.originalText,
                            translatedText: translations[index],
                            confidence: element.confidence,
                            source: element.source,
                            timestamp: element.timestamp
                        )
                    }
                }
            }
            
            await updateState { state in
                state.currentSnapshot = ScreenTextSnapshot(
                    elements: updatedElements,
                    screenBounds: snapshot.screenBounds,
                    timestamp: snapshot.timestamp,
                    sourceApp: snapshot.sourceApp
                )
                state.translatedCount += translations.count
                state.currentApp = snapshot.sourceApp
            }
            
            overlayController.showTranslations(updatedElements, in: snapshot.screenBounds)
            
        } catch {
            logger.error("Translation pipeline error: \(error.localizedDescription)")
            await updateState { $0.lastError = .translationUnavailable }
        }
    }
    
    private func updateState(_ block: @escaping @Sendable (inout LocalizerState) -> Void) async {
        var state = stateSubject.value
        block(&state)
        stateSubject.send(state)
    }
}