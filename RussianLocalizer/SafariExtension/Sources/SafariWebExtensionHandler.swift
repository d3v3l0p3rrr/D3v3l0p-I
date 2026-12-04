import SafariServices
import os.log

let logger = OSLog(subsystem: "com.russianlocalizer.SafariExtension", category: "SafariWebExtensionHandler")

class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    
    func beginRequest(with context: NSExtensionContext) {
        os_log("SafariWebExtensionHandler: beginRequest", log: logger, type: .info)
        
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey]
        
        os_log("SafariWebExtensionHandler: Received message: %{public}@", log: logger, type: .info, String(describing: message))
        
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: ["status": "received"]]
        
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
    
    override init() {
        super.init()
        os_log("SafariWebExtensionHandler: Initialized", log: logger, type: .info)
    }
}

@objc(SafariWebExtensionHandler)
class SafariWebExtensionHandlerObjC: SafariWebExtensionHandler {
    // Objective-C compatible entry point
}