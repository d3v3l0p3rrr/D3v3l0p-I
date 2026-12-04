import Foundation
import Translation
import os.log

/// Apple Translation Framework wrapper with session caching, model management, and batch translation
/// Requires iOS 17.4+/macOS 14.4+
public final class OnDeviceTranslator: Translator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "OnDeviceTranslator")

    // Session cache keyed by language pair "source-target"
    private var sessionCache: [String: TranslationSession] = [:]
    private let cacheLock = NSLock()

    // Model download progress tracking
    private var downloadProgress: [String: Double] = [:]
    private var downloadContinuations: [String: AsyncStream<Double>.Continuation] = [:]

    // Concurrency control for batch translation
    private let batchSemaphore: AsyncSemaphore
    private let maxConcurrentTranslations: Int

    // Memory cache for translations (LRU)
    private var translationCache: [String: String] = [:]
    private let cacheLock2 = NSLock()
    private let maxCacheSize = 1000

    public init(maxConcurrentTranslations: Int = 4) {
        self.maxConcurrentTranslations = maxConcurrentTranslations
        self.batchSemaphore = AsyncSemaphore(value: maxConcurrentTranslations)
    }

    // MARK: - Translator Protocol

    public func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String {
        let cacheKey = cacheKey(for: text, from: sourceLanguage, to: targetLanguage)

        // Check memory cache first
        if let cached = getCachedTranslation(for: cacheKey) {
            logger.debug("Cache hit for translation")
            return cached
        }

        let session = try await getOrCreateSession(from: sourceLanguage, to: targetLanguage)
        let request = TranslationSession.Request(sourceText: text)

        do {
            let response = try await session.translate(request)
            let translatedText = response.targetText

            // Cache the result
            setCachedTranslation(translatedText, for: cacheKey)

            logger.debug("Translated: \(text.prefix(50))... -> \(translatedText.prefix(50))...")
            return translatedText
        } catch {
            logger.error("Translation failed: \(error.localizedDescription)")
            throw LocalizerError.translationUnavailable
        }
    }

    public func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String] {
        guard !texts.isEmpty else { return [] }

        // Filter out empty texts and track indices
        let validTexts = texts.enumerated().compactMap { index, text -> (Int, String)? in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : (index, trimmed)
        }

        guard !validTexts.isEmpty else {
            return Array(repeating: "", count: texts.count)
        }

        let session = try await getOrCreateSession(from: sourceLanguage, to: targetLanguage)

        // Process in batches with concurrency control
        let batchSize = maxConcurrentTranslations
        var results = Array(repeating: "", count: texts.count)

        for batchStart in stride(from: 0, to: validTexts.count, by: batchSize) {
            let batchEnd = min(batchStart + batchSize, validTexts.count)
            let batch = Array(validTexts[batchStart..<batchEnd])

            try await withThrowingTaskGroup(of: (Int, String).self) { group in
                for (index, text) in batch {
                    group.addTask { [weak self] in
                        guard let self = self else { throw CancellationError() }
                        await self.batchSemaphore.wait()
                        defer { self.batchSemaphore.signal() }

                        let cacheKey = self.cacheKey(for: text, from: sourceLanguage, to: targetLanguage)

                        // Check cache
                        if let cached = self.getCachedTranslation(for: cacheKey) {
                            return (index, cached)
                        }

                        let request = TranslationSession.Request(sourceText: text)
                        let response = try await session.translate(request)
                        let translated = response.targetText

                        self.setCachedTranslation(translated, for: cacheKey)
                        return (index, translated)
                    }
                }

                for try await (index, translated) in group {
                    results[index] = translated
                }
            }
        }

        logger.info("Batch translated \(texts.count) texts")
        return results
    }

    public func isLanguagePairSupported(from: String?, to: String) async -> Bool {
        // Check if the target language is supported by Apple Translation
        let supportedLanguages = await availableLanguages()
        let targetSupported = supportedLanguages.contains(to)

        // Source language can be auto-detected (nil) or must be supported
        let sourceSupported = from == nil || supportedLanguages.contains(from!)

        return targetSupported && sourceSupported
    }

    public func prepareTranslation(from: String?, to: String) async throws {
        _ = try await getOrCreateSession(from: from, to: to)
    }

    public func availableLanguages() async -> [String] {
        // Apple Translation supported languages as of iOS 17.4/macOS 14.4
        // This list may expand in future OS versions
        return [
            "ar", "zh", "zh-Hans", "zh-Hant", "cs", "da", "nl", "en",
            "fi", "fr", "de", "el", "he", "hi", "hu", "id", "it", "ja",
            "ko", "ms", "no", "pl", "pt", "pt-PT", "ro", "ru", "sk",
            "es", "sv", "th", "tr", "uk", "vi"
        ]
    }

    // MARK: - Session Management

    private func getOrCreateSession(from sourceLanguage: String?, to targetLanguage: String) async throws -> TranslationSession {
        let key = sessionKey(from: sourceLanguage, to: targetLanguage)

        // Fast path: check cache without lock
        if let cached = sessionCache[key] {
            return cached
        }

        // Slow path: create session with lock
        return try await withCheckedThrowingContinuation { continuation in
            cacheLock.lock()

            // Double-check after acquiring lock
            if let cached = sessionCache[key] {
                cacheLock.unlock()
                continuation.resume(returning: cached)
                return
            }

            // Create new session
            Task {
                do {
                    let configuration = TranslationSession.Configuration(
                        source: sourceLanguage.flatMap { Locale.Language(identifier: $0) },
                        target: Locale.Language(identifier: targetLanguage)
                    )
                    let session = TranslationSession(configuration: configuration)

                    // Prepare the session (triggers model download if needed)
                    try await session.prepare()

                    cacheLock.lock()
                    sessionCache[key] = session
                    cacheLock.unlock()

                    logger.info("Created and prepared translation session for \(key)")
                    continuation.resume(returning: session)
                } catch {
                    cacheLock.unlock()
                    logger.error("Failed to create translation session for \(key): \(error.localizedDescription)")
                    continuation.resume(throwing: LocalizerError.modelNotLoaded(targetLanguage))
                }
            }
        }
    }

    private func sessionKey(from sourceLanguage: String?, to targetLanguage: String) -> String {
        "\(sourceLanguage ?? "auto")-\(targetLanguage)"
    }

    // MARK: - Model Download Progress

    /// Get download progress stream for a language pair
    public func downloadProgressStream(for targetLanguage: String, from sourceLanguage: String? = nil) -> AsyncStream<Double> {
        let key = sessionKey(from: sourceLanguage, to: targetLanguage)

        return AsyncStream { continuation in
            cacheLock.lock()

            if let progress = downloadProgress[key] {
                continuation.yield(progress)
            }

            downloadContinuations[key] = continuation

            continuation.onTermination = { @Sendable _ in
                self.cacheLock.lock()
                self.downloadContinuations.removeValue(forKey: key)
                self.cacheLock.unlock()
            }

            cacheLock.unlock()
        }
    }

    /// Report download progress (called internally during session preparation)
    private func reportProgress(_ progress: Double, for key: String) {
        downloadProgress[key] = progress
        downloadContinuations[key]?.yield(progress)

        if progress >= 1.0 {
            downloadContinuations[key]?.finish()
            downloadContinuations.removeValue(forKey: key)
            downloadProgress.removeValue(forKey: key)
        }
    }

    // MARK: - Caching

    private func cacheKey(for text: String, from sourceLanguage: String?, to targetLanguage: String) -> String {
        let source = sourceLanguage ?? "auto"
        let hash = text.stableHash
        return "\(source)-\(targetLanguage)-\(hash)"
    }

    private func getCachedTranslation(for key: String) -> String? {
        cacheLock2.lock()
        defer { cacheLock2.unlock() }
        return translationCache[key]
    }

    private func setCachedTranslation(_ translation: String, for key: String) {
        cacheLock2.lock()
        defer { cacheLock2.unlock() }

        // Simple LRU: remove oldest if at capacity
        if translationCache.count >= maxCacheSize {
            if let firstKey = translationCache.keys.first {
                translationCache.removeValue(forKey: firstKey)
            }
        }

        translationCache[key] = translation
    }

    /// Clear translation cache
    public func clearCache() {
        cacheLock2.lock()
        translationCache.removeAll()
        cacheLock2.unlock()
    }

    /// Get cache statistics
    public func cacheStatistics() -> (count: Int, maxSize: Int) {
        cacheLock2.lock()
        defer { cacheLock2.unlock() }
        return (translationCache.count, maxCacheSize)
    }

    // MARK: - Session Invalidation

    /// Invalidate a specific session (e.g., after model update)
    public func invalidateSession(from: String?, to: String) {
        let key = sessionKey(from: from, to: to)
        cacheLock.lock()
        sessionCache.removeValue(forKey: key)
        cacheLock.unlock()
        logger.info("Invalidated session for \(key)")
    }

    /// Invalidate all sessions
    public func invalidateAllSessions() {
        cacheLock.lock()
        sessionCache.removeAll()
        cacheLock.unlock()
        logger.info("Invalidated all translation sessions")
    }
}

// MARK: - AsyncSemaphore

/// Async-safe semaphore for concurrency control
private actor AsyncSemaphore {
    private var value: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(value: Int) {
        self.value = value
    }

    func wait() async {
        if value > 0 {
            value -= 1
        } else {
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }
    }

    func signal() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            value += 1
        }
    }
}

// MARK: - String Extension for Stable Hash

private extension String {
    var stableHash: String {
        // Use a simple but stable hash for caching
        let hash = self.utf8.reduce(5381) { ($0 << 5) &+ $0 &+ Int($1) }
        return String(hash, radix: 16)
    }
}
