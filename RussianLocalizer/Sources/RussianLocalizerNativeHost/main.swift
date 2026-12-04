#!/usr/bin/env swift

//
//  RussianLocalizerNativeHost
//
//  Native Messaging Host for Safari Web Extension
//  Implements Chrome/Safari native messaging protocol with length-prefixed JSON
//

import Foundation
import os.log
import RussianLocalizerCore

// MARK: - Native Messaging Protocol

/// Native messaging message envelope
struct NativeMessage: Codable {
    let id: UInt64
    let type: MessageType
    let payload: MessagePayload
    let timestamp: UInt64
}

/// Message types
enum MessageType: String, Codable {
    case translate = "translate"
    case translateBatch = "translateBatch"
    case prepareModels = "prepareModels"
    case getLanguages = "getLanguages"
    case getStatus = "getStatus"
    case ping = "ping"
    case pong = "pong"
    case error = "error"
    case progress = "progress"
}

/// Payload for different message types
enum MessagePayload: Codable {
    case translate(TranslateRequest)
    case translateBatch(TranslateBatchRequest)
    case prepareModels(PrepareModelsRequest)
    case getLanguages
    case getStatus
    case ping(PingPayload)
    case pong(PongPayload)
    case error(ErrorPayload)
    case progress(ProgressPayload)
    case translateResponse(TranslateResponse)
    case translateBatchResponse(TranslateBatchResponse)
    case languagesResponse(LanguagesResponse)
    case statusResponse(StatusResponse)
}

/// Translate single text request
struct TranslateRequest: Codable {
    let text: String
    let sourceLanguage: String?
    let targetLanguage: String
}

/// Translate batch request
struct TranslateBatchRequest: Codable {
    let texts: [String]
    let sourceLanguage: String?
    let targetLanguage: String
}

/// Prepare models request
struct PrepareModelsRequest: Codable {
    let sourceLanguage: String?
    let targetLanguage: String
}

/// Ping payload
struct PingPayload: Codable {
    let sequence: UInt64
    let timestamp: UInt64
}

/// Pong payload
struct PongPayload: Codable {
    let sequence: UInt64
    let timestamp: UInt64
    let serverTimestamp: UInt64
}

/// Error payload
struct ErrorPayload: Codable {
    let code: Int
    let message: String
    let details: String?
}

/// Progress payload
struct ProgressPayload: Codable {
    let operationId: String
    let progress: Double
    let stage: String
}

/// Translate response
struct TranslateResponse: Codable {
    let requestId: UInt64
    let translatedText: String
    let sourceLanguage: String?
    let targetLanguage: String
}

/// Translate batch response
struct TranslateBatchResponse: Codable {
    let requestId: UInt64
    let translations: [String]
    let sourceLanguage: String?
    let targetLanguage: String
}

/// Languages response
struct LanguagesResponse: Codable {
    let languages: [LanguageInfo]
}

/// Language info
struct LanguageInfo: Codable {
    let code: String
    let name: String
    let nativeName: String
    let supported: Bool
}

/// Status response
struct StatusResponse: Codable {
    let version: String
    let status: String
    let activeSessions: Int
    let cacheSize: Int
    let uptime: UInt64
}

// MARK: - Native Messaging Host

final class NativeMessagingHost {
    private let logger = Logger(subsystem: "com.russianlocalizer.nativehost", category: "NativeMessagingHost")
    private let translator: OnDeviceTranslator
    private let standardInput: FileHandle
    private let standardOutput: FileHandle
    private let standardError: FileHandle

    private var messageIdCounter: UInt64 = 0
    private var pendingRequests: [UInt64: CheckedContinuation<NativeMessage, Error>] = [:]
    private var isRunning = false
    private let startTime = Date()
    private let requestLock = NSLock()

    // Heartbeat
    private var heartbeatTimer: Timer?
    private let heartbeatInterval: TimeInterval = 30.0
    private var lastPingSequence: UInt64 = 0
    private var pendingPings: [UInt64: Date] = [:]

    // Progress tracking
    private var progressStreams: [String: AsyncStream<ProgressPayload>.Continuation] = [:]

    // Signal-safe shutdown flag
    private var shutdownRequested = false

