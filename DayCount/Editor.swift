import SwiftUI

struct EditorRoute: Identifiable {
    let id = UUID()
    let event: Event?
}

@MainActor
struct EventEditor: View {
    @ObservedObject var model: DayModel
    @ObservedObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var title: String
    @State private var kind: EventKind
    @State private var together: Bool
    @State private var day: CivilDay?
    @State private var month: CivilDay
    @State private var jumping = false
    @State private var paywall = false
    @State private var jumpDate: Date
    let event: Event?

    init(model: DayModel, purchases: Purchases, event: Event?) {
        self.model = model
        self.purchases = purchases
        self.event = event
        let initial = event?.day ?? model.today
        _title = State(initialValue: event?.title ?? "")
        _kind = State(initialValue: event?.kind ?? .countdown)
        _together = State(initialValue: event?.together == true)
        _day = State(initialValue: event?.day)
        _month = State(initialValue: CivilDay(initial.year, initial.month, 1))
        _jumpDate = State(initialValue: initial.date(in: model.calendar, hour: 12) ?? model.now)
    }

    private var canSave: Bool {
        guard let day else { return false }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return DateCard(title: trimmed, kind: kind, day: day).isValid && !model.saving
            && (kind == .countdown || day <= model.today || (event?.kind == .elapsed && event?.day == day))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField(L.t("editor.name"), text: $title)
                        .font(.title3.weight(.semibold)).textFieldStyle(.roundedBorder)
                        .focused($nameFocused).submitLabel(.done)
                        .onSubmit { nameFocused = false }
                        .accessibilityIdentifier("editor.name")
                    if event == nil { holidayPresets }
                    HStack(spacing: 5) {
                        ForEach(EventKind.allCases) { option in
                            Button {
                                kind = option
                                if option == .countdown { together = false }
                                if option == .elapsed, let day, day > model.today, event?.kind != .elapsed {
                                    self.day = nil
                                }
                            } label: {
                                Text(option.label)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .foregroundStyle(kind == option ? Color.white : Palette.muted)
                                    .background(kind == option ? Palette.blue : Palette.pale, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(kind == option ? .isSelected : [])
                            .accessibilityIdentifier("editor.kind." + option.rawValue)
                        }
                    }
                    if kind == .elapsed {
                        Toggle(isOn: $together) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L.t("together.toggle")).font(.subheadline.weight(.semibold))
                                Text(L.t("together.hint")).font(.caption).foregroundStyle(Palette.muted)
                            }
                        }
                        .tint(Palette.blue).accessibilityIdentifier("editor.together")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L.t(kind == .elapsed ? "editor.start" : "editor.date")).font(.headline)
                        Text(day?.formatted(.plain) ?? L.t("editor.choose")).font(.subheadline)
                            .foregroundStyle(Palette.muted).accessibilityIdentifier("editor.selected")
                    }
                    calendarGrid
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Palette.paper)
            .navigationTitle(L.t(event == nil ? "home.create" : "event.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.t("common.cancel")) { dismiss() }.accessibilityIdentifier("editor.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("common.save")) {
                        guard let day else { return }
                        if event == nil && !model.canAddEvents() {
                            nameFocused = false
                            paywall = true
                            return
                        }
                        Task {
                            if await model.save(title: title, kind: kind, day: day, replacing: event?.id, together: together) { dismiss() }
                        }
                    }
                    .disabled(!canSave).accessibilityIdentifier("editor.save")
                }
            }
            .task {
                guard event == nil else { return }
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { nameFocused = true }
            }
            .sheet(isPresented: $paywall) { PaywallView(purchases: purchases, now: model.currentTime) }
            .sheet(isPresented: $jumping) {
                NavigationStack {
                    DatePicker(L.t("editor.jump"), selection: $jumpDate, displayedComponents: .date)
                        .datePickerStyle(.wheel).labelsHidden().padding()
                        .navigationTitle(L.t("editor.jump")).navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(L.t("common.cancel")) { jumping = false }.accessibilityIdentifier("editor.jump-cancel")
                            }
                            ToolbarItem(placement: .confirmationAction) {
                                Button(L.t("common.done")) {
                                    let day = CivilDay(jumpDate, in: model.calendar)
                                    month = CivilDay(day.year, day.month, 1)
                                    jumping = false
                                }.accessibilityIdentifier("editor.jump-done")
                            }
                        }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private var calendarGrid: some View {
        let calendar = model.calendar
        let first = month.date(in: calendar, hour: 12) ?? model.now
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let count = month.daysInMonth
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return VStack(spacing: 7) {
            HStack {
                monthArrow(-1)
                Spacer()
                Button(month.formatted(.month)) {
                    nameFocused = false
                    jumpDate = first
                    jumping = true
                }
                .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                .accessibilityIdentifier("editor.jump")
                Spacer()
                monthArrow(1)
            }
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach((0..<7).map { "w\($0)" }, id: \.self) { key in
                    Text(weekdays[(calendar.firstWeekday - 1 + Int(key.dropFirst())!) % 7])
                        .font(.caption).foregroundStyle(Palette.muted).accessibilityHidden(true)
                }
                ForEach((0..<offset).map { "b\($0)" }, id: \.self) { _ in Color.clear.frame(height: 44).accessibilityHidden(true) }
                ForEach(1...count, id: \.self) { number in
                    let candidate = CivilDay(month.year, month.month, number)
                    Button {
                        day = candidate
                        nameFocused = false
                    } label: {
                        Text(number.formatted()).font(.subheadline.weight(day == candidate ? .bold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(day == candidate ? Palette.blue : .clear, in: Circle())
                            .foregroundStyle(day == candidate ? Color.white : Palette.ink)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(kind == .elapsed && candidate > model.today && candidate != day)
                    .opacity(kind == .elapsed && candidate > model.today && candidate != day ? 0.35 : 1)
                    .accessibilityLabel(candidate.formatted(.full))
                    .accessibilityAddTraits(day == candidate ? .isSelected : [])
                    .accessibilityIdentifier("day." + String(candidate.ordinal))
                }
            }
        }
    }

    private var holidayPresets: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { title = L.t("together.defaultTitle") }
                    kind = .elapsed
                    together = true
                    if let chosen = day, chosen > model.today { day = nil }
                    nameFocused = false
                } label: {
                    Label(L.t("together.preset"), systemImage: "heart.fill")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .foregroundStyle(Palette.blue)
                        .background(Palette.pale, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("editor.together.preset")
                ForEach(Holiday.presets()) { holiday in
                    Button {
                        let next = holiday.next(onOrAfter: model.today)
                        title = holiday.title()
                        kind = .countdown
                        together = false
                        day = next
                        month = CivilDay(next.year, next.month, 1)
                        nameFocused = false
                    } label: {
                        Text(holiday.title())
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            .foregroundStyle(Palette.blue)
                            .background(Palette.pale, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("editor.holiday." + holiday.rawValue)
                }
            }
        }
        .accessibilityLabel(L.t("holiday.section"))
    }

    private func monthArrow(_ amount: Int) -> some View {
        Button {
            nameFocused = false
            let index = (month.year - 1) * 12 + month.month - 1 + amount
            guard (0..<(9999 * 12)).contains(index) else { return }
            month = CivilDay(index / 12 + 1, index % 12 + 1, 1)
        } label: {
            Image(systemName: amount < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(L.t(amount < 0 ? "editor.previous" : "editor.next"))
        .accessibilityIdentifier(amount < 0 ? "editor.previous" : "editor.next")
    }
}
