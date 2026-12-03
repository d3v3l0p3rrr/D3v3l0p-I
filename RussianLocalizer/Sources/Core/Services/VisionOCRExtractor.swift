import Foundation
import Vision
import CoreGraphics
import CoreImage
import os.log

/// Vision-based OCR extractor for content not accessible via Accessibility API
/// Used as fallback for games, custom renderers, images, web views
public final class VisionOCRExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation
    
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "VisionOCR")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager
    
    private var scanTask: Task<Void, Never>?
    private var lastSnapshot: ScreenTextSnapshot?
    private let requestQueue = DispatchQueue(label: "com.russianlocalizer.vision", qos: .userInitiated)
    
    public var isExtracting: Bool {
        get async { scanTask != nil }
    }
    
    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager
        
        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }
    
    public func start() async throws {
        let config = await configurationStore.configuration
        
        // Check screen capture permission
        let status = await permissionManager.screenCaptureStatus
        guard status == .granted else {
            logger.error("Screen capture permission not granted")
            throw LocalizerError.screenCapturePermissionDenied
        }
        
        guard scanTask == nil else { return }
        
        logger.info("Starting Vision OCR extraction")
        
        scanTask = Task { [weak self] in
            await self?.scanLoop(configuration: config)
        }
    }
    
    public func stop() async {
        logger.info("Stopping Vision OCR extraction")
        scanTask?.cancel()
        scanTask = nil
        continuation.finish()
    }
    
    private func scanLoop(configuration: LocalizerConfiguration) async {
        var currentConfig = configuration
        
        for await newConfig in await configurationStore.configurationPublisher.values {
            currentConfig = newConfig
            if !newConfig.isEnabled {
                await stop()
                return
            }
        }
        
        while !Task.isCancelled {
            let startTime = CFAbsoluteTimeGetCurrent()
            
            if currentConfig.isEnabled {
                await performOCRScan(configuration: currentConfig)
            }
            
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            let sleepTime = max(currentConfig.performanceMode.scanInterval * 2, 0.1) // OCR is slower
            
            try? await Task.sleep(nanoseconds: UInt64(sleepTime * 1_000_000_000))
            
            currentConfig = await configurationStore.configuration
        }
    }
    
    private func performOCRScan(configuration: LocalizerConfiguration) async {
        // Capture screen (requires ScreenCaptureKit on macOS, ReplayKit on iOS)
        guard let cgImage = await captureScreen() else {
            logger.debug("Failed to capture screen")
            return
        }
        
        // Perform OCR
        let observations = await performOCR(on: cgImage, configuration: configuration)
        
        guard !observations.isEmpty else { return }
        
        // Convert to TextElements
        let elements = observations.compactMap { observation -> TextElement? in
            guard let topCandidate = observation.topCandidates(1).first,
                  topCandidate.confidence >= configuration.minConfidence else {
                return nil
            }
            
            let boundingBox = observation.boundingBox
            // Convert from normalized coordinates to screen coordinates
            let screenBounds = NSScreen.main?.frame ?? .zero
            let convertedRect = VNImageRectForNormalizedRect(
                boundingBox,
                Int(screenBounds.width),
                Int(screenBounds.height)
            )
            
            return TextElement(
                boundingBox: convertedRect,
                originalText: topCandidate.string,
                confidence: topCandidate.confidence,
                source: .vision(observation)
            )
        }
        
        guard !elements.isEmpty else { return }
        
        let screenBounds = NSScreen.main?.frame ?? .zero
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            sourceApp: await getFrontmostAppBundleId()
        )
        
        if hasSignificantChanges(snapshot, lastSnapshot) {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
    }
    
    private func captureScreen() async -> CGImage? {
        #if os(macOS)
        // macOS: Use ScreenCaptureKit or CGWindowListCreateImage
        let windowList = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        guard let windowInfo = (windowList as? [[String: Any]])?.first,
              let windowId = windowInfo[kCGWindowNumber as String] as? CGWindowID else {
            return nil
        }
        
        return CGWindowListCreateImage(
            .null,
            .optionIncludingWindow,
            windowId,
            [.boundsIgnoreFraming, .shouldBeOpaque]
        )
        #elseif os(iOS)
        // iOS: Use ReplayKit RPScreenRecorder
        // This requires user to start recording - not truly automatic
        // For true automatic, we'd need a different approach
        return await captureScreenReplayKit()
        #endif
    }
    
    #if os(iOS)
    private func captureScreenReplayKit() async -> CGImage? {
        // ReplayKit screen capture - requires user consent
        // This is a placeholder - actual implementation needs RPSystemBroadcastPickerView
        return nil
    }
    #endif
    
    private func performOCR(
        on image: CGImage,
        configuration: LocalizerConfiguration
    ) async -> [VNRecognizedTextObservation] {
        await withCheckedContinuation { continuation in
            requestQueue.async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.revision = configuration.performanceMode.ocrRevision
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["ru", "en", "es", "fr", "de", "zh-Hans", "ja", "ko"]
                request.minimumTextHeight = 0.01
                
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                
                do {
                    try handler.perform([request])
                    let results = request.results ?? []
                    continuation.resume(returning: results)
                } catch {
                    self.logger.error("OCR failed: \(error.localizedDescription)")
                    continuation.resume(returning: [])
                }
            }
        }
    }
    
    private func getFrontmostAppBundleId() async -> String? {
        #if os(macOS)
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        #else
        return nil // iOS doesn't expose this easily
        #endif
    }
    
    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        
        if new.sourceApp != old.sourceApp { return true }
        if abs(new.elements.count - old.elements.count) > 5 { return true }
        
        let newTexts = Set(new.translatableElements.map { $0.originalText })
        let oldTexts = Set(old.translatableElements.map { $0.originalText })
        
        return newTexts != oldTexts
    }
}