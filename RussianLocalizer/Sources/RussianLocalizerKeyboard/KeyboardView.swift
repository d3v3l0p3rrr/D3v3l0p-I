// KeyboardView.swift
// RussianLocalizerKeyboard
//
// Created for RussianLocalizer keyboard extension.

import UIKit

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ keyboardView: KeyboardView, didTapKey key: String)
    func keyboardViewDidTapBackspace(_ keyboardView: KeyboardView)
    func keyboardViewDidTapReturn(_ keyboardView: KeyboardView)
    func keyboardViewDidTapSpace(_ keyboardView: KeyboardView)
    func keyboardViewDidTapSwitchKeyboard(_ keyboardView: KeyboardView)
}

class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?

    private let stackView = UIStackView()
    private var keyButtons: [UIButton] = []

    // Russian keyboard layout
    private let keyboardLayout: [[String]] = [
        ["й", "ц", "у", "к", "е", "н", "г", "ш", "щ", "з", "х", "ъ"],
        ["ф", "ы", "в", "а", "п", "р", "о", "л", "д", "ж", "э"],
        ["я", "ч", "с", "м", "и", "т", "ь", "б", "ю"],
    ]

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        backgroundColor = .systemBackground

        stackView.axis = .vertical
        stackView.distribution = .fillEqually
        stackView.spacing = 4
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])

        createKeyboardRows()
    }

    private func createKeyboardRows() {
        for (rowIndex, row) in keyboardLayout.enumerated() {
            let rowStackView = UIStackView()
            rowStackView.axis = .horizontal
            rowStackView.distribution = .fillEqually
            rowStackView.spacing = 4

            for key in row {
                let button = createKeyButton(title: key)
                rowStackView.addArrangedSubview(button)
                keyButtons.append(button)
            }

            // Add special keys for bottom row
            if rowIndex == keyboardLayout.count - 1 {
                let switchButton = createSpecialButton(title: "🌐", action: #selector(switchKeyboardTapped))
                let spaceButton = createSpecialButton(title: "space", action: #selector(spaceTapped))
                let backspaceButton = createSpecialButton(title: "⌫", action: #selector(backspaceTapped))
                let returnButton = createSpecialButton(title: "return", action: #selector(returnTapped))

                rowStackView.insertArrangedSubview(switchButton, at: 0)
                rowStackView.addArrangedSubview(spaceButton)
                rowStackView.addArrangedSubview(backspaceButton)
                rowStackView.addArrangedSubview(returnButton)

                // Adjust space button width
                spaceButton.widthAnchor.constraint(equalTo: rowStackView.widthAnchor, multiplier: 0.4).isActive = true
            }

            stackView.addArrangedSubview(rowStackView)
        }
    }

    private func createKeyButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 22, weight: .medium)
        button.setTitleColor(.label, for: .normal)
        button.backgroundColor = .secondarySystemBackground
        button.layer.cornerRadius = 6
        button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func createSpecialButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 18, weight: .medium)
        button.setTitleColor(.label, for: .normal)
        button.backgroundColor = .tertiarySystemBackground
        button.layer.cornerRadius = 6
        button.addTarget(self, action: action, for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    @objc private func keyTapped(_ sender: UIButton) {
        guard let key = sender.title(for: .normal) else { return }
        delegate?.keyboardView(self, didTapKey: key)
    }

    @objc private func backspaceTapped() {
        delegate?.keyboardViewDidTapBackspace(self)
    }

    @objc private func returnTapped() {
        delegate?.keyboardViewDidTapReturn(self)
    }

    @objc private func spaceTapped() {
        delegate?.keyboardViewDidTapSpace(self)
    }

    @objc private func switchKeyboardTapped() {
        delegate?.keyboardViewDidTapSwitchKeyboard(self)
    }
}