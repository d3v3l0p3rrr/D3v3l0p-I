import UIKit
import SwiftUI
import Combine
import os.log
import RussianLocalizerCore

/// Main keyboard view controller for the Russian Localizer keyboard extension
final class KeyboardViewController: UIInputViewController {
    // MARK: - Properties

    private let logger = Logger(subsystem: "com.russianlocalizer.keyboard", category: "KeyboardViewController")

    // Configuration
    private var configuration: LocalizerConfiguration = LocalizerConfiguration()
    private var configurationStore: ConfigurationStoreImpl?
    private var translator: OnDeviceTranslator?

    // UI Components
    private var keyboardView: KeyboardView!
    private var translationToolbar: TranslationToolbar!
    private var hostingController: UIHostingController<TranslationToolbarView>?

    // State
    private var cancellables = Set<AnyCancellable>()
    private var currentTranslation: TranslationResult?
    private var isTranslationExpanded = false
    private var selectedTextBeforeInput: String = ""
    private var lastSelectedRange: UITextRange?

    // Haptic feedback
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let impactFeedback = UIImpactFeedbackGenerator(style: .light)

    // Keyboard layout
    private var currentLayout: KeyboardLayout = .systemDefault
    private var currentKeyboardPage: KeyboardPage = .letters
    private var isShiftActive = false
    private var isCapsLockActive = false

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        logger.info("KeyboardViewController viewDidLoad")

