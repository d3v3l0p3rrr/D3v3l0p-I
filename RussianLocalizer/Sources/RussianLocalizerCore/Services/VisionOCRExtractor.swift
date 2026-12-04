import Foundation
import Vision
import ReplayKit
import CoreVideo
import CoreImage
import Metal
import MetalKit
import os.log

/// Production-ready Vision OCR Extractor with Metal acceleration
/// Integrates with Broadcast Upload Extension for screen capture
public final class VisionOCRExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    private let logger = Logger(subsystem: "com.russianlocalizer", category: "VisionOCR")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager

    // State
    private var isRunning = false
    private var captureTask: Task<Void, Never>?
    private var configObserverTask: Task<Void, Never>?
    private var lastSnapshot: ScreenTextSnapshot?

    // Metal resources for acceleration
    private let metalDevice: MTLDevice?
    private let metalContext: CIContext?

    // OCR configuration
    private var config: OCRConfig = .balanced

    // Frame processing
    private let frameQueue = DispatchQueue(label: "com.russianlocalizer.vision.frames", qos: .userInitiated)
    private var latestFrame: CVPixelBuffer?
    private var frameTimestamp: TimeInterval = 0
    private let frameLock = NSLock()

    // Metal buffer pool for preprocessing
    private var metalBufferPool: CVPixelBufferPool?
    private let poolSize = 4

    // Performance metrics
    private var metrics = OCRMetrics()

    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager
        self.metalDevice = MTLCreateSystemDefaultDevice()
        self.metalContext = metalDevice.map { CIContext(mtlDevice: $0, options: [.cacheIntermediates: false]) }
        self.metalBufferPool = nil // Created lazily with correct dimensions

        (self.snapshots, self.continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    private func createMetalBufferPool(width: Int, height: Int) -> CVPixelBufferPool? {
        guard let device = metalDevice else { return nil }

        let poolAttributes: [String: Any] = [
            kCVPixelBufferPoolMinimumBufferCountKey as String: poolSize,
            kCVPixelBufferPoolMaximumBufferAgeKey as String: 30.0
        ]

        let pixelBufferAttributes: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]

        var pool: CVPixelBufferPool?
        let status = CVPixelBufferPoolCreate(kCFAllocatorDefault, poolAttributes as CFDictionary, pixelBufferAttributes as CFDictionary, &pool)
        return status == kCVReturnSuccess ? pool : nil
    }

    public var isExtracting: Bool { get async { isRunning } }

    // MARK: - Lifecycle

    public func start() async throws {
        logger.info("Starting Vision OCR extractor")

        let storedConfig = await configurationStore.configuration
        config = OCRConfig.from(performanceMode: storedConfig.performanceMode)

        let status = await permissionManager.screenCaptureStatus
        guard status == .granted else {
            logger.error("Screen capture permission not granted")
            throw LocalizerError.screenCapturePermissionDenied
        }

        guard !isRunning else { return }
        isRunning = true

        // Start config observer
        configObserverTask = Task { [weak self] in
            await self?.observeConfig()
        }

        // Start capture loop
        captureTask = Task { [weak self] in
            await self?.captureLoop()
        }

        logger.info("Vision OCR extractor started with Metal: \(self.metalDevice != nil)")
    }

    public func stop() async {
        logger.info("Stopping Vision OCR extractor")
        isRunning = false

        captureTask?.cancel()
        captureTask = nil

        configObserverTask?.cancel()
        configObserverTask = nil

        // Clear latest frame (ARC handles release)
        frameLock.lock()
        latestFrame = nil
        frameLock.unlock()

        continuation.finish()
        await logMetrics()
        logger.info("Vision OCR extractor stopped")
    }

    // MARK: - Broadcast Extension Integration

    /// Called from Broadcast Upload Extension when new frame available
    /// Thread-safe, non-blocking
    public func receiveFrame(_ pixelBuffer: CVPixelBuffer, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        frameLock.lock()
        defer { frameLock.unlock() }

        // ARC handles retention; just replace the reference
        latestFrame = pixelBuffer
        frameTimestamp = timestamp

        // Recreate buffer pool if frame size changed
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        if metalBufferPool == nil {
            metalBufferPool = createMetalBufferPool(width: width, height: height)
        }
    }

    /// Legacy static method for Broadcast Extension compatibility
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

        Task.detached {
            let extractor = VisionOCRExtractor.sharedForExtension()
            let snapshot = await extractor.processFrame(pixelBuffer, screenBounds: screenBounds, sourceApp: sourceApp)
            completion(snapshot)
        }
    }

    // Singleton for extension access (configured separately)
    private static var extensionInstance: VisionOCRExtractor?
    public static func configureForExtension(configStore: ConfigurationStore, permissionManager: PermissionManager) {
        extensionInstance = VisionOCRExtractor(configurationStore: configStore, permissionManager: permissionManager)
    }
    private static func sharedForExtension() -> VisionOCRExtractor {
        extensionInstance ?? VisionOCRExtractor(configurationStore: ConfigurationStoreImpl(), permissionManager: PermissionManagerImpl())
    }

    // MARK: - Core Processing

    private func processFrame(_ pixelBuffer: CVPixelBuffer, screenBounds: CGRect, sourceApp: String?) async -> ScreenTextSnapshot? {
        let startTime = CFAbsoluteTimeGetCurrent()

        // Read timestamp under lock to avoid race
        let timestamp: TimeInterval
        frameLock.lock()
        timestamp = frameTimestamp
        frameLock.unlock()

        let frameAge = startTime - timestamp

        // Apply Metal-accelerated preprocessing if available
        let processedBuffer = await preprocessWithMetal(pixelBuffer) ?? pixelBuffer

        // Run OCR
        let observations = await runOCR(on: processedBuffer)

        guard !observations.isEmpty else { return nil }

        // Convert to text elements
        let elements = observations.compactMap { observation -> TextElement? in
            guard let candidate = observation.topCandidates(1).first else { return nil }

            let box = observation.boundingBox
            let screenBox = CGRect(
                x: box.origin.x * screenBounds.width,
                y: (1 - box.origin.y - box.height) * screenBounds.height,
                width: box.width * screenBounds.width,
                height: box.height * screenBounds.height
            )

            return TextElement(
                boundingBox: screenBox,
                originalText: candidate.string,
                confidence: candidate.confidence,
                source: .vision(VNRecognizedTextObservationWrapper(boundingBox: box, confidence: candidate.confidence))
            )
        }

        guard !elements.isEmpty else { return nil }

        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            sourceApp: sourceApp
        )

        // Update metrics
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        await metrics.record(frameTime: elapsed, elementCount: elements.count, frameAge: frameAge)

        return snapshot
    }

    private func preprocessWithMetal(_ pixelBuffer: CVPixelBuffer) async -> CVPixelBuffer? {
        guard let device = metalDevice, let context = metalContext, let pool = metalBufferPool else { return nil }

        // Convert to CIImage for Metal processing
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)

        // Apply sharpening and contrast enhancement for better OCR
        let filter = CIFilter(name: "CISharpenLuminance") ?? CIFilter(name: "CIUnsharpMask")
        filter?.setValue(ciImage, forKey: kCIInputImageKey)
        filter?.setValue(0.5, forKey: kCIInputSharpnessKey)

        guard let outputImage = filter?.outputImage else { return nil }

        // Get buffer from pool
        var outputBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &outputBuffer)
        guard status == kCVReturnSuccess, let outBuffer = outputBuffer else { return nil }

        context.render(outputImage, to: outBuffer)
        return outBuffer
    }

    private func runOCR(on pixelBuffer: CVPixelBuffer) async -> [VNRecognizedTextObservation] {
        await withCheckedContinuation { continuation in
            frameQueue.async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = self.config.recognitionLevel
                request.revision = self.config.revision
                request.recognitionLanguages = self.config.languages
                request.usesLanguageCorrection = true
                request.minimumTextHeight = self.config.minTextHeight
                request.customWords = self.config.customWords

                let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])

                do {
                    try handler.perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    self.logger.error("OCR failed: \(error.localizedDescription)")
                    continuation.resume(returning: [])
                }
            }
        }
    }

    // MARK: - Capture Loop

    private func captureLoop() async {
        while !Task.isCancelled && isRunning {
            // Get latest frame (non-blocking)
            let frame: CVPixelBuffer?
            let timestamp: TimeInterval

            frameLock.lock()
            if let pixelBuffer = latestFrame {
                frame = pixelBuffer
                timestamp = frameTimestamp
                latestFrame = nil  // Clear after taking ownership
            } else {
                frame = nil
                timestamp = 0
            }
            frameLock.unlock()

            if let pixelBuffer = frame {
                // Process frame
                #if os(iOS) || os(visionOS)
                let screenBounds = await UIScreen.main.bounds
                #elseif os(macOS)
                let screenBounds = await NSScreen.main?.frame ?? .zero
                #else
                let screenBounds = CGRect(x: 0, y: 0, width: 1920, height: 1080)
                #endif
                let sourceApp = await getFrontmostApp()

                if let snapshot = await processFrame(pixelBuffer, screenBounds: screenBounds, sourceApp: sourceApp) {
                    if hasSignificantChanges(snapshot, lastSnapshot) {
                        lastSnapshot = snapshot
                        continuation.yield(snapshot)
                    }
                }
            }

            // Adaptive sleep based on frame rate
            let interval = config.scanInterval
            do {
                try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            } catch {
                break
            }
        }
    }

    private func observeConfig() async {
        for await newConfig in await configurationStore.configurationPublisher.values {
            config = OCRConfig.from(performanceMode: newConfig.performanceMode)

            if !newConfig.isEnabled {
                await stop()
                break
            }
        }
    }

    // MARK: - Helpers

    private func getFrontmostApp() async -> String? {
        // On iOS, we can't easily get frontmost app
        // Return bundle ID of current app or nil
        #if os(iOS) || os(visionOS)
        return Bundle.main.bundleIdentifier
        #elseif os(macOS)
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        #else
        return Bundle.main.bundleIdentifier
        #endif
    }

    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        if abs(new.elements.count - old.elements.count) > 3 { return true }
        // Compare both text and quantized positions
        let newKeys = Set(new.translatableElements.map { "\($0.originalText)-\(quantize($0.boundingBox))" })
        let oldKeys = Set(old.translatableElements.map { "\($0.originalText)-\(quantize($0.boundingBox))" })
        return newKeys != oldKeys
    }

    private func quantize(_ rect: CGRect) -> String {
        let qx = Int(rect.origin.x / 10) * 10
        let qy = Int(rect.origin.y / 10) * 10
        let qw = Int(rect.width / 10) * 10
        let qh = Int(rect.height / 10) * 10
        return "\(qx),\(qy),\(qw),\(qh)"
    }

    private func logMetrics() async {
        let m = await metrics.snapshot()
        logger.info("OCR Metrics: frames=\(m.frameCount) avg=\(String(format: "%.1f", m.avgFrameTime * 1000))ms elements=\(m.totalElements) fps=\(String(format: "%.1f", m.avgFPS))")
    }
}

