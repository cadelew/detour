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

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "map"
        case .shop: return "bag"
        case .crew: return "person.2"
        case .memories: return "photo.stack"
        }
    }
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

    var body: some View {
        TabView(selection: $tab) {
            tabRoot(Theme.lavender) { TodayView() }
                .tag(DetourTab.home)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.sky) { ExploreView() }
                .tag(DetourTab.explore)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.sun) { ShopView() }
                .tag(DetourTab.shop)
                .toolbar(.hidden, for: .tabBar)

            CrewView()
                .environment(\.wall, Theme.peach)
                .tag(DetourTab.crew)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.lavender) { MemoriesView() }
                .tag(DetourTab.memories)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(Theme.plum)
        .environment(\.openTab, OpenTabAction { tab = $0 })
        .environment(\.tabBarHeight, hidesTabBar ? 0 : tabBarHeight)
        .overlay(alignment: .bottom) {
            if !hidesTabBar {
                DetourTabBar(selection: $tab)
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
    private func tabRoot<Content: View>(_ wall: Color, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .toolbar(.hidden, for: .navigationBar)
        }
        .environment(\.wall, wall)
    }
}

struct DetourTabBar: View {
    @Binding var selection: DetourTab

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
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 56, height: 30)
                            .background(selection == tab ? Theme.lime : Color.clear)
                            .clipShape(Capsule())
                        Text(tab.title)
                            .font(Theme.body(.caption2).weight(.bold))
                    }
                    .foregroundStyle(selection == tab ? Theme.plum : Theme.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: Theme.target)
                }
                .buttonStyle(SquishButtonStyle())
                .accessibilityIdentifier("tab-\(tab.rawValue)")
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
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
