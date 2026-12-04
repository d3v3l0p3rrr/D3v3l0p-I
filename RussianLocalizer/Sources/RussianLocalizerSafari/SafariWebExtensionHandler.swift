// SafariWebExtensionHandler.swift
// RussianLocalizerSafari
//
// Created for RussianLocalizer Safari web extension.

import SafariServices
import RussianLocalizerCore

class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {

    private let orchestrator = LocalizerOrchestrator.shared

    func beginRequest(with context: NSExtensionContext) {
        guard let item = context.inputItems.first as? NSExtensionItem,
              let userInfo = item.userInfo,
              let message = userInfo[SFExtensionMessageKey] as? [String: Any],
              let action = message["action"] as? String else {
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
            if let text = message["text"] as? String {
                let result = await orchestrator.translate(text: text)
                response["translations"] = result.translations.map { [
                    "text": $0.translatedText,
                    "confidence": $0.confidence,
                    "sourceLanguage": $0.sourceLanguage,
                    "targetLanguage": $0.targetLanguage
                ]}
                response["success"] = true
            } else {
                response["success"] = false
                response["error"] = "Missing text parameter"
            }

        case "getSettings":
            let config = ConfigurationStore.shared.currentConfiguration
            response["settings"] = [
                "enabled": config.isEnabled,
                "targetLanguage": config.targetLanguage,
                "showConfidence": config.showConfidence
            ]
            response["success"] = true

        case "updateSettings":
            if let settings = message["settings"] as? [String: Any] {
                var config = ConfigurationStore.shared.currentConfiguration
                if let enabled = settings["enabled"] as? Bool {
                    config.isEnabled = enabled
                }
                if let targetLanguage = settings["targetLanguage"] as? String {
                    config.targetLanguage = targetLanguage
                }
                if let showConfidence = settings["showConfidence"] as? Bool {
                    config.showConfidence = showConfidence
                }
                ConfigurationStore.shared.save(configuration: config)
                response["success"] = true
            } else {
                response["success"] = false
                response["error"] = "Missing settings parameter"
            }

        case "getHistory":
            let history = await orchestrator.getTranslationHistory()
            response["history"] = history.map { [
                "originalText": $0.originalText,
                "translatedText": $0.translatedText,
                "timestamp": $0.timestamp.timeIntervalSince1970,
                "sourceLanguage": $0.sourceLanguage,
                "targetLanguage": $0.targetLanguage
            ]}
            response["success"] = true

        default:
            response["success"] = false
            response["error"] = "Unknown action: \(action)"
        }

        let responseItem = NSExtensionItem()
        responseItem.userInfo = [SFExtensionMessageKey: response]
        context.completeRequest(returningItems: [responseItem], completionHandler: nil)
    }
}