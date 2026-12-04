// KeyboardViewController.swift
// RussianLocalizerKeyboard
//
// Created for RussianLocalizer keyboard extension.

import UIKit
import RussianLocalizerCore

class KeyboardViewController: UIInputViewController {

    private var keyboardView: KeyboardView!
    private var translationToolbar: TranslationToolbar!

    override func viewDidLoad() {
        super.viewDidLoad()

        setupKeyboardView()
        setupTranslationToolbar()
        setupConstraints()
    }

    private func setupKeyboardView() {
        keyboardView = KeyboardView()
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        keyboardView.delegate = self
        view.addSubview(keyboardView)
    }

    private func setupTranslationToolbar() {
        translationToolbar = TranslationToolbar()
        translationToolbar.translatesAutoresizingMaskIntoConstraints = false
        translationToolbar.delegate = self
        view.addSubview(translationToolbar)
    }

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            // Translation toolbar at top
            translationToolbar.topAnchor.constraint(equalTo: view.topAnchor),
            translationToolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            translationToolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            translationToolbar.heightAnchor.constraint(equalToConstant: 44),

            // Keyboard view below toolbar
            keyboardView.topAnchor.constraint(equalTo: translationToolbar.bottomAnchor),
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
    }
}

extension KeyboardViewController: KeyboardViewDelegate {
    func keyboardView(_ keyboardView: KeyboardView, didTapKey key: String) {
        textDocumentProxy.insertText(key)
    }

    func keyboardViewDidTapBackspace(_ keyboardView: KeyboardView) {
        textDocumentProxy.deleteBackward()
    }

    func keyboardViewDidTapReturn(_ keyboardView: KeyboardView) {
        textDocumentProxy.insertText("\n")
    }

    func keyboardViewDidTapSpace(_ keyboardView: KeyboardView) {
        textDocumentProxy.insertText(" ")
    }

    func keyboardViewDidTapSwitchKeyboard(_ keyboardView: KeyboardView) {
        advanceToNextInputMode()
    }
}

extension KeyboardViewController: TranslationToolbarDelegate {
    func translationToolbar(_ toolbar: TranslationToolbar, didSelectTranslation translation: String) {
        textDocumentProxy.insertText(translation)
    }

    func translationToolbarDidRequestTranslation(_ toolbar: TranslationToolbar) {
        // Request translation from core
        let orchestrator = LocalizerOrchestrator.shared
        Task {
            // Get selected text from textDocumentProxy
            if let selectedText = textDocumentProxy.selectedText {
                let result = await orchestrator.translate(text: selectedText)
                await MainActor.run {
                    translationToolbar.updateTranslations(result.translations)
                }
            }
        }
    }
}