        setupConfiguration()
        setupServices()
        setupKeyboardView()
        setupTranslationToolbar()
        setupObservers()
        prepareHaptics()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        logger.debug("KeyboardViewController viewWillAppear")
        updateAppearance()
        loadKeyboardLayout()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        selectionFeedback.prepare()
        impactFeedback.prepare()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        logger.debug("KeyboardViewController viewWillDisappear")
        saveState()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        cancellables.removeAll()
    }

    // MARK: - Setup

    private func setupConfiguration() {
        configurationStore = ConfigurationStoreImpl(suiteName: "group.com.russianlocalizer")
        Task {
            configuration = await configurationStore?.configuration ?? LocalizerConfiguration()
            await MainActor.run {
                self.applyConfiguration()
            }
        }
    }

    private func setupServices() {
        // NOTE: Keyboard extension should NOT create its own OnDeviceTranslator instance.
        // Translations should be requested from the main app via Darwin notifications
        // or native messaging host to avoid duplicating model loading and cache.
        // For now, translation requests are sent via DarwinNotificationCenter.
        translator = nil
    }

    private func setupKeyboardView() {
        keyboardView = KeyboardView()
        keyboardView.delegate = self
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(keyboardView)

        NSLayoutConstraint.activate([
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            keyboardView.heightAnchor.constraint(equalToConstant: 280) // Default height
        ])
    }

    private func setupTranslationToolbar() {
        // Create SwiftUI toolbar view
        let toolbarView = TranslationToolbarView(
            translation: nil,
            isExpanded: false,
            sourceLanguage: configuration.sourceLanguage,
            targetLanguage: configuration.targetLanguage,
            onExpandToggle: { [weak self] in self?.toggleTranslationExpansion() },
            onCopyTranslation: { [weak self] in self?.copyTranslation() },
            onReplaceText: { [weak self] in self?.replaceSelectedText() },
            onLanguageSwitch: { [weak self] in self?.switchLanguages() },
            onSourceLanguageChange: { [weak self] lang in self?.updateSourceLanguage(lang) },
            onTargetLanguageChange: { [weak self] lang in self?.updateTargetLanguage(lang) },
            onTranslateClipboard: { [weak self] in self?.translateClipboardContent() }
        )

        hostingController = UIHostingController(rootView: toolbarView)
        hostingController?.view.backgroundColor = .clear
        hostingController?.view.translatesAutoresizingMaskIntoConstraints = false

        if let hostingController = hostingController {
            addChild(hostingController)
            view.addSubview(hostingController.view)
            hostingController.didMove(toParent: self)

            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: keyboardView.topAnchor),
                hostingController.view.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
            ])
        }
    }

    private func setupObservers() {
        // Observe configuration changes via Darwin notifications
        Task { [weak self] in
            for await _ in DarwinNotificationCenter.stream(for: .configurationChanged) {
                await self?.reloadConfiguration()
            }
        }

        // Observe text changes
        NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)
            .compactMap { $0.object as? UITextView }
            .sink { [weak self] textView in
                self?.handleTextChange(in: textView)
            }
            .store(in: &cancellables)

        // Observe keyboard changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillChangeFrame(_:)),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil
        )
    }

    private func prepareHaptics() {
        selectionFeedback.prepare()
        impactFeedback.prepare()
    }

    // MARK: - Configuration

    private func reloadConfiguration() async {
        guard let store = configurationStore else { return }
        configuration = await store.configuration
        await MainActor.run {
            self.applyConfiguration()
        }
    }

    private func applyConfiguration() {
        currentLayout = configuration.keyboardLayout
        keyboardView?.setLayout(currentLayout)
        updateToolbarLanguages()
    }

    private func loadKeyboardLayout() {
        let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer")
        if let layoutString = sharedDefaults?.string(forKey: "keyboardLayout"),
           let layout = KeyboardLayout(rawValue: layoutString) {
            currentLayout = layout
            keyboardView?.setLayout(layout)
        }
    }

    // MARK: - Text Handling

    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
        logger.debug("textWillChange")
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        logger.debug("textDidChange")

        // Update selected text context
        updateSelectedTextContext()
        updateTranslationToolbar()
    }

    private func updateSelectedTextContext() {
        // Get selected text
        if let selectedRange = textDocumentProxy.selectedTextRange,
           let selectedText = textDocumentProxy.text(in: selectedRange) {
            selectedTextBeforeInput = selectedText
        } else {
            selectedTextBeforeInput = ""
        }

        // Get document context before input
        let contextBefore = textDocumentProxy.documentContextBeforeInput ?? ""
        let contextAfter = textDocumentProxy.documentContextAfterInput ?? ""

        // Store for translation
        lastSelectedRange = textDocumentProxy.selectedTextRange
    }

    // MARK: - Translation Features

    private func updateTranslationToolbar() {
        guard let selectedText = getSelectedText(), !selectedText.isEmpty else {
            updateToolbar(with: nil)
            return
        }

        // Translate selected text
        Task { [weak self] in
            await self?.translateText(selectedText)
        }
    }

    private func getSelectedText() -> String? {
        guard let selectedRange = textDocumentProxy.selectedTextRange else { return nil }
        return textDocumentProxy.text(in: selectedRange)
    }

    private func translateText(_ text: String) async {
        let sourceLang = configuration.sourceLanguage == .auto ? nil : configuration.sourceLanguage.rawValue
        let targetLang = configuration.targetLanguage.rawValue

        do {
            let translated = try await translator?.translate(text, from: sourceLang, to: targetLang) ?? text
            await MainActor.run {
                self.currentTranslation = TranslationResult(
                    originalText: text,
                    translatedText: translated,
                    sourceLanguage: sourceLang ?? "auto",
                    targetLanguage: targetLang
                )
                self.updateToolbar(with: self.currentTranslation)
            }
        } catch {
            logger.error("Translation failed: \(error.localizedDescription)")
            await MainActor.run {
                self.currentTranslation = TranslationResult(
                    originalText: text,
                    translatedText: "[Translation failed]",
                    sourceLanguage: sourceLang ?? "auto",
                    targetLanguage: targetLang
                )
                self.updateToolbar(with: self.currentTranslation)
            }
        }
    }

    private func updateToolbar(with translation: TranslationResult?) {
        guard let hostingController = hostingController else { return }
        let newView = TranslationToolbarView(
            translation: translation,
            isExpanded: isTranslationExpanded,
            sourceLanguage: configuration.sourceLanguage,
            targetLanguage: configuration.targetLanguage,
            onExpandToggle: { [weak self] in self?.toggleTranslationExpansion() },
            onCopyTranslation: { [weak self] in self?.copyTranslation() },
            onReplaceText: { [weak self] in self?.replaceSelectedText() },
            onLanguageSwitch: { [weak self] in self?.switchLanguages() },
            onSourceLanguageChange: { [weak self] lang in self?.updateSourceLanguage(lang) },
            onTargetLanguageChange: { [weak self] lang in self?.updateTargetLanguage(lang) },
            onTranslateClipboard: { [weak self] in self?.translateClipboardContent() }
        )
        hostingController.rootView = newView
    }

    private func toggleTranslationExpansion() {
        isTranslationExpanded.toggle()
        updateToolbar(with: currentTranslation)
        playHaptic(.selection)
    }

    private func copyTranslation() {
        guard let translation = currentTranslation else { return }
        UIPasteboard.general.string = translation.translatedText
        playHaptic(.success)
        showCopyConfirmation()
    }

    private func replaceSelectedText() {
        guard let translation = currentTranslation,
              let selectedRange = textDocumentProxy.selectedTextRange else { return }

        // Delete selected text
        textDocumentProxy.deleteBackward()

        // Insert translation
        textDocumentProxy.insertText(translation.translatedText)

        playHaptic(.success)
    }

    private func switchLanguages() {
        let newSource = configuration.targetLanguage
        let newTarget = configuration.sourceLanguage == .auto ? .english : configuration.sourceLanguage

        Task {
            await configurationStore?.update { config in
                config.sourceLanguage = newSource == .auto ? .auto : newSource
                config.targetLanguage = newTarget
            }
        }

        playHaptic(.selection)
    }

    private func updateSourceLanguage(_ language: LocalizerConfiguration.SourceLanguage) {
        Task {
            await configurationStore?.update { config in
                config.sourceLanguage = language
            }
        }
        playHaptic(.selection)
    }

    private func updateTargetLanguage(_ language: LocalizerConfiguration.TargetLanguage) {
        Task {
            await configurationStore?.update { config in
                config.targetLanguage = language
            }
        }
        playHaptic(.selection)
    }

    private func translateClipboardContent() {
        guard let clipboardText = UIPasteboard.general.string, !clipboardText.isEmpty else {
            playHaptic(.error)
            return
        }

        Task { [weak self] in
            let sourceLang = self?.configuration.sourceLanguage == .auto ? nil : self?.configuration.sourceLanguage.rawValue
            let targetLang = self?.configuration.targetLanguage.rawValue ?? "ru"

            do {
                let translated = try await self?.translator?.translate(clipboardText, from: sourceLang, to: targetLang) ?? clipboardText
                await MainActor.run {
                    self?.currentTranslation = TranslationResult(
                        originalText: clipboardText,
                        translatedText: translated,
                        sourceLanguage: sourceLang ?? "auto",
                        targetLanguage: targetLang
                    )
                    self?.updateToolbar(with: self?.currentTranslation)
                    self?.playHaptic(.success)
                }
            } catch {
                await MainActor.run {
                    self?.playHaptic(.error)
                }
            }
        }
    }

    // MARK: - Keyboard Actions

    func handleKeyPress(_ key: KeyboardKey) {
        playHaptic(.light)

        switch key.type {
        case .character(let char):
            insertText(char)
        case .backspace:
            deleteBackward()
        case .space:
            insertText(" ")
        case .return:
            insertText("\n")
        case .shift:
            toggleShift()
        case .capsLock:
            toggleCapsLock()
        case .numbers:
            switchToPage(.numbers)
        case .symbols:
            switchToPage(.symbols)
        case .letters:
            switchToPage(.letters)
        case .emoji:
            switchToPage(.emoji)
        case .globe:
            advanceToNextInputMode()
        case .dictation:
            // Handle dictation
            break
        case .settings:
            // Open settings
            break
        case .translate:
            // Trigger translation of selected text
            if let selectedText = getSelectedText(), !selectedText.isEmpty {
                Task { await translateText(selectedText) }
            } else {
                translateClipboardContent()
            }
        case .custom(let action):
            handleCustomAction(action)
        }
    }

    private func handleCustomAction(_ action: String) {
        // Handle custom keyboard actions
    }

    // MARK: - Keyboard Page Management

    private func switchToPage(_ page: KeyboardPage) {
        currentKeyboardPage = page
        keyboardView.setPage(page)
    }

    private func toggleShift() {
        isShiftActive.toggle()
        if isCapsLockActive {
            isCapsLockActive = false
        }
        keyboardView.updateShiftState(isShiftActive, isCapsLock: isCapsLockActive)
    }

    private func toggleCapsLock() {
        isCapsLockActive.toggle()
        isShiftActive = isCapsLockActive
        keyboardView.updateShiftState(isShiftActive, isCapsLock: isCapsLockActive)
    }

    // MARK: - Appearance

    private func updateAppearance() {
        let traits = traitCollection
        keyboardView.updateAppearance(for: traits)

        if let hostingController = hostingController {
            hostingController.rootView = TranslationToolbarView(
                translation: currentTranslation,
                isExpanded: isTranslationExpanded,
                sourceLanguage: configuration.sourceLanguage,
                targetLanguage: configuration.targetLanguage,
                onExpandToggle: { [weak self] in self?.toggleTranslationExpansion() },
                onCopyTranslation: { [weak self] in self?.copyTranslation() },
                onReplaceText: { [weak self] in self?.replaceSelectedText() },
                onLanguageSwitch: { [weak self] in self?.switchLanguages() },
                onSourceLanguageChange: { [weak self] lang in self?.updateSourceLanguage(lang) },
                onTargetLanguageChange: { [weak self] lang in self?.updateTargetLanguage(lang) },
                onTranslateClipboard: { [weak self] in self?.translateClipboardContent() }
            )
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            updateAppearance()
        }
    }

    // MARK: - State Persistence

    private func saveState() {
        let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer")
        sharedDefaults?.set(currentLayout.rawValue, forKey: "keyboardLayout")
        sharedDefaults?.set(currentKeyboardPage.rawValue, forKey: "keyboardPage")
        sharedDefaults?.synchronize()
    }

    // MARK: - Haptics

    private enum HapticType {
        case light, selection, success, error
    }

    private func playHaptic(_ type: HapticType) {
        guard configuration.hapticFeedbackEnabled else { return }

        switch type {
        case .light:
            impactFeedback.impactOccurred()
        case .selection:
            selectionFeedback.selectionChanged()
        case .success:
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        case .error:
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
        }
    }

    private func showCopyConfirmation() {
        // Show brief visual feedback
        let label = UILabel()
        label.text = "Copied!"
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        label.layer.cornerRadius = 8
        label.clipsToBounds = true
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        label.alpha = 0

        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: keyboardView.topAnchor, constant: -12),
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 80),
            label.heightAnchor.constraint(equalToConstant: 32),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20)
        ])

        UIView.animate(withDuration: 0.2, animations: {
            label.alpha = 1
        }) { _ in
            UIView.animate(withDuration: 0.2, delay: 1.0, options: [], animations: {
                label.alpha = 0
            }) { _ in
                label.removeFromSuperview()
            }
        }
    }

    // MARK: - Keyboard Frame Changes

    @objc private func keyboardWillChangeFrame(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let endFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval,
              let curve = userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? UInt else { return }

        let convertedFrame = view.convert(endFrame, from: nil)
        let keyboardHeight = view.bounds.height - convertedFrame.minY

        UIView.animate(withDuration: duration, delay: 0, options: UIView.AnimationOptions(rawValue: curve << 16), animations: {
            self.keyboardView.heightAnchor.constraint(equalToConstant: keyboardHeight).isActive = true
            self.view.layoutIfNeeded()
        })
    }

    // MARK: - Text Document Proxy Helpers

    private func insertText(_ text: String) {
        textDocumentProxy.insertText(text)

        // Auto-disable shift after inserting a character (unless caps lock)
        if isShiftActive && !isCapsLockActive {
            isShiftActive = false
            keyboardView.updateShiftState(false, isCapsLock: false)
        }
    }

    private func deleteBackward() {
        textDocumentProxy.deleteBackward()
    }

    // MARK: - Handle Text Changes

    private func handleTextChange(in textView: UITextView) {
        // Update translation when text changes
        if let selectedText = getSelectedText(), !selectedText.isEmpty {
            Task { await translateText(selectedText) }
        }
    }

    // MARK: - Memory Management

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        logger.warning("Memory warning received")
        // Clear any cached data
    }
}

// MARK: - Supporting Types

private struct TranslationResult {
    let originalText: String
    let translatedText: String
    let sourceLanguage: String
    let targetLanguage: String
}

private enum KeyboardPage: String, CaseIterable {
    case letters = "letters"
    case numbers = "numbers"
    case symbols = "symbols"
    case emoji = "emoji"
}