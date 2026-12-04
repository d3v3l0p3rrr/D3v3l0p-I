import Foundation
import os.log

let nativeMessagingLogger = OSLog(subsystem: "com.russianlocalizer.nativehost", category: "NativeMessagingHost")

// MARK: - JSON-RPC Protocol

struct JSONRPCRequest: Codable {
    let jsonrpc: String = "2.0"
    let method: String
    let params: [String: AnyCodable]?
    let id: AnyCodable?
}

struct JSONRPCResponse: Codable {
    let jsonrpc: String = "2.0"
    let result: AnyCodable?
    let error: JSONRPCError?
    let id: AnyCodable?
}

struct JSONRPCError: Codable {
    let code: Int
    let message: String
    let data: AnyCodable?
}

struct AnyCodable: Codable {
    let value: Any
    
    init(_ value: Any) {
        self.value = value
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            value = NSNull()
        }
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let bool as Bool: try container.encode(bool)
        case let int as Int: try container.encode(int)
        case let double as Double: try container.encode(double)
        case let string as String: try container.encode(string)
        case let array as [Any]: try container.encode(array.map { AnyCodable($0) })
        case let dict as [String: Any]: try container.encode(dict.mapValues { AnyCodable($0) })
        default: try container.encodeNil()
        }
    }
}

// MARK: - Native Messaging Host

class NativeMessagingHost {
    private let inputHandle = FileHandle.standardInput
    private let outputHandle = FileHandle.standardOutput
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var isRunning = true
    
    // Translation engine (placeholder for ML model integration)
    private let translationEngine = TranslationEngine()
    
    func run() {
        os_log("NativeMessagingHost: Starting", log: nativeMessagingLogger, type: .info)
        
        // Set up stdin reading
        let stdin = FileHandle.standardInput
        stdin.readabilityHandler = { [weak self] handle in
            self?.handleInput(handle)
        }
        
        // Keep the process alive
        RunLoop.current.run()
    }
    
    private func handleInput(_ handle: FileHandle) {
        let data = handle.availableData
        guard !data.isEmpty else {
            os_log("NativeMessagingHost: EOF received, shutting down", log: nativeMessagingLogger, type: .info)
            shutdown()
            return
        }
        
        do {
            // Read message length (first 4 bytes, native messaging protocol)
            var offset = 0
            while offset < data.count {
                guard offset + 4 <= data.count else { break }
                let lengthData = data.subdata(in: offset..<offset+4)
                let messageLength = lengthData.withUnsafeBytes { $0.load(as: UInt32.self) }.littleEndian
                offset += 4
                
                guard offset + Int(messageLength) <= data.count else { break }
                let messageData = data.subdata(in: offset..<offset+Int(messageLength))
                offset += Int(messageLength)
                
                processMessage(messageData)
            }
        } catch {
            os_log("NativeMessagingHost: Error processing input: %{public}@", log: nativeMessagingLogger, type: .error, error.localizedDescription)
        }
    }
    
    private func processMessage(_ data: Data) {
        do {
            let request = try decoder.decode(JSONRPCRequest.self, from: data)
            os_log("NativeMessagingHost: Received request: %{public}@", log: nativeMessagingLogger, type: .info, request.method)
            
            let response: JSONRPCResponse
            
            switch request.method {
            case "translate":
                response = handleTranslate(request)
            case "detectLanguage":
                response = handleDetectLanguage(request)
            case "getSupportedLanguages":
                response = handleGetSupportedLanguages(request)
            case "ping":
                response = JSONRPCResponse(result: AnyCodable(["status": "ok"]), error: nil, id: request.id)
            default:
                response = JSONRPCResponse(
                    result: nil,
                    error: JSONRPCError(code: -32601, message: "Method not found", data: nil),
                    id: request.id
                )
            }
            
            sendResponse(response)
            
        } catch {
            os_log("NativeMessagingHost: Decode error: %{public}@", log: nativeMessagingLogger, type: .error, error.localizedDescription)
            let errorResponse = JSONRPCResponse(
                result: nil,
                error: JSONRPCError(code: -32700, message: "Parse error", data: AnyCodable(error.localizedDescription)),
                id: nil
            )
            sendResponse(errorResponse)
        }
    }
    
    private func handleTranslate(_ request: JSONRPCRequest) -> JSONRPCResponse {
        guard let params = request.params,
              let texts = params["texts"]?.value as? [String],
              let targetLanguage = params["targetLanguage"]?.value as? String else {
            return JSONRPCResponse(
                result: nil,
                error: JSONRPCError(code: -32602, message: "Invalid params", data: nil),
                id: request.id
            )
        }
        
        let sourceLanguage = params["sourceLanguage"]?.value as? String
        
        do {
            let translations = try translationEngine.translateBatch(
                texts: texts,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage
            )
            return JSONRPCResponse(
                result: AnyCodable(["translations": translations]),
                error: nil,
                id: request.id
            )
        } catch {
            return JSONRPCResponse(
                result: nil,
                error: JSONRPCError(code: -32000, message: "Translation failed", data: AnyCodable(error.localizedDescription)),
                id: request.id
            )
        }
    }
    
