import Foundation
import Vision
import ReplayKit
import os.log
import CoreGraphics

/// Vision OCR Extractor using ReplayKit screen capture + Vision Framework
/// Fallback for text not accessible via Accessibility
public final class VisionOCRExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    private let logger = Logger(subsystem: "com.russianlocalizer", category: "VisionOCRExtractor")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager

    private var captureTask: Task<Void, Never>?
    private var broadcastPicker: RPSystemBroadcastPickerView?
    private var isRunning = false
    private var lastSnapshot: ScreenTextSnapshot?

    // OCR Configuration
    private var currentRevision: Int = VNRecognizeTextRequestRevision2
    private var recognitionLevel: VNRequestTextRecognitionLevel = .fast
    private var recognitionLanguages: [String] = ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko"]
    private var scanInterval: TimeInterval = 0.5

    // Performance tracking
    private var frameCount = 0
    private var lastFrameTime = Date()

    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager

        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }

    public var isExtracting: Bool {
        get async { isRunning }
    }

    public func start() async throws {
        logger.info("Starting Vision OCR extractor")

        let config = await configurationStore.configuration
        applyConfiguration(config)

        // Check screen capture permission
        let status = await permissionManager.screenCaptureStatus
        guard status == .granted else {
            logger.error("Screen capture permission not granted")
            throw LocalizerError.screenCapturePermissionDenied
        }

        guard !isRunning else { return }
        isRunning = true

        // Start the capture loop
        captureTask = Task { [weak self] in
            await self?.captureLoop()
        }

        logger.info("Vision OCR extractor started")
    }

    public func stop() async {
        logger.info("Stopping Vision OCR extractor")
        isRunning = false
        captureTask?.cancel()
        captureTask = nil

        // Stop any active broadcast
        if #available(iOS 15.0, macOS 12.0, *) {
            // Note: Can't programmatically stop broadcast from app side
            // User must stop it from Control Center
        }

        continuation.finish()
        logger.info("Vision OCR extractor stopped")
    }

    // MARK: - Configuration

    private func applyConfiguration(_ config: LocalizerConfiguration) {
        currentRevision = config.performanceMode.ocrRevision
        scanInterval = config.performanceMode.scanInterval

        switch config.performanceMode {
        case .powerSave:
            recognitionLevel = .fast
            recognitionLanguages = ["ru", "en"]
        case .balanced:
            recognitionLevel = .fast
            recognitionLanguages = ["ru", "en", "es", "fr", "de", "it", "pt"]
        case .quality:
            recognitionLevel = .accurate
            recognitionLanguages = ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko", "ar", "hi"]
        }
    }

    // MARK: - Capture Loop

    private func captureLoop() async {
        var config = await configurationStore.configuration

        // Watch for config changes
        for await newConfig in await configurationStore.configurationPublisher.values {
            config = newConfig
            applyConfiguration(newConfig)

            if !newConfig.isEnabled {
                await stop()
                return
            }
        }

        // Main capture loop
        while !Task.isCancelled && isRunning {
            await performOCRCapture()

            do {
                try await Task.sleep(nanoseconds: UInt64(scanInterval * 1_000_000_000))
            } catch {
                break // Task cancelled
            }
        }
    }

    private func performOCRCapture() async {
        // On iOS, we need user to start broadcast via RPSystemBroadcastPickerView
        // This method captures a frame from the active broadcast
        // For production, integrate with Broadcast Upload Extension

        // This is a simplified implementation showing the OCR pipeline
        // Real implementation would receive CMSampleBuffer from broadcast extension

        #if targetEnvironment(simulator)
        // In simulator, we can't use ReplayKit, so we simulate
        await simulateOCR()
        #else
        // Real implementation would:
        // 1. Get CMSampleBuffer from broadcast extension via shared buffer
        // 2. Create CVPixelBuffer
        // 3. Run VNRecognizeTextRequest
        // 4. Process results
        logger.debug("OCR capture would run here with real broadcast frame")
        #endif
    }

    // MARK: - Simulator Support

    #if targetEnvironment(simulator)
    private func simulateOCR() async {
        // Simulate OCR results for development
        let elements = [
            TextElement(
                boundingBox: CGRect(x: 100, y: 200, width: 200, height: 40),
                originalText: "Simulated OCR Text",
                confidence: 0.85,
                source: .vision(VNRecognizedTextObservationWrapper(boundingBox: CGRect(x: 0.2, y: 0.2, width: 0.4, height: 0.1), confidence: 0.85))
            )
        ]

        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: CGRect(x: 0, y: 0, width: 390, height: 844),
            sourceApp: "com.example.app"
        )

        if hasSignificantChanges(snapshot, lastSnapshot) {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
    }
    #endif

    // MARK: - OCR Processing (Real Implementation)

    /// Process a pixel buffer through Vision OCR
    /// This would be called with frames from the broadcast extension
    public func processPixelBuffer(_ pixelBuffer: CVPixelBuffer, screenBounds: CGRect, sourceApp: String?) async {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = recognitionLevel
        request.revision = currentRevision
        request.recognitionLanguages = recognitionLanguages
        request.usesLanguageCorrection = true

        do {
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
            try handler.perform([request])

            guard let observations = request.results else { return }

            var elements: [TextElement] = []

            for observation in observations {
                guard let topCandidate = observation.topCandidates(1).first else { continue }

                let boundingBox = observation.boundingBox
                // Convert from normalized coordinates (origin bottom-left) to screen coordinates (origin top-left)
                let screenBox = CGRect(
                    x: boundingBox.origin.x * screenBounds.width,
                    y: (1 - boundingBox.origin.y - boundingBox.height) * screenBounds.height,
                    width: boundingBox.width * screenBounds.width,
                    height: boundingBox.height * screenBounds.height
                )

                let element = TextElement(
                    boundingBox: screenBox,
                    originalText: topCandidate.string,
                    confidence: topCandidate.confidence,
                    source: .vision(VNRecognizedTextObservationWrapper(boundingBox: boundingBox, confidence: topCandidate.confidence))
                )

                elements.append(element)
            }

            guard !elements.isEmpty else { return }

            let snapshot = ScreenTextSnapshot(
                elements: elements,
                screenBounds: screenBounds,
                sourceApp: sourceApp
            )

            if hasSignificantChanges(snapshot, lastSnapshot) {
                lastSnapshot = snapshot
                continuation.yield(snapshot)
            }

            frameCount += 1
            lastFrameTime = Date()

        } catch {
            logger.error("OCR processing failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Helpers

    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }

        if abs(new.elements.count - old.elements.count) > 3 { return true }

        let newTexts = Set(new.translatableElements.map { $0.originalText })
        let oldTexts = Set(old.translatableElements.map { $0.originalText })

        return newTexts != oldTexts
    }

    // MARK: - Public API for Broadcast Extension

    /// Call this from the Broadcast Upload Extension when a new frame is available
    /// This is a static method that can be called from the extension
    public static func processFrame(
        _ sampleBuffer: CMSampleBuffer,
        screenBounds: CGRect,
        sourceApp: String?,
        completion: @escaping @Sendable (ScreenTextSnapshot?) -> Void
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            completion(nil)
            return
        }

        // Process asynchronously
        Task.detached {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .fast
            request.recognitionLanguages = ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko"]
            request.usesLanguageCorrection = true

            do {
                let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
                try handler.perform([request])

                guard let observations = request.results, !observations.isEmpty else {
                    completion(nil)
                    return
                }

                var elements: [TextElement] = []

                for observation in observations {
                    guard let topCandidate = observation.topCandidates(1).first else { continue }

                    let boundingBox = observation.boundingBox
                    let screenBox = CGRect(
                        x: boundingBox.origin.x * screenBounds.width,
                        y: (1 - boundingBox.origin.y - boundingBox.height) * screenBounds.height,
                        width: boundingBox.width * screenBounds.width,
                        height: boundingBox.height * screenBounds.height
                    )

                    let element = TextElement(
                        boundingBox: screenBox,
                        originalText: topCandidate.string,
                        confidence: topCandidate.confidence,
                        source: .vision(VNRecognizedTextObservationWrapper(boundingBox: boundingBox, confidence: topCandidate.confidence))
                    )

                    elements.append(element)
                }

                let snapshot = ScreenTextSnapshot(
                    elements: elements,
                    screenBounds: screenBounds,
                    sourceApp: sourceApp
                )

                completion(snapshot)
            } catch {
                completion(nil)
            }
        }
    }
}
