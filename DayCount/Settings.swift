import SwiftUI
import WidgetKit

@MainActor
struct SettingsView: View {
    @ObservedObject var model: DayModel
    @ObservedObject var purchases: Purchases
    @Binding var requestedWidget: WidgetOption?
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false
    @State private var widgetOption: WidgetOption?
    @State private var widgetSample: WidgetOption?
    @State private var sampleAction: (() -> Void)?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if !Launch.isFree { premiumCard }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L.t("settings.widgets")).font(.headline).accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(WidgetOption.allCases) { option in
                                Button {
                                    openWidgetOption(option)
                                } label: {
                                    HStack(spacing: 12) {
                                        PremiumIconTile(symbol: option.symbol, tint: option.tint)
                                        ControlLabel(title: option.title, value: option == .style ? model.widgetStyle.title : nil)
                                    }
                                }
                                .buttonStyle(.plain)
                                .disabled(model.saving)
                                .accessibilityValue(option == .style ? model.widgetStyle.title : "")
                                .accessibilityIdentifier("settings.widget." + option.rawValue)
                                if option != .lockscreen { Divider() }
                            }
                        }
                        .padding(.horizontal, 14)
                        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
                    }
                }
                .padding(20)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(L.t("settings.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("common.done")) { dismiss() }.accessibilityIdentifier("settings.done")
                }
            }
            .navigationDestination(item: $widgetOption) { option in
                widgetOptions(option)
            }
        }
        .onChange(of: requestedWidget, initial: true) { _, option in
            guard let option else { return }
            requestedWidget = nil
            openWidgetOption(option)
        }
        .sheet(isPresented: $paywall) { PaywallView(purchases: purchases, now: model.currentTime) }
        .premiumSamplePrompt($sampleAction)
    }

    private func openWidgetOption(_ option: WidgetOption) {
        if option == .style || model.premiumAccess(option.feature) == .unlocked {
            widgetSample = nil
            widgetOption = option
            return
        }
        requestPremium(model.premiumAccess(option.feature), prompt: $sampleAction, unlock: { paywall = true }) {
            Task {
                guard await model.usePremiumFeature(option.feature) else { return }
                widgetSample = option
                widgetOption = option
            }
        }
    }

    private var premiumCard: some View {
        let owned = purchases.entitlement?.purchasedPro == true
        return Button {
            paywall = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: owned ? "checkmark.seal.fill" : "sparkles")
                    .font(.title2.weight(.semibold)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L.t(owned ? "purchase.owned" : "purchase.title")).font(.title2.bold())
                    Text(L.t("purchase.terms")).font(.footnote).foregroundStyle(.white.opacity(0.94))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background(Palette.heroGradient, in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
        .buttonStyle(.plain).accessibilityIdentifier("settings.paywall")
    }

    private func widgetOptions(_ option: WidgetOption) -> some View {
        List {
            if option == .style {
                ForEach(DayWidgetStyle.allCases) { style in
                    Button {
                        guard style != model.widgetStyle else { return }
                        let access = style == .classic ? .unlocked : model.premiumAccess(.widgetStyle)
                        requestPremium(access, prompt: $sampleAction, unlock: { paywall = true }) {
                            Task { await model.setWidgetStyle(style) }
                        }
                    } label: {
                        AppearanceRow(title: style.title, selected: model.widgetStyle == style) {
                            Image(systemName: style.symbol).foregroundStyle(style.tint)
                                .frame(width: 40, height: 40)
                                .background(style.background, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .buttonStyle(.plain).disabled(model.saving)
                    .accessibilityIdentifier("widget.style." + style.id)
                }
            } else if widgetSample == option {
                WidgetSamples(option: option, event: model.data.widgetID.flatMap(model.event) ?? model.featured,
                              today: model.today, style: model.widgetStyle)
            } else {
                Text(option == .sizes ? L.t("widget.guide.sizes") : L.t("widget.guide.lockscreen"))
            }
        }
        .navigationTitle(option.title).navigationBarTitleDisplayMode(.inline)
    }
}

enum WidgetOption: String, CaseIterable, Identifiable, Hashable {
    case style, sizes, lockscreen

    var id: String { rawValue }
    var feature: PremiumFeature {
        switch self {
        case .style: return .widgetStyle
        case .sizes: return .widgetSizes
        case .lockscreen: return .lockScreenWidgets
        }
    }
    var title: String {
        switch self {
        case .style: return L.t("widget.styles")
        case .sizes: return L.t("widget.sizes")
        case .lockscreen: return L.t("widget.lockscreen")
        }
    }
    var symbol: String {
        switch self {
        case .style: return "paintbrush"
        case .sizes: return "square.grid.2x2"
        case .lockscreen: return "lock.rectangle"
        }
    }
    var tint: Color {
        switch self {
        case .style: return Palette.coral
        case .sizes: return Palette.mint
        case .lockscreen: return Palette.accent
        }
    }
}

private struct WidgetSamples: View {
    let option: WidgetOption
    let event: Event?
    let today: CivilDay
    let style: DayWidgetStyle

    var body: some View {
        Text(L.t("widget.sample-preview")).font(.subheadline)
            .accessibilityIdentifier("widget.sample.preview")
        if option == .sizes {
            preview(.systemMedium, width: 290, height: 135)
            preview(.systemLarge, width: 290, height: 260)
        } else {
            preview(.accessoryInline, width: 290, height: 38)
            preview(.accessoryCircular, width: 62, height: 62)
            preview(.accessoryRectangular, width: 160, height: 70)
        }
    }

    private func preview(_ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        let example = event ?? Event(title: L.t("demo.exam"), kind: .countdown, day: today.adding(days: 18) ?? today)
        let homeScreen = option == .sizes
        return WidgetFace(family: family, today: today, card: WidgetSnapshot.Card(example), style: style, locked: false)
            .padding(homeScreen ? 15 : 4)
            .frame(maxWidth: width)
            .frame(height: height)
            .background(homeScreen ? AnyShapeStyle(style.background) : AnyShapeStyle(Palette.pale),
                        in: RoundedRectangle(cornerRadius: homeScreen ? 22 : 12))
    }
}

@MainActor
struct ThemePicker: View {
    @ObservedObject var model: DayModel
    let event: Event
    @ObservedObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @State private var paywall = false
    @State private var sampleAction: (() -> Void)?

    var body: some View {
        NavigationStack {
            List(CardTheme.allCases) { theme in
                Button {
                    guard theme != model.theme(for: model.event(event.id) ?? event) else { return }
                    let access = theme == .classic ? .unlocked : model.premiumAccess(.theme)
                    requestPremium(access, prompt: $sampleAction, unlock: { paywall = true }) {
                        Task { await model.setTheme(theme, for: event.id) }
                    }
                } label: {
                    AppearanceRow(title: theme.title, selected: model.theme(for: model.event(event.id) ?? event) == theme) {
                        RoundedRectangle(cornerRadius: 12).fill(theme.color).frame(width: 40, height: 40)
                    }
                }
                .buttonStyle(.plain).disabled(model.saving)
                .accessibilityIdentifier("theme." + theme.id)
            }
            .navigationTitle(L.t("theme.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t("common.done")) { dismiss() }.accessibilityIdentifier("theme.done")
                }
            }
        }
        .sheet(isPresented: $paywall) { PaywallView(purchases: purchases, now: model.currentTime) }
        .premiumSamplePrompt($sampleAction)
    }
}

private struct AppearanceRow<Swatch: View>: View {
    let title: String
    let selected: Bool
    @ViewBuilder var swatch: () -> Swatch

    var body: some View {
        HStack(spacing: 12) {
            swatch().accessibilityHidden(true)
            Text(title).font(.body.weight(.medium))
            Spacer()
            if selected {
                Image(systemName: "checkmark").foregroundStyle(Palette.accent).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