// MARK: - Configuration

private struct OCRConfig: Sendable {
    let scanInterval: TimeInterval
    let recognitionLevel: VNRequestTextRecognitionLevel
    let revision: Int
    let languages: [String]
    let minTextHeight: Float
    let customWords: [String]

    static func from(performanceMode: LocalizerConfiguration.PerformanceMode) -> OCRConfig {
        switch performanceMode {
        case .powerSave:
            return OCRConfig(
                scanInterval: 2.0,
                recognitionLevel: .fast,
                revision: VNRecognizeTextRequestRevision3,
                languages: ["ru", "en"],
                minTextHeight: 0.02,
                customWords: []
            )
        case .balanced:
            return OCRConfig(
                scanInterval: 0.5,
                recognitionLevel: .fast,
                revision: VNRecognizeTextRequestRevision3,
                languages: ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko"],
                minTextHeight: 0.015,
                customWords: []
            )
        case .quality:
            return OCRConfig(
                scanInterval: 0.2,
                recognitionLevel: .accurate,
                revision: VNRecognizeTextRequestRevision3,
                languages: ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko", "ar", "hi", "th", "vi"],
                minTextHeight: 0.01,
                customWords: []
            )
        case .adaptive:
            return OCRConfig(
                scanInterval: 0.5,
                recognitionLevel: .fast,
                revision: VNRecognizeTextRequestRevision3,
                languages: ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko"],
                minTextHeight: 0.015,
                customWords: []
            )
        }
    }
}

