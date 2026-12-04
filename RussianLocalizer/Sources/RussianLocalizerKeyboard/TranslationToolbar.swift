// TranslationToolbar.swift
// RussianLocalizerKeyboard
//
// Created for RussianLocalizer keyboard extension.

import UIKit
import RussianLocalizerCore

protocol TranslationToolbarDelegate: AnyObject {
    func translationToolbar(_ toolbar: TranslationToolbar, didSelectTranslation translation: String)
    func translationToolbarDidRequestTranslation(_ toolbar: TranslationToolbar)
}

class TranslationToolbar: UIView {

    weak var delegate: TranslationToolbarDelegate?

    private let collectionView: UICollectionView
    private var translations: [TranslationRecord] = []

    override init(frame: CGRect) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 120, height: 36)
        layout.minimumInteritemSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .systemBackground
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(TranslationCell.self, forCellWithReuseIdentifier: "TranslationCell")
        collectionView.dataSource = self
        collectionView.delegate = self

        super.init(frame: frame)

        setupView()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupView() {
        backgroundColor = .systemBackground
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.1
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowRadius = 2

        collectionView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func updateTranslations(_ translations: [TranslationRecord]) {
        self.translations = translations
        collectionView.reloadData()
    }
}

extension TranslationToolbar: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return translations.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "TranslationCell", for: indexPath) as! TranslationCell
        let translation = translations[indexPath.item]
        cell.configure(with: translation.translatedText)
        return cell
    }
}

extension TranslationToolbar: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let translation = translations[indexPath.item]
        delegate?.translationToolbar(self, didSelectTranslation: translation.translatedText)
    }
}

private class TranslationCell: UICollectionViewCell {

    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupView() {
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 18
        layer.masksToBounds = true

        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        label.textColor = .label
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
        ])
    }

    func configure(with text: String) {
        label.text = text
    }
}