    init() {
        self.translator = OnDeviceTranslator(maxConcurrentTranslations: 4)
        self.standardInput = FileHandle.standardInput
        self.standardOutput = FileHandle.standardOutput
        self.standardError = FileHandle.standardError

        // Set up signal handlers
        setupSignalHandlers()
    }

    func run() async {
        logger.info("Starting RussianLocalizer Native Messaging Host v1.0.0")
        isRunning = true

        // Start heartbeat
        startHeartbeat()

        // Start reading loop
        await readLoop()

        logger.info("Native messaging host stopped")
    }

    // MARK: - Signal Handling

    private func setupSignalHandlers() {
        // Use a simple flag instead of capturing self in signal handler
        signal(SIGTERM) { _ in
            shutdownRequested = true
        }
        signal(SIGINT) { _ in
            shutdownRequested = true
        }
    }

    private func shutdown() async {
        logger.info("Shutting down...")
        isRunning = false
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil

        // Cancel pending requests
        requestLock.lock()
        for (_, continuation) in pendingRequests {
            continuation.resume(throwing: CancellationError())
        }
        pendingRequests.removeAll()
        requestLock.unlock()

        // Close progress streams
        for (_, continuation) in progressStreams {
            continuation.finish()
        }
        progressStreams.removeAll()

        exit(0)
    }

    // MARK: - Heartbeat