    private func handleDetectLanguage(_ request: JSONRPCRequest) -> JSONRPCResponse {
        guard let params = request.params,
              let text = params["text"]?.value as? String else {
            return JSONRPCResponse(
                result: nil,
                error: JSONRPCError(code: -32602, message: "Invalid params", data: nil),
                id: request.id
            )
        }
        
        let language = translationEngine.detectLanguage(text: text)
        return JSONRPCResponse(
            result: AnyCodable(["language": language]),
            error: nil,
            id: request.id
        )
    }
    
    private func handleGetSupportedLanguages(_ request: JSONRPCRequest) -> JSONRPCResponse {
        let languages = translationEngine.getSupportedLanguages()
        return JSONRPCResponse(
            result: AnyCodable(["languages": languages]),
            error: nil,
            id: request.id
        )
    }
    
    private func sendResponse(_ response: JSONRPCResponse) {
        do {
            let data = try encoder.encode(response)
            var length = UInt32(data.count).littleEndian
            let lengthData = Data(bytes: &length, count: 4)
            outputHandle.write(lengthData)
            outputHandle.write(data)
        } catch {
            os_log("NativeMessagingHost: Encode error: %{public}@", log: nativeMessagingLogger, type: .error, error.localizedDescription)
        }
    }
    
    private func shutdown() {
        isRunning = false
        inputHandle.readabilityHandler = nil
        exit(0)
    }
}

// MARK: - Translation Engine (Placeholder for ML Model)

class TranslationEngine {
    // Supported languages
    private let supportedLanguages = [
        "ru": "Russian", "en": "English", "es": "Spanish", "fr": "French",
        "de": "German", "it": "Italian", "pt": "Portuguese", "zh": "Chinese",
        "ja": "Japanese", "ko": "Korean", "ar": "Arabic", "hi": "Hindi",
        "nl": "Dutch", "pl": "Polish", "tr": "Turkish", "vi": "Vietnamese"
    ]
    
    func translateBatch(texts: [String], sourceLanguage: String?, targetLanguage: String) throws -> [String] {
        // This is a placeholder. In production, integrate with Core ML model or on-device translation.
        // For now, return mock translations for demonstration.
        
        return texts.map { text in
            // Simple mock: prepend "[RU] " to indicate translation
            // Replace with actual ML model inference
            return mockTranslate(text: text, from: sourceLanguage ?? "auto", to: targetLanguage)
        }
    }
    
    private func mockTranslate(text: String, from: String, to: String) -> String {
        // Mock translation - in production, use Core ML / on-device model
        if to == "ru" {
            // Simple word replacement for demo
            let replacements: [String: String] = [
                "hello": "привет", "world": "мир", "the": "", "a": "", "an": "",
                "and": "и", "or": "или", "but": "но", "if": "если", "then": "то",
                "is": "есть", "are": "суть", "was": "был", "were": "были",
                "this": "это", "that": "то", "these": "эти", "those": "те",
                "here": "здесь", "there": "там", "now": "сейчас", "today": "сегодня",
                "page": "страница", "translate": "перевести", "language": "язык",
                "settings": "настройки", "options": "параметры", "help": "помощь"
            ]
            
            var result = text.lowercased()
            for (eng, rus) in replacements {
                result = result.replacingOccurrences(of: eng, with: rus)
            }
            return result.isEmpty ? "[RU] \(text)" : result.capitalized
        }
        return "[\(to.uppercased())] \(text)"
    }
    
    func detectLanguage(text: String) -> String {
        // Simple heuristic for demo
        let cyrillic = text.range(of: "[а-яё]", options: .regularExpression) != nil
        let chinese = text.range(of: "[\\u4e00-\\u9fff]", options: .regularExpression) != nil
        let japanese = text.range(of: "[\\u3040-\\u30ff]", options: .regularExpression) != nil
        let korean = text.range(of: "[\\uac00-\\ud7af]", options: .regularExpression) != nil
        let arabic = text.range(of: "[\\u0600-\\u06ff]", options: .regularExpression) != nil
        
        if cyrillic { return "ru" }
        if chinese { return "zh" }
        if japanese { return "ja" }
        if korean { return "ko" }
        if arabic { return "ar" }
        return "en"
    }
    
    func getSupportedLanguages() -> [[String: String]] {
        return supportedLanguages.map { ["code": $0.key, "name": $0.value] }
    }
}

// MARK: - Entry Point

let host = NativeMessagingHost()
host.run()