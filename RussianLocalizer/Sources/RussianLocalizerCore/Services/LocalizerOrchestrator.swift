import Foundation
import os.log

/// Production-ready orchestrator with actor-isolated state and structured concurrency
/// Coordinates: extractors → translator → overlay with backpressure handling
public final class LocalizerOrchestratorImpl: LocalizerOrchestrator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Orchestrator")

    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager
    private let accessibilityExtractor: AccessibilityTextExtractor
    private let visionExtractor: VisionOCRExtractor
    private let translator: Translator
    private let overlayController: OverlayController

    // Actor-isolated state
    private let state = OrchestratorState()
    private let pipeline = TranslationPipeline()

    public var statePublisher: AnyPublisher<LocalizerState, Never> {
        state.publisher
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
    }

    // MARK: - Lifecycle

    public func start() async throws {
        logger.info("Starting localizer orchestrator")

        // Load initial config
        let config = await configurationStore.configuration
        await state.setConfig(config)

        // Check permissions
        let a11yStatus = await permissionManager.accessibilityStatus
        guard a11yStatus == .granted || a11yStatus == .notDetermined else {
            await state.setError(.accessibilityPermissionDenied)
            throw LocalizerError.accessibilityPermissionDenied
        }

        // Start extractors with structured concurrency
        try await withThrowingTaskGroup(of: Void.self) { group in
            // Accessibility extractor (primary)
            group.addTask { [weak self] in
                guard let self else { return }
                try await self.accessibilityExtractor.start()
            }

            // Vision extractor (fallback) - only if not power save
            if config.performanceMode != .powerSave {
                group.addTask { [weak self] in
                    guard let self else { return }
                    let visionStatus = await self.permissionManager.screenCaptureStatus
                    if visionStatus == .granted {
                        try? await self.visionExtractor.start()
                    }
                }
            }

            // Start translation pipeline
            group.addTask { [weak self] in
                guard let self else { return }
                await self.pipeline.run(
                    accessibilityStream: self.accessibilityExtractor.snapshots,
                    visionStream: self.visionExtractor.snapshots,
                    translator: self.translator,
                    overlay: self.overlayController,
                    state: self.state
                )
            }

            // Config watcher
            group.addTask { [weak self] in
                guard let self else { return }
                await self.watchConfiguration()
            }

            // Wait for all to start (first completion)
            try await group.next()
        }

        await state.setScanning(true)
        logger.info("Localizer started successfully")
    }

    public func stop() async {
        logger.info("Stopping localizer orchestrator")
        await state.setScanning(false)

        // Cancel pipeline (cancels all child tasks)
        await pipeline.cancel()

        // Stop extractors
        await accessibilityExtractor.stop()
        await visionExtractor.stop()

        // Hide overlay
        overlayController.hideAll()

        logger.info("Localizer stopped")
    }

    public func pause() async {
        logger.info("Pausing localizer orchestrator")
        
        // Pause pipeline (stops processing but keeps extractors ready)
        await pipeline.pause()

        // Stop extractors to save battery
        await accessibilityExtractor.stop()
        await visionExtractor.stop()

        // Hide overlay
        overlayController.hideAll()

        logger.info("Localizer paused")
    }

    public func resume() async {
        logger.info("Resuming localizer orchestrator")

        // Restart extractors
        do {
            try await accessibilityExtractor.start()
            
            let config = await state.config
            if config.performanceMode != .powerSave {
                let visionStatus = await permissionManager.screenCaptureStatus
                if visionStatus == .granted {
                    try? await visionExtractor.start()
                }
            }
        } catch {
            logger.error("Failed to resume extractors: \(error.localizedDescription)")
        }

        // Resume pipeline with current streams
        await pipeline.resume(
            accessibilityStream: accessibilityExtractor.snapshots,
            visionStream: visionExtractor.snapshots,
            translator: translator,
            overlay: overlayController,
            state: state
        )

        logger.info("Localizer resumed")
    }

    public func toggle() async {
        let config = await configurationStore.configuration
        await configurationStore.update { $0.isEnabled = !config.isEnabled }
    }

    public func translateSelection(at point: CGPoint) async -> String? {
        // Get latest snapshot from accessibility extractor
        let snapshot = await accessibilityExtractor.snapshots.first(where: { _ in true })
        guard let snapshot else { return nil }

        let element = snapshot.translatableElements.first { $0.boundingBox.contains(point) }
        guard let element else { return nil }

        do {
            let config = await state.config
            return try await translator.translate(
                element.originalText,
                from: nil,
                to: config.targetLanguage.rawValue
            )
        } catch {
            logger.error("On-demand translation failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Configuration Watcher

    private func watchConfiguration() async {
        for await config in await configurationStore.configurationPublisher.values {
            await state.setConfig(config)

            if !config.isEnabled {
                await stop()
                break
            }

            // Update overlay style
            overlayController.setStyle(config.overlayStyle)

            // Restart extractors if performance mode changed
            // (handled by pipeline restart on next start)
        }
    }

    // MARK: - State Access (for protocol conformance)

    public var state: LocalizerState {
        get async { await state.currentState }
    }
}

// MARK: - Actor: Orchestrator State

private actor OrchestratorState {
    private var currentState = LocalizerState()
    private let subject = CurrentValueSubject<LocalizerState, Never>(LocalizerState())

    var publisher: AnyPublisher<LocalizerState, Never> { subject.eraseToAnyPublisher() }
    var config: LocalizerConfiguration { currentState.configuration ?? LocalizerConfiguration() }

    func setScanning(_ scanning: Bool) {
        currentState.isScanning = scanning
        subject.send(currentState)
    }

    func setConfig(_ config: LocalizerConfiguration) {
        currentState.configuration = config
        subject.send(currentState)
    }

    func setError(_ error: LocalizerError) {
        currentState.lastError = error
        subject.send(currentState)
    }

    func updateSnapshot(_ snapshot: ScreenTextSnapshot, translatedCount: Int) {
        currentState.currentSnapshot = snapshot
        currentState.translatedCount += translatedCount
        currentState.currentApp = snapshot.sourceApp
        subject.send(currentState)
    }

    var currentState: LocalizerState { currentState }
}

// MARK: - Actor: Translation Pipeline

private actor TranslationPipeline {
    private var pipelineTask: Task<Void, Never>?
    private var isRunning = false

    func run(
        accessibilityStream: AsyncStream<ScreenTextSnapshot>,
        visionStream: AsyncStream<ScreenTextSnapshot>,
        translator: Translator,
        overlay: OverlayController,
        state: OrchestratorState
    ) async {
        guard !isRunning else { return }
        isRunning = true

        pipelineTask = Task { [weak self] in
            await self?.runPipeline(
                accessibilityStream: accessibilityStream,
                visionStream: visionStream,
                translator: translator,
                overlay: overlay,
                state: state
            )
        }

        await pipelineTask?.value
    }

    func cancel() {
        pipelineTask?.cancel()
        pipelineTask = nil
        isRunning = false
    }

    func pause() {
        isRunning = false
        pipelineTask?.cancel()
        pipelineTask = nil
    }

    func resume(
        accessibilityStream: AsyncStream<ScreenTextSnapshot>,
        visionStream: AsyncStream<ScreenTextSnapshot>,
        translator: Translator,
        overlay: OverlayController,
        state: OrchestratorState
    ) {
        guard !isRunning else { return }
        isRunning = true
        
        pipelineTask = Task { [weak self] in
            await self?.runPipeline(
                accessibilityStream: accessibilityStream,
                visionStream: visionStream,
                translator: translator,
                overlay: overlay,
                state: state
            )
        }
    }

    private func runPipeline(
        accessibilityStream: AsyncStream<ScreenTextSnapshot>,
        visionStream: AsyncStream<ScreenTextSnapshot>,
        translator: Translator,
        overlay: OverlayController,
        state: OrchestratorState
    ) async {
        // Merge streams with priority: accessibility first, vision as supplement
        let mergedStream = mergeStreams(accessibilityStream, visionStream)

        for await snapshot in mergedStream {
            guard !Task.isCancelled else { break }
            await processSnapshot(snapshot, translator: translator, overlay: overlay, state: state)
        }
    }

    private func mergeStreams(
        _ primary: AsyncStream<ScreenTextSnapshot>,
        _ secondary: AsyncStream<ScreenTextSnapshot>
    ) -> AsyncStream<ScreenTextSnapshot> {
        AsyncStream { continuation in
            var lastYielded: ScreenTextSnapshot?

            Task {
                for await snapshot in primary {
                    lastYielded = snapshot
                    continuation.yield(snapshot)
                }
                continuation.finish()
            }

            Task {
                for await snapshot in secondary {
                    // Vision snapshots are supplementary - only yield if significantly different from last yielded
                    if lastYielded == nil || hasSignificantChanges(snapshot, lastYielded) {
                        lastYielded = snapshot
                        continuation.yield(snapshot)
                    }
                }
            }
        }
    }

    private func processSnapshot(
        _ snapshot: ScreenTextSnapshot,
        translator: Translator,
        overlay: OverlayController,
        state: OrchestratorState
    ) async {
        let config = await state.config

        // Filter elements needing translation
        let needsTranslation = snapshot.translatableElements.filter { element in
            element.translatedText == nil && element.confidence >= config.minConfidence
        }

        guard !needsTranslation.isEmpty else {
            // Update overlay with existing translations
            overlay.showTranslations(snapshot.elements, in: snapshot.screenBounds)
            return
        }

        // Apply translation delay (debounce)
        let delay = config.translationDelay
        if delay > 0 {
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
        }

        // Translate batch
        let texts = needsTranslation.map { $0.originalText }

        do {
            let translations = try await translator.translateBatch(
                texts,
                from: nil,
                to: config.targetLanguage.rawValue
            )

            // Merge translations back
            var updatedElements = snapshot.elements
            for (index, element) in needsTranslation.enumerated() {
                if index < translations.count,
                   let elemIndex = updatedElements.firstIndex(where: { $0.id == element.id }) {
                    updatedElements[elemIndex] = TextElement(
                        boundingBox: element.boundingBox,
                        originalText: element.originalText,
                        translatedText: translations[index],
                        confidence: element.confidence,
                        source: element.source,
                        timestamp: element.timestamp
                    )
                }
            }

            // Update state and overlay
            await state.updateSnapshot(
                ScreenTextSnapshot(
                    elements: updatedElements,
                    screenBounds: snapshot.screenBounds,
                    timestamp: snapshot.timestamp,
                    sourceApp: snapshot.sourceApp
                ),
                translatedCount: translations.count
            )

            overlay.showTranslations(updatedElements, in: snapshot.screenBounds)

        } catch {
            logger.error("Translation pipeline error: \(error.localizedDescription)")
            await state.setError(.translationUnavailable)
        }
    }

    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        if abs(new.elements.count - old.elements.count) > 5 { return true }
        return Set(new.translatableElements.map(\.originalText)) != Set(old.translatableElements.map(\.originalText))
    }
}