    private func startHeartbeat() {
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: heartbeatInterval, repeats: true) { [weak self] _ in
            Task { await self?.sendPing() }
        }
        heartbeatTimer?.fire()
    }

    private func sendPing() async {
        let sequence = nextMessageId()
        let ping = NativeMessage(
            id: sequence,
            type: .ping,
            payload: .ping(PingPayload(sequence: sequence, timestamp: currentTimestamp())),
            timestamp: currentTimestamp()
        )

        pendingPings[sequence] = Date()

        do {
            try await sendMessage(ping)
            logger.debug("Sent ping \(sequence)")
        } catch {
            logger.error("Failed to send ping: \(error.localizedDescription)")
        }
    }

    private func handlePong(_ message: NativeMessage) {
        guard case .pong(let pong) = message.payload else { return }

        // Calculate RTT
        if let sentTime = pendingPings.removeValue(forKey: pong.sequence) {
            let rtt = Date().timeIntervalSince(sentTime) * 1000
            logger.debug("Received pong for sequence \(pong.sequence), RTT: \(String(format: "%.2f", rtt))ms")
        }
    }

    // MARK: - Message Reading

    private func readLoop() async {
        while isRunning && !shutdownRequested {
            do {
                let message = try await readMessage()
                await handleMessage(message)
            } catch {
                if isRunning && !shutdownRequested {
                    logger.error("Read error: \(error.localizedDescription)")
                    // Brief pause before retry
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
        }
    }

    private func readMessage() async throws -> NativeMessage {
        // Read 4-byte length prefix (little-endian)
        let lengthData = try await readExact(count: 4)
        guard lengthData.count == 4 else {
            throw NativeMessagingError.connectionClosed
        }

        let length = lengthData.withUnsafeBytes { $0.load(as: UInt32.self) }.littleEndian
        guard length > 0 && length <= 10_000_000 else { // Max 10MB
            throw NativeMessagingError.invalidMessageLength(length)
        }

        // Read JSON payload
        let jsonData = try await readExact(count: Int(length))
        guard jsonData.count == length else {
            throw NativeMessagingError.incompleteMessage
        }

        // Parse JSON
        let decoder = JSONDecoder()
        let message = try decoder.decode(NativeMessage.self, from: jsonData)
        logger.debug("Received message type: \(message.type.rawValue), id: \(message.id)")
        return message
    }

    private func readExact(count: Int) async throws -> Data {
        var buffer = Data()
        buffer.reserveCapacity(count)

        while buffer.count < count && isRunning {
            let remaining = count - buffer.count
            let data = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                standardInput.readInBackgroundAndNotify(forModes: [.default]) { notification in
                    guard let data = notification.userInfo?[NSFileHandleNotificationDataItem] as? Data else {
                        continuation.resume(throwing: NativeMessagingError.readFailed)
                        return
                    }
                    continuation.resume(returning: data)
                }
            }
            if data.isEmpty {
                throw NativeMessagingError.connectionClosed
            }
            buffer.append(data)
        }

        return buffer
    }

    // MARK: - Message Handling

    private func handleMessage(_ message: NativeMessage) async {
        switch message.type {
        case .translate:
            await handleTranslate(message)
        case .translateBatch:
            await handleTranslateBatch(message)
        case .prepareModels:
            await handlePrepareModels(message)
        case .getLanguages:
            await handleGetLanguages(message)
        case .getStatus:
            await handleGetStatus(message)
        case .ping:
            await handlePing(message)
        case .pong:
            handlePong(message)
        case .error:
            logger.error("Received error: \(message.payload)")
        case .progress:
            logger.debug("Received progress: \(message.payload)")
        }
    }

    private func handleTranslate(_ message: NativeMessage) async {
        guard case .translate(let request) = message.payload else {
            await sendError(id: message.id, code: -32602, message: "Invalid translate payload")
            return
        }

        do {
            let translated = try await translator.translate(
                request.text,
                from: request.sourceLanguage,
                to: request.targetLanguage
            )

            let response = NativeMessage(
                id: message.id,
                type: .translate,
                payload: .translateResponse(TranslateResponse(
                    requestId: message.id,
                    translatedText: translated,
                    sourceLanguage: request.sourceLanguage,
                    targetLanguage: request.targetLanguage
                )),
                timestamp: currentTimestamp()
            )

            try await sendMessage(response)
        } catch {
            await sendError(id: message.id, code: -32603, message: "Translation failed: \(error.localizedDescription)")
        }
    }

    private func handleTranslateBatch(_ message: NativeMessage) async {
        guard case .translateBatch(let request) = message.payload else {
            await sendError(id: message.id, code: -32602, message: "Invalid translateBatch payload")
            return
        }

        do {
            let translations = try await translator.translateBatch(
                request.texts,
                from: request.sourceLanguage,
                to: request.targetLanguage
            )

            let response = NativeMessage(
                id: message.id,
                type: .translateBatch,
                payload: .translateBatchResponse(TranslateBatchResponse(
                    requestId: message.id,
                    translations: translations,
                    sourceLanguage: request.sourceLanguage,
                    targetLanguage: request.targetLanguage
                )),
                timestamp: currentTimestamp()
            )

            try await sendMessage(response)
        } catch {
            await sendError(id: message.id, code: -32603, message: "Batch translation failed: \(error.localizedDescription)")
        }
    }

    private func handlePrepareModels(_ message: NativeMessage) async {
        guard case .prepareModels(let request) = message.payload else {
            await sendError(id: message.id, code: -32602, message: "Invalid prepareModels payload")
            return
        }

        let operationId = UUID().uuidString

        // Send initial progress
        await sendProgress(operationId: operationId, progress: 0.0, stage: "starting")

        do {
            try await translator.prepareTranslation(from: request.sourceLanguage, to: request.targetLanguage)

            await sendProgress(operationId: operationId, progress: 1.0, stage: "completed")

            let response = NativeMessage(
                id: message.id,
                type: .prepareModels,
                payload: .progress(ProgressPayload(
                    operationId: operationId,
                    progress: 1.0,
                    stage: "completed"
                )),
                timestamp: currentTimestamp()
            )

            try await sendMessage(response)
        } catch {
            await sendProgress(operationId: operationId, progress: 0.0, stage: "error: \(error.localizedDescription)")
            await sendError(id: message.id, code: -32603, message: "Model preparation failed: \(error.localizedDescription)")
        }
    }

    private func handleGetLanguages(_ message: NativeMessage) async {
        let languages = await translator.availableLanguages()
        let languageInfos = languages.map { code in
            LanguageInfo(
                code: code,
                name: Locale.current.localizedString(forLanguageCode: code) ?? code,
                nativeName: Locale(identifier: code).localizedString(forLanguageCode: code) ?? code,
                supported: true
            )
        }

        let response = NativeMessage(
            id: message.id,
            type: .getLanguages,
            payload: .languagesResponse(LanguagesResponse(languages: languageInfos)),
            timestamp: currentTimestamp()
        )

        do {
            try await sendMessage(response)
        } catch {
            logger.error("Failed to send languages response: \(error.localizedDescription)")
        }
    }

    private func handleGetStatus(_ message: NativeMessage) async {
        let cacheStats = translator.cacheStatistics()
        let uptime = UInt64(Date().timeIntervalSince(startTime))

        let response = NativeMessage(
            id: message.id,
            type: .getStatus,
            payload: .statusResponse(StatusResponse(
                version: "1.0.0",
                status: "running",
                activeSessions: 0, // Would track active sessions
                cacheSize: cacheStats.count,
                uptime: uptime
            )),
            timestamp: currentTimestamp()
        )

        do {
            try await sendMessage(response)
        } catch {
            logger.error("Failed to send status response: \(error.localizedDescription)")
        }
    }

    private func handlePing(_ message: NativeMessage) async {
        guard case .ping(let ping) = message.payload else { return }

        let pong = NativeMessage(
            id: nextMessageId(),
            type: .pong,
            payload: .pong(PongPayload(
                sequence: ping.sequence,
                timestamp: ping.timestamp,
                serverTimestamp: currentTimestamp()
            )),
            timestamp: currentTimestamp()
        )

        do {
            try await sendMessage(pong)
        } catch {
            logger.error("Failed to send pong: \(error.localizedDescription)")
        }
    }

    // MARK: - Message Sending

    private func sendMessage(_ message: NativeMessage) async throws {
        let encoder = JSONEncoder()
        let jsonData = try encoder.encode(message)

        let length = UInt32(jsonData.count).littleEndian
        var lengthData = Data()
        withUnsafeBytes(of: length) { lengthData.append(contentsOf: $0) }

        let fullMessage = lengthData + jsonData

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            standardOutput.write(fullMessage) {
                continuation.resume()
            }
        }

        logger.debug("Sent message type: \(message.type.rawValue), id: \(message.id), size: \(fullMessage.count) bytes")
    }

    private func sendError(id: UInt64, code: Int, message: String, details: String? = nil) async {
        let errorMessage = NativeMessage(
            id: id,
            type: .error,
            payload: .error(ErrorPayload(code: code, message: message, details: details)),
            timestamp: currentTimestamp()
        )

        do {
            try await sendMessage(errorMessage)
        } catch {
            logger.error("Failed to send error response: \(error.localizedDescription)")
        }
    }

    private func sendProgress(operationId: String, progress: Double, stage: String) async {
        let progressMessage = NativeMessage(
            id: nextMessageId(),
            type: .progress,
            payload: .progress(ProgressPayload(operationId: operationId, progress: progress, stage: stage)),
            timestamp: currentTimestamp()
        )

        do {
            try await sendMessage(progressMessage)
        } catch {
            logger.error("Failed to send progress: \(error.localizedDescription)")
        }
    }

    // MARK: - Utilities

    private func nextMessageId() -> UInt64 {
        requestLock.lock()
        defer { requestLock.unlock() }
        messageIdCounter += 1
        return messageIdCounter
    }

    private func currentTimestamp() -> UInt64 {
        UInt64(Date().timeIntervalSince1970 * 1000)
    }
}

// MARK: - Errors

enum NativeMessagingError: Error, LocalizedError {
    case connectionClosed
    case invalidMessageLength(UInt32)
    case incompleteMessage
    case readFailed
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .connectionClosed: return "Connection closed"
        case .invalidMessageLength(let len): return "Invalid message length: \(len)"
        case .incompleteMessage: return "Incomplete message received"
        case .readFailed: return "Failed to read from stdin"
        case .writeFailed: return "Failed to write to stdout"
        }
    }
}

// MARK: - Main Entry Point

@main
struct NativeHostMain {
    static func main() async {
        // Configure logging
        let host = NativeMessagingHost()
        await host.run()
    }
}

// MARK: - FileHandle Async Extensions

extension FileHandle {
    func readInBackgroundAndNotify(forModes modes: [RunLoop.Mode], completion: @escaping (Notification) -> Void) {
        let observer = NotificationCenter.default.addObserver(
            forName: FileHandle.readCompletionNotification,
            object: self,
            queue: nil
        ) { notification in
            completion(notification)
        }

        self.readInBackgroundAndNotify()
    }
}
