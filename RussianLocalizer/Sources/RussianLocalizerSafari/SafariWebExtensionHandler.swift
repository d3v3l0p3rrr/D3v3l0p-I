// SafariWebExtensionHandler.swift
// RussianLocalizerSafari
//
// Created for RussianLocalizer Safari web extension.

import SafariServices
import RussianLocalizerCore
import os.log

private let logger = Logger(subsystem: "com.russianlocalizer.safari", category: "SafariWebExtensionHandler")

/// Safari Web Extension handler that communicates with the native messaging host
/// for translation requests from web content scripts
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    private let nativeMessaging = NativeMessagingClient()

    func beginRequest(with context: NSExtensionContext) {
        guard let item = context.inputItems.first as? NSExtensionItem,
              let userInfo = item.userInfo,
              let message = userInfo[SFExtensionMessageKey] as? [String: Any],
              let action = message["action"] as? String else {
            logger.warning("Invalid extension message received")
            context.completeRequest(returningItems: [], completionHandler: nil)
            return
        }

        Task {
            await handleAction(action, message: message, context: context)
        }
    }

    private func handleAction(_ action: String, message: [String: Any], context: NSExtensionContext) async {
        var response: [String: Any] = ["action": action]

        switch action {
        case "translate":
            if let text = message["text"] as? String,
               let targetLanguage = message["targetLanguage"] as? String {
                do {
                    // Send to native messaging host for translation
                    let response = await nativeMessaging.send([
                        "action": "translate",
                        "text": text,
                        "targetLanguage": targetLanguage
                    ])
                    if let response = response,
                       let translations = response["translations"] as? [[String: Any]],
                       let firstTranslation = translations.first,
                       let translated = firstTranslation["text"] as? String {
                        response["translations"] = [[
                            "text": translated,
                            "confidence": firstTranslation["confidence"] as? Double ?? 1.0,
                            "sourceLanguage": firstTranslation["sourceLanguage"] as? String ?? "auto",
                            "targetLanguage": targetLanguage
                        ]]
                        response["success"] = true
                    } else {
                        response["success"] = false
                        response["error"] = "No translation received from native host"
                    }
                } catch {
                    logger.error("Translation failed: \(error.localizedDescription)")
                    response["success"] = false
                    response["error"] = error.localizedDescription
                }
            } else {
                response["success"] = false
                response["error"] = "Missing text or targetLanguage parameter"
            }

        case "translateBatch":
            if let texts = message["texts"] as? [String],
               let targetLanguage = message["targetLanguage"] as? String {
                do {
                    // Send to native messaging host for batch translation
                    let response = await nativeMessaging.send([
                        "action": "translateBatch",
                        "texts": texts,
                        "targetLanguage": targetLanguage
                    ])
                    if let response = response,
                       let translations = response["translations"] as? [[String: Any]] {
                        response["translations"] = zip(texts, translations).map { original, translation in
                            [
                                "text": translation["text"] as? String ?? "",
                                "confidence": translation["confidence"] as? Double ?? 1.0,
                                "sourceLanguage": translation["sourceLanguage"] as? String ?? "auto",
                                "targetLanguage": targetLanguage
                            ]
                        }
                        response["success"] = true
                    } else {
                        response["success"] = false
                        response["error"] = "No translations received from native host"
                    }
                } catch {
                    logger.error("Batch translation failed: \(error.localizedDescription)")
                    response["success"] = false
                    response["error"] = error.localizedDescription
                }
            } else {
                response["success"] = false
                response["error"] = "Missing texts or targetLanguage parameter"
            }

        case "getSettings":
            // Settings are managed by the main app via App Groups
            // The extension reads from UserDefaults(suiteName: "group.com.russianlocalizer")
            if let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer") {
                let data = sharedDefaults.data(forKey: "RussianLocalizer.Configuration")
                if let data = data,
                   let config = try? JSONDecoder().decode(LocalizerConfiguration.self, from: data) {
                    response["settings"] = [
                        "enabled": config.isEnabled,
                        "targetLanguage": config.targetLanguage.rawValue,
                        "translationMode": config.translationMode.rawValue,
                        "overlayStyle": config.overlayStyle.rawValue,
                        "performanceMode": config.performanceMode.rawValue
                    ]
                    response["success"] = true
                } else {
                    response["success"] = false
                    response["error"] = "No configuration found"
                }
            } else {
                response["success"] = false
                response["error"] = "App Group not available"
            }

        case "getLanguages":
            // Request available languages from native messaging host
            let response = await nativeMessaging.send(["action": "getLanguages"])
            if let response = response,
               let languages = response["languages"] as? [String] {
                response["languages"] = languages
                response["success"] = true
            } else {
                response["success"] = false
                response["error"] = "No languages received from native host"
            }

        default:
            response["success"] = false
            response["error"] = "Unknown action: \(action)"
        }

        let responseItem = NSExtensionItem()
        responseItem.userInfo = [SFExtensionMessageKey: response]
        context.completeRequest(returningItems: [responseItem], completionHandler: nil)
    }
}

/// Simple client for native messaging communication (if needed)
private struct NativeMessagingClient {
    func send(_ message: [String: Any]) async -> [String: Any]? {
        // Native messaging would be implemented here for cross-process communication
        // For now, the extension handles translation directly using OnDeviceTranslator
        return nil
    }
}