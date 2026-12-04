import SwiftUI
import SwiftData
import RussianLocalizerCore

/// View for browsing translation history
public struct TranslationHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TranslationRecord.timestamp, order: .reverse) private var records: [TranslationRecord]
    @State private var searchText = ""
    @State private var selectedRecord: TranslationRecord?

    public init() {}

    public var body: some View {
        NavigationStack {
            Group {
                if filteredRecords.isEmpty {
                    ContentUnavailableView(
                        "История пуста",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Переведенные тексты будут появляться здесь")
                    )
                } else {
                    List {
                        ForEach(filteredRecords) { record in
                            TranslationHistoryRow(record: record)
                                .contentShape(Rectangle())
                                .onTapGesture { selectedRecord = record }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        deleteRecord(record)
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                    .searchable(text: $searchText, prompt: "Поиск в истории")
                }
            }
            .navigationTitle("История переводов")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if !records.isEmpty {
                        Menu {
                            Button(role: .destructive) {
                                clearAllHistory()
                            } label: {
                                Label("Очистить всю историю", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
            .sheet(item: $selectedRecord) { record in
                TranslationDetailView(record: record)
            }
        }
    }

    private var filteredRecords: [TranslationRecord] {
        if searchText.isEmpty {
            return records
        }
        return records.filter { record in
            record.originalText.localizedCaseInsensitiveContains(searchText) ||
            record.translatedText.localizedCaseInsensitiveContains(searchText) ||
            record.sourceApp?.localizedCaseInsensitiveContains(searchText) == true
        }
    }

    private func deleteRecord(_ record: TranslationRecord) {
        withAnimation {
            modelContext.delete(record)
        }
    }

    private func clearAllHistory() {
        withAnimation {
            for record in records {
                modelContext.delete(record)
            }
        }
    }
}

/// Individual history row
private struct TranslationHistoryRow: View {
    let record: TranslationRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(record.sourceApp ?? "Неизвестное приложение")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(record.timestamp, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Text(record.originalText)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(2)

            if record.originalText != record.translatedText {
                Text(record.translatedText)
                    .font(.body)
                    .foregroundStyle(.blue)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Detail view for a translation record
private struct TranslationDetailView: View {
    let record: TranslationRecord
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Metadata
                    VStack(alignment: .leading, spacing: 8) {
                        Label(record.sourceApp ?? "Неизвестно", systemImage: "app.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)

                        Label(record.timestamp.formatted(date: .complete, time: .complete), systemImage: "clock")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))

                    Divider()

                    // Original text
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Оригинал", systemImage: "text.quote")
                            .font(.headline)
                            .foregroundStyle(.secondary)

                        Text(record.originalText)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }

                    Divider()

                    // Translation
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Перевод", systemImage: "text.bubble.fill")
                            .font(.headline)
                            .foregroundStyle(.blue)

                        Text(record.translatedText)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
                .padding()
            }
            .navigationTitle("Детали перевода")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}