import SwiftUI
import StoreKit

@MainActor
struct PaywallView: View {
    @ObservedObject var purchases: Purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicType
    let now: Date
    var firstOpen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    hero
                    features
                    comparison
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.paper.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { purchaseActions }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.t(firstOpen ? "purchase.continue-free" : "common.done")) { dismiss() }
                        .fontWeight(firstOpen ? .semibold : .regular)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("paywall.done")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .task {
                purchases.message = nil
                await purchases.loadProProduct()
            }
        }
    }

    private var hero: some View {
        Group {
            if dynamicType.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 12) {
                    PremiumCalendarArt()
                    heroCopy
                }
            } else {
                HStack(spacing: 12) {
                    heroCopy
                    Spacer(minLength: 0)
                    PremiumCalendarArt()
                        .fixedSize()
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white)
        .background(Palette.heroGradient, in: RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }

    private var heroCopy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("purchase.title")).font(.title2.bold())
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier("paywall.title")
            Text(summary).font(.subheadline).foregroundStyle(.white.opacity(0.94))
                .accessibilityIdentifier("paywall.status")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 0) {
            feature("purchase.feature.dates", symbol: "calendar.badge.plus", tint: Palette.accent)
            feature("purchase.feature.pins", symbol: "pin.fill", tint: Palette.coral)
            feature("purchase.feature.reminders", symbol: "bell.badge", tint: Palette.gold)
            feature("purchase.feature.widgets", symbol: "square.grid.2x2", tint: Palette.mint)
            feature("purchase.feature.lockscreen", symbol: "lock.rectangle", tint: Palette.accent)
            feature("purchase.feature.themes", symbol: "paintpalette.fill", tint: Palette.coral)
            feature("purchase.feature.export", symbol: "square.and.arrow.up.on.square", tint: Palette.mint)
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    private func feature(_ key: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            PremiumIconTile(symbol: symbol, tint: tint)
            Text(L.t(key)).font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 0) {
            comparisonRow("purchase.compare.title", free: "purchase.compare.free", pro: "purchase.compare.pro", header: true)
            comparisonRow("purchase.compare.dates", free: (purchases.entitlement?.eventLimit ?? Entitlement.legacyFreeEventLimit) == 1 ? "purchase.compare.one" : "purchase.compare.five", pro: "purchase.compare.unlimited")
            comparisonRow("purchase.compare.pins", free: "purchase.compare.one", pro: "purchase.compare.three")
            comparisonRow("purchase.compare.reminders", free: "purchase.compare.same-day", pro: "purchase.compare.early")
            comparisonRow("purchase.compare.widgets", free: "purchase.compare.small", pro: "purchase.compare.all-widgets")
            comparisonRow("theme.title", free: "theme.classic", pro: "purchase.compare.all-themes")
            comparisonRow("purchase.compare.sharing", free: "purchase.compare.single", pro: "purchase.compare.batch")
        }
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    private func comparisonRow(_ title: String, free: String, pro: String, header: Bool = false) -> some View {
        VStack(spacing: 0) {
            if !header { Divider().accessibilityHidden(true) }
            HStack(spacing: 6) {
                Text(L.t(title)).fontWeight(.semibold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.t(free)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity)
                Text(L.t(pro)).fontWeight(.semibold).foregroundStyle(Palette.accent)
                    .padding(.horizontal, 3).padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(Palette.pale, in: RoundedRectangle(cornerRadius: 8))
            }
            .font(header ? .subheadline.weight(.semibold) : .footnote)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(header ? .isHeader : [])
    }

    private var purchaseActions: some View {
        VStack(spacing: 3) {
            if purchases.entitlement?.purchasedPro != true {
                if let pro = purchases.proProduct {
                    buyButton(price: pro.displayPrice) { Task { await purchases.purchasePro() } }
                } else if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                    buyButton(price: L.t("purchase.demo-price")) { }
                } else {
                    Button {
                        Task { await purchases.loadProProduct() }
                    } label: {
                        Label(L.t("purchase.load"), systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("paywall.load")
                    .disabled(purchases.busy)
                }
            }
            Text(L.t("purchase.terms")).font(.footnote).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
            Button {
                Task { await purchases.restore() }
            } label: {
                Text(L.t("purchase.restore")).font(.footnote.weight(.semibold))
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("paywall.restore").disabled(purchases.busy)
            if let message = purchases.message {
                Text(message).font(.footnote).multilineTextAlignment(.center)
                    .accessibilityIdentifier("paywall.message")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .background { Palette.surface.shadow(color: .black.opacity(0.08), radius: 10, y: -3) }
    }

    private func buyButton(price: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(L.f("purchase.buy-price", price))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.open.fill")
            }
        }
        .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("paywall.buy").disabled(purchases.busy)
    }

    private var summary: String {
        guard let entitlement = purchases.entitlement else { return L.t("purchase.checking") }
        if entitlement.purchasedPro { return L.t("purchase.owned") }
        let days = entitlement.remainingDays(at: now)
        if days > 0 { return L.f(days == 1 ? "purchase.remaining-one" : "purchase.remaining", days) }
        return L.t("purchase.free")
    }
}

extension View {
    func premiumSamplePrompt(_ action: Binding<(() -> Void)?>) -> some View {
        alert(L.t("purchase.sample"), isPresented: Binding(
            get: { action.wrappedValue != nil },
            set: { if !$0 { action.wrappedValue = nil } }
        ), presenting: action.wrappedValue) { perform in
            Button(L.t("common.cancel"), role: .cancel) { }
            Button(L.t("purchase.sample-action"), action: perform)
                .accessibilityIdentifier("premium.sample.confirm")
        }
    }
}

@MainActor
func requestPremium(_ access: PremiumAccess, prompt: Binding<(() -> Void)?>,
                    unlock: () -> Void, perform: @escaping () -> Void) {
    switch access {
    case .unlocked: perform()
    case .sample: prompt.wrappedValue = perform
    case .locked: unlock()
    }
}

private struct PremiumCalendarArt: View {
    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.11)).frame(width: 85, height: 85)
            RoundedRectangle(cornerRadius: 14)
                .fill(.white.opacity(0.97)).frame(width: 54, height: 56)
                .overlay {
                    Image(systemName: "calendar")
                        .font(.system(size: 30, weight: .semibold)).foregroundStyle(Palette.blue)
                }
                .rotationEffect(.degrees(-9))
            Image(systemName: "star.fill").font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(red: 0.98, green: 0.76, blue: 0.38))
                .offset(x: 31, y: -27)
            Image(systemName: "sparkle").font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(red: 0.60, green: 0.93, blue: 0.83))
                .offset(x: -32, y: 24)
        }
        .accessibilityHidden(true)
    }
}
