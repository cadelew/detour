import SwiftUI

enum DetourTab: String, CaseIterable, Identifiable {
    case home
    case explore
    case shop
    case crew
    case memories

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .explore: return "Quests"
        case .shop: return "Shop"
        case .crew: return "Friends"
        case .memories: return "Memories"
        }
    }

    /// The outline. The chosen tab shows `filledSymbol`.
    var symbol: String {
        switch self {
        case .home: return "house"
        case .explore: return "map"
        case .shop: return "bag"
        case .crew: return "person.2"
        case .memories: return "photo.stack"
        }
    }

    var filledSymbol: String { symbol + ".fill" }
}

/// Lets a full-screen page, like the den, put the app's tab bar away while it is open.
struct HidesDetourTabBar: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

struct MainTabView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: DetourTab = .home
    @State private var hidesTabBar = false
    @State private var tabBarHeight: CGFloat = 0
    /// What is pushed on each tab, so tapping the tab again can go back to the top. Friends keeps its own.
    @State private var paths: [DetourTab: NavigationPath] = [:]

    var body: some View {
        TabView(selection: $tab) {
            tabRoot(.home, Theme.lavender) { TodayView() }
                .tag(DetourTab.home)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(.explore, Theme.sky) { ExploreView() }
                .tag(DetourTab.explore)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(.shop, Theme.sun) { ShopView() }
                .tag(DetourTab.shop)
                .toolbar(.hidden, for: .tabBar)

            CrewView()
                .environment(\.wall, Theme.peach)
                .tag(DetourTab.crew)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(.memories, Theme.lavender) { MemoriesView() }
                .tag(DetourTab.memories)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(Theme.plum)
        .environment(\.openTab, OpenTabAction { tab = $0 })
        .environment(\.tabBarHeight, hidesTabBar ? 0 : tabBarHeight)
        .overlay(alignment: .bottom) {
            if !hidesTabBar {
                DetourTabBar(selection: $tab) { paths[$0] = nil }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabBarHeight = $0 }
            }
        }
        .onPreferenceChange(HidesDetourTabBar.self) { hidesTabBar = $0 }
        .environment(app.calendarAvailability)
        .task(id: "\(app.userId)-\(app.revision)") { await refreshStats() }
        // Initial covers signing in; later changes are a purchase, restore or expiry.
        .onChange(of: BillingSession.shared.proClaim, initial: true) {
            Task { await app.syncPro() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await app.syncPro(foreground: true) }
            // A new day may have started while the app was away.
            Task { await refreshStats() }
        }
    }

    private func refreshStats() async {
        await app.stats.refresh(app.api)
        guard let streak = app.stats.streak else { return }
        await StreakReminder.shared.sync(doneToday: streak.doneToday, alienName: app.companion?.displayName ?? "Your alien")
    }

    /// Tab screens draw their own titles, so their navigation bar stays out of the way.
    private func tabRoot<Content: View>(_ tab: DetourTab, _ wall: Color, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: Binding(get: { paths[tab] ?? NavigationPath() }, set: { paths[tab] = $0 })) {
            content()
                .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.wall, wall)
        .environment(\.leaveToTabStart) { paths[tab] = NavigationPath() }
    }
}

extension EnvironmentValues {
    /// Closes every screen pushed in this tab, in one step.
    @Entry var leaveToTabStart: () -> Void = {}
}

struct DetourTabBar: View {
    @Binding var selection: DetourTab
    /// The current tab was tapped again.
    var onReselect: (DetourTab) -> Void = { _ in }
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The window's home-indicator area; zero on phones with a home button.
    private static var safeBottom: CGFloat {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return scene?.windows.first?.safeAreaInsets.bottom ?? 0
    }
    private static var bottomInset: CGFloat { safeBottom > 0 ? 18 : 6 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DetourTab.allCases) { tab in
                Button {
                    if selection == tab {
                        Haptics.press()
                        onReselect(tab)
                    } else {
                        Haptics.tick()
                        selection = tab
                    }
                } label: {
                    TabItem(tab: tab, selected: selection == tab, pill: pill)
                }
                .buttonStyle(TabItemStyle())
                .accessibilityIdentifier("tab-\(tab.rawValue)")
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
                .accessibilityShowsLargeContentViewer {
                    Label(tab.title, systemImage: tab.filledSymbol)
                }
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: selection)
        // Five labels share one row; larger text sizes get the large content viewer instead.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, Self.bottomInset)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                .fill(.white)
        }
        .padding(.bottom, -Self.safeBottom)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab bar")
    }
}

private struct TabItem: View {
    var tab: DetourTab
    var selected: Bool
    var pill: Namespace.ID
    @State private var bounces = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: selected ? tab.filledSymbol : tab.symbol)
                .font(.system(size: 18, weight: .semibold))
                .symbolEffect(.bounce, value: bounces)
                .frame(width: 56, height: 30)
                .background {
                    if selected {
                        Capsule()
                            .fill(Theme.lime)
                            .matchedGeometryEffect(id: "pill", in: pill)
                    }
                }
            Text(tab.title)
                .font(Theme.body(.caption2).weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(selected ? Theme.plum : Theme.inkSoft)
        .frame(maxWidth: .infinity, minHeight: Theme.target)
        .contentShape(Rectangle())
        .onChange(of: selected) { _, selected in
            if selected && !reduceMotion { bounces += 1 }
        }
    }
}

/// Squishes without its own vibration: the bar ticks when the tab changes.
private struct TabItemStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(Squish(pressed: configuration.isPressed, feel: {}))
    }
}
