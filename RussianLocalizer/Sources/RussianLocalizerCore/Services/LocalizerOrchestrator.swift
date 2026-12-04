import Foundation
import Combine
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
    private let orchestratorState = OrchestratorState()
    private let pipeline = TranslationPipeline()

    public var statePublisher: AnyPublisher<LocalizerState, Never> {
        orchestratorState.publisher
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
        await orchestratorState.setConfig(config)

        // Check permissions
        let a11yStatus = await permissionManager.accessibilityStatus
        guard a11yStatus == .granted || a11yStatus == .notDetermined else {
            await orchestratorState.setError(.accessibilityPermissionDenied)
            throw LocalizerError.accessibilityPermissionDenied
        }

        // Start extractors and pipeline as independent long-running tasks
        // Don't use withThrowingTaskGroup that waits for completion
        let accessibilityTask = Task { [weak self] in
            guard let self else { return }
            try await self.accessibilityExtractor.start()
        }

        var visionTask: Task<Void, Never>?
        if config.performanceMode != .powerSave {
            visionTask = Task { [weak self] in
                guard let self else { return }
                let visionStatus = await self.permissionManager.screenCaptureStatus
                if visionStatus == .granted {
                    try? await self.visionExtractor.start()
                }
            }
        }

        let pipelineTask = Task { [weak self] in
            guard let self else { return }
            await self.pipeline.run(
                accessibilityStream: self.accessibilityExtractor.snapshots,
                visionStream: self.visionExtractor.snapshots,
                translator: self.translator,
                overlay: self.overlayController,
                state: self.orchestratorState
            )
        }

        let configWatcherTask = Task { [weak self] in
            guard let self else { return }
            await self.watchConfiguration()
        }

        // Store tasks for later cancellation
        await orchestratorState.storeTasks(
            accessibility: accessibilityTask,
            vision: visionTask,
            pipeline: pipelineTask,
            configWatcher: configWatcherTask
        )

        // Brief wait to ensure extractors start, then mark as scanning
        try await Task.sleep(nanoseconds: 100_000_000) // 100ms
        await orchestratorState.setScanning(true)
        logger.info("Localizer started successfully")
    }

    public func stop() async {
        logger.info("Stopping localizer orchestrator")
        await orchestratorState.setScanning(false)

        // Cancel all stored tasks
        await orchestratorState.cancelAllTasks()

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

            let config = await orchestratorState.config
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
            state: orchestratorState
        )

        await orchestratorState.setScanning(true)
        logger.info("Localizer resumed")
    }

    public func toggle() async {
        let config = await configurationStore.configuration
        await configurationStore.update { $0.isEnabled = !config.isEnabled }
    }

    public func translateSelection(at point: CGPoint) async -> String? {
        // Get latest snapshot from state actor (not from extractor stream)
        let snapshot = await orchestratorState.latestSnapshot
        guard let snapshot else { return nil }

        let element = snapshot.translatableElements.first { $0.boundingBox.contains(point) }
        guard let element else { return nil }

        do {
            let config = await orchestratorState.config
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
            await orchestratorState.setConfig(config)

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
        get async { await orchestratorState.currentState }
    }
}

// MARK: - Actor: Orchestrator State

private actor OrchestratorState {
    private var currentState = LocalizerState()
    private let subject = CurrentValueSubject<LocalizerState, Never>(LocalizerState())

    // Stored tasks for lifecycle management
    private var accessibilityTask: Task<Void, Error>?
    private var visionTask: Task<Void, Never>?
    private var pipelineTask: Task<Void, Never>?
    private var configWatcherTask: Task<Void, Never>?

    var publisher: AnyPublisher<LocalizerState, Never> { subject.eraseToAnyPublisher() }
    var config: LocalizerConfiguration { currentState.configuration ?? LocalizerConfiguration() }
    var latestSnapshot: ScreenTextSnapshot? { currentState.currentSnapshot }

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

    func storeTasks(
        accessibility: Task<Void, Error>,
        vision: Task<Void, Never>?,
        pipeline: Task<Void, Never>,
        configWatcher: Task<Void, Never>
    ) {
        accessibilityTask = accessibility
        visionTask = vision
        pipelineTask = pipeline
        configWatcherTask = configWatcher
    }

    func cancelAllTasks() {
        accessibilityTask?.cancel()
        visionTask?.cancel()
        pipelineTask?.cancel()
        configWatcherTask?.cancel()
        accessibilityTask = nil
        visionTask = nil
        pipelineTask = nil
        configWatcherTask = nil
    }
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

        // Don't await pipelineTask - it runs indefinitely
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

            let primaryTask = Task {
                for await snapshot in primary {
                    lastYielded = snapshot
                    continuation.yield(snapshot)
                }
                continuation.finish()
            }

            let secondaryTask = Task {
                for await snapshot in secondary {
                    // Vision snapshots are supplementary - only yield if significantly different from last yielded
                    if lastYielded == nil || hasSignificantChanges(snapshot, lastYielded) {
                        lastYielded = snapshot
                        continuation.yield(snapshot)
                    }
                }
            }

            continuation.onTermination = { @Sendable _ in
                primaryTask.cancel()
                secondaryTask.cancel()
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
        // Compare both text and positions (quantized bounding boxes)
        let newKeys = Set(new.translatableElements.map { "\($0.originalText)-\(quantize($0.boundingBox))" })
        let oldKeys = Set(old.translatableElements.map { "\($0.originalText)-\(quantize($0.boundingBox))" })
        return newKeys != oldKeys
    }

    private func quantize(_ rect: CGRect) -> String {
        // Quantize to 10px grid for comparison
        let qx = Int(rect.origin.x / 10) * 10
        let qy = Int(rect.origin.y / 10) * 10
        let qw = Int(rect.width / 10) * 10
        let qh = Int(rect.height / 10) * 10
        return "\(qx),\(qy),\(qw),\(qh)"
    }
}