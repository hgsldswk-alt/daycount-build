import SwiftUI

struct CodeEntry: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var issue: String?
    let preview: ([DateCard]) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L.t("import.code-guide")).foregroundStyle(Palette.muted)
                    TextEditor(text: $text)
                        .font(.body.monospaced())
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .frame(minHeight: 150)
                        .accessibilityLabel(L.t("import.code")).accessibilityIdentifier("import.text")
                    PasteButton(payloadType: String.self) { values in
                        if let value = values.first {
                            text = value
                            showPreview()
                        }
                    }
                    .accessibilityIdentifier("import.paste")
                    if let issue {
                        Text(issue).foregroundStyle(.red).accessibilityIdentifier("import.error")
                    }
                    Button(L.t("import.preview"), action: showPreview)
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("import.preview")
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(L.t("import.code")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("common.cancel")) { dismiss() }.accessibilityIdentifier("import.cancel")
                }
            }
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-ui-testing"),
               let supplied = ProcessInfo.processInfo.environment["DAYCOUNT_IMPORT_CODE"] {
                text = supplied
            }
        }
    }

    private func showPreview() {
        do {
            let cards = try DateCardCodec.decodeCode(text)
            issue = nil
            preview(cards)
        } catch {
            issue = importError(error)
        }
    }
}

@MainActor
struct ImportPreview: View {
    @ObservedObject var model: DayModel
    @ObservedObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false
    let item: ImportItem

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let illustration = item.illustration {
                        Image(uiImage: illustration).resizable().scaledToFit().frame(maxHeight: 385)
                            .frame(maxWidth: .infinity).accessibilityLabel(L.t("event.share"))
                            .accessibilityIdentifier("import.artwork")
                    }
                    if item.cards.count > 1 { Text(L.f("import.count", item.cards.count)).font(.headline) }
                    ForEach(item.cards.indices, id: \.self) { index in
                        let card = item.cards[index]
                        VStack(alignment: .leading, spacing: 5) {
                            Text(card.normalizedTitle).font(.headline)
                            Text(L.f("import.card-detail", card.kind.label, card.day.formatted(.plain)))
                                .font(.subheadline).foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if index + 1 < item.cards.count { Divider() }
                    }
                    Text(L.t("import.note")).font(.footnote).foregroundStyle(Palette.muted)
                    Button(L.t("import.add")) {
                        Task {
                            switch await model.importCards(item.cards) {
                            case .done: dismiss()
                            case .needsPremium: paywall = true
                            case .failed: break
                            }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.saving).accessibilityIdentifier("import.add")
                }
                .padding(20)
            }
            .background(Palette.paper)
            .navigationTitle(L.t("import.preview")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("common.cancel")) { dismiss() }.accessibilityIdentifier("import.preview-cancel")
                }
            }
        }
        .sheet(isPresented: $paywall) { PaywallView(purchases: purchases, now: model.currentTime) }
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(L.t("widget.name")) { Text(L.t("help.widget")) }
                Section(L.t("reminder.same-day")) { Text(L.t("help.reminders")) }
                Section(L.t("import.preview")) { Text(L.t("help.import")) }
                Section(L.t("help.privacy-title")) { Text(L.t("help.privacy")) }
            }
            .navigationTitle(L.t("home.help")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("common.done")) { dismiss() }.accessibilityIdentifier("help.done")
                }
            }
        }
    }
}

