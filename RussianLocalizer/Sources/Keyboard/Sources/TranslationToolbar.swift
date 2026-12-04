import SwiftUI
import RussianLocalizerCore

// MARK: - Translation Result Model

struct TranslationResult: Identifiable, Equatable {
    let id = UUID()
    let originalText: String
    let translatedText: String
    let sourceLanguage: String
    let targetLanguage: String
    var confidence: Float = 1.0
}

// MARK: - Translation Toolbar View

struct TranslationToolbarView: View {
    let translation: TranslationResult?
    let isExpanded: Bool
    let sourceLanguage: LocalizerConfiguration.SourceLanguage
    let targetLanguage: LocalizerConfiguration.TargetLanguage

    let onExpandToggle: () -> Void
    let onCopyTranslation: () -> Void
    let onReplaceText: () -> Void
    let onLanguageSwitch: () -> Void
    let onSourceLanguageChange: (LocalizerConfiguration.SourceLanguage) -> Void
    let onTargetLanguageChange: (LocalizerConfiguration.TargetLanguage) -> Void
    let onTranslateClipboard: () -> Void

    @State private var showLanguagePicker = false
    @State private var showSourceLanguagePicker = false
    @State private var showTargetLanguagePicker = false

    var body: some View {
        VStack(spacing: 0) {
            if let translation = translation {
                TranslationPreviewView(
                    translation: translation,
                    isExpanded: isExpanded,
                    onExpandToggle: onExpandToggle,
                    onCopy: onCopyTranslation,
                    onReplace: onReplaceText
                )
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
            }

            ToolbarButtonRow(
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                onLanguageSwitch: onLanguageSwitch,
                onSourceLanguageTap: { showSourceLanguagePicker = true },
                onTargetLanguageTap: { showTargetLanguagePicker = true },
                onTranslateClipboard: onTranslateClipboard,
                onSettingsTap: { showLanguagePicker = true }
            )
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .background(Material.regularMaterial)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: translation?.id)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isExpanded)
        .sheet(isPresented: $showSourceLanguagePicker) {
            LanguagePickerView(
                title: "Source Language",
                selectedLanguage: sourceLanguage,
                onSelect: onSourceLanguageChange
            )
        }
        .sheet(isPresented: $showTargetLanguagePicker) {
            LanguagePickerView(
                title: "Target Language",
                selectedLanguage: targetLanguage,
                onSelect: onTargetLanguageChange
            )
        }
    }
}

// MARK: - Translation Preview View

struct TranslationPreviewView: View {
    let translation: TranslationResult
    let isExpanded: Bool
    let onExpandToggle: () -> Void
    let onCopy: () -> Void
    let onReplace: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                ExpandedTranslationView(
                    translation: translation,
                    onCollapse: onExpandToggle,
                    onCopy: onCopy,
                    onReplace: onReplace
                )
            } else {
                CollapsedTranslationView(
                    translation: translation,
                    onExpand: onExpandToggle,
                    onCopy: onCopy,
                    onReplace: onReplace
                )
            }
        }
    }
}

// MARK: - Collapsed Translation View

struct CollapsedTranslationView: View {
    let translation: TranslationResult
    let onExpand: () -> Void
    let onCopy: () -> Void
    let onReplace: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Source language indicator
            Text(flagForLanguage(translation.sourceLanguage))
                .font(.title2)

            VStack(alignment: .leading, spacing: 2) {
                Text(translation.originalText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Text(translation.translatedText)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer()

            // Action buttons
            HStack(spacing: 4) {
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.blue)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Copy translation")

                Button(action: onReplace) {
                    Image(systemName: "arrow.right.to.line")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.green)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Replace text with translation")

                Button(action: onExpand) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Expand translation")
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }
}

// MARK: - Expanded Translation View

struct ExpandedTranslationView: View {
    let translation: TranslationResult
    let onCollapse: () -> Void
    let onCopy: () -> Void
    let onReplace: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header with languages and collapse button
            HStack {
                HStack(spacing: 8) {
                    Text(flagForLanguage(translation.sourceLanguage))
                        .font(.title2)
                    Text(languageName(for: translation.sourceLanguage))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)

                    Text(flagForLanguage(translation.targetLanguage))
                        .font(.title2)
                    Text(languageName(for: translation.targetLanguage))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(action: onCollapse) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Collapse translation")
            }

            Divider()