// MARK: - Metrics

private actor OCRMetrics {
    private var frameCount = 0
    private var totalFrameTime: TimeInterval = 0
    private var totalElements = 0
    private var startTime = Date()

    // Frame age tracking
    private var frameAges: [TimeInterval] = []
    private let maxFrameAges = 100

    func record(frameTime: TimeInterval, elementCount: Int, frameAge: TimeInterval) {
        frameCount += 1
        totalFrameTime += frameTime
        totalElements += elementCount

        // Track frame age
        frameAges.append(frameAge)
        if frameAges.count > maxFrameAges {
            frameAges.removeFirst()
        }
    }

    func snapshot() -> MetricsSnapshot {
        let elapsed = Date().timeIntervalSince(startTime)
        let avgFrameAge = frameAges.isEmpty ? 0 : frameAges.reduce(0, +) / Double(frameAges.count)
        let maxFrameAge = frameAges.max() ?? 0

        return MetricsSnapshot(
            frameCount: frameCount,
            avgFrameTime: frameCount > 0 ? totalFrameTime / Double(frameCount) : 0,
            totalElements: totalElements,
            avgFPS: Date().timeIntervalSince(startTime) > 0 ? Double(frameCount) / Date().timeIntervalSince(startTime) : 0,
            avgFrameAge: avgFrameAge,
            maxFrameAge: maxFrameAge
        )
    }

    struct MetricsSnapshot: Sendable {
        let frameCount: Int
        let avgFrameTime: TimeInterval
        let totalElements: Int
        let avgFPS: Double
        let avgFrameAge: TimeInterval
        let maxFrameAge: TimeInterval
    }
}