            // Original text
            VStack(alignment: .leading, spacing: 4) {
                Text("Original")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(translation.originalText)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider()

            // Translated text
            VStack(alignment: .leading, spacing: 4) {
                Text("Translation")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(translation.translatedText)
                    .font(.body)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }

            // Action buttons
            HStack(spacing: 12) {
                Button(action: onCopy) {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.subheadline)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.blue)

                Button(action: onReplace) {
                    Label("Replace", systemImage: "arrow.right.to.line")
                        .font(.subheadline)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.green)

                Spacer()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }
}

// MARK: - Toolbar Button Row

struct ToolbarButtonRow: View {
    let sourceLanguage: LocalizerConfiguration.SourceLanguage
    let targetLanguage: LocalizerConfiguration.TargetLanguage
    let onLanguageSwitch: () -> Void
    let onSourceLanguageTap: () -> Void
    let onTargetLanguageTap: () -> Void
    let onTranslateClipboard: () -> Void
    let onSettingsTap: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            // Source language button
            Menu {
                ForEach(LocalizerConfiguration.SourceLanguage.allCases, id: \.self) { lang in
                    Button(action: { /* handled by onSourceLanguageTap */ }) {
                        HStack {
                            Text(flagForLanguage(lang.rawValue))
                            Text(languageName(for: lang.rawValue))
                            if lang == sourceLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                LanguageButtonView(
                    flag: flagForLanguage(sourceLanguage.rawValue),
                    name: shortLanguageName(for: sourceLanguage.rawValue)
                )
            }
            .onTapGesture { onSourceLanguageTap() }

            // Switch languages button
            Button(action: onLanguageSwitch) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.blue)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color.blue.opacity(0.15))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Switch languages")

            // Target language button
            Menu {
                ForEach(LocalizerConfiguration.TargetLanguage.allCases, id: \.self) { lang in
                    Button(action: { /* handled by onTargetLanguageTap */ }) {
                        HStack {
                            Text(flagForLanguage(lang.rawValue))
                            Text(languageName(for: lang.rawValue))
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                LanguageButtonView(
                    flag: flagForLanguage(targetLanguage.rawValue),
                    name: shortLanguageName(for: targetLanguage.rawValue)
                )
            }
            .onTapGesture { onTargetLanguageTap() }

            Spacer()

            // Translate clipboard button
            Button(action: onTranslateClipboard) {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.purple)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color.purple.opacity(0.15))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Translate clipboard content")

            // Settings button
            Button(action: onSettingsTap) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(Color.secondary.opacity(0.15))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Keyboard settings")
        }
    }
}

// MARK: - Language Button View

struct LanguageButtonView: View {
    let flag: String
    let name: String

    var body: some View {
        HStack(spacing: 4) {
            Text(flag)
                .font(.system(size: 16))
            Text(name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color(.systemGray5))
        )
    }
}

// MARK: - Language Picker View

struct LanguagePickerView: View {
    let title: String
    let selectedLanguage: any LanguageOption
    let onSelect: (any LanguageOption) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(allLanguages, id: \.id) { lang in
                    Button(action: {
                        onSelect(lang)
                        dismiss()
                    }) {
                        HStack {
                            Text(lang.flag)
                            Text(lang.name)
                            Spacer()
                            if lang.id == selectedLanguage.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var allLanguages: [LanguageDisplay] {
        if selectedLanguage is LocalizerConfiguration.SourceLanguage {
            return LocalizerConfiguration.SourceLanguage.allCases.map { lang in
                LanguageDisplay(id: lang.rawValue, flag: flagForLanguage(lang.rawValue), name: languageName(for: lang.rawValue))
            }
        } else {
            return LocalizerConfiguration.TargetLanguage.allCases.map { lang in
                LanguageDisplay(id: lang.rawValue, flag: flagForLanguage(lang.rawValue), name: languageName(for: lang.rawValue))
            }
        }
    }
}

protocol LanguageOption {
    var id: String { get }
    var rawValue: String { get }
}

extension LocalizerConfiguration.SourceLanguage: LanguageOption {
    var id: String { rawValue }
}

extension LocalizerConfiguration.TargetLanguage: LanguageOption {
    var id: String { rawValue }
}

struct LanguageDisplay: Identifiable {
    let id: String
    let flag: String
    let name: String
}

// MARK: - Language Helpers

func flagForLanguage(_ code: String) -> String {
    let base: UInt32 = 127397
    var flag = ""
    for scalar in code.uppercased().unicodeScalars {
        if let scalar = UnicodeScalar(base + scalar.value) {
            flag.append(String(scalar))
        }
    }
    return flag
}

func languageName(for code: String) -> String {
    let locale = Locale(identifier: code)
    return locale.localizedString(forLanguageCode: code)?.capitalized ?? code.uppercased()
}

func shortLanguageName(for code: String) -> String {
    let names: [String: String] = [
        "auto": "Auto",
        "en": "EN",
        "ru": "RU",
        "es": "ES",
        "fr": "FR",
        "de": "DE",
        "zh": "ZH",
        "ja": "JA",
        "ko": "KO"
    ]
    return names[code] ?? code.uppercased()
}

// MARK: - Preview

#Preview("Collapsed") {
    TranslationToolbarView(
        translation: TranslationResult(
            originalText: "Hello world",
            translatedText: "Привет мир",
            sourceLanguage: "en",
            targetLanguage: "ru"
        ),
        isExpanded: false,
        sourceLanguage: .english,
        targetLanguage: .russian,
        onExpandToggle: {},
        onCopyTranslation: {},
        onReplaceText: {},
        onLanguageSwitch: {},
        onSourceLanguageChange: { _ in },
        onTargetLanguageChange: { _ in },
        onTranslateClipboard: {}
    )
    .frame(height: 100)
    .background(Color(.systemGroupedBackground))
}

#Preview("Expanded") {
    TranslationToolbarView(
        translation: TranslationResult(
            originalText: "Hello world, this is a longer text to test the expanded view",
            translatedText: "Привет мир, это более длинный текст для тестирования развернутого вида",
            sourceLanguage: "en",
            targetLanguage: "ru"
        ),
        isExpanded: true,
        sourceLanguage: .english,
        targetLanguage: .russian,
        onExpandToggle: {},
        onCopyTranslation: {},
        onReplaceText: {},
        onLanguageSwitch: {},
        onSourceLanguageChange: { _ in },
        onTargetLanguageChange: { _ in },
        onTranslateClipboard: {}
    )
    .frame(height: 300)
    .background(Color(.systemGroupedBackground))
}