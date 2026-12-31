import SwiftUI

enum DetourTab: String, CaseIterable, Identifiable {
    case home
    case explore
    case crew
    case memories

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .explore: return "Explore"
        case .crew: return "Crew"
        case .memories: return "Memories"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .explore: return "magnifyingglass"
        case .crew: return "person.3"
        case .memories: return "book.closed"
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
    @State private var tab: DetourTab = .home
    @State private var showSettings = false
    @State private var hidesTabBar = false
    @State private var tabBarHeight: CGFloat = 0

    var body: some View {
        TabView(selection: $tab) {
            tabRoot(Theme.sage) { TodayView() }
                .tag(DetourTab.home)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.sky) { ExploreView() }
                .tag(DetourTab.explore)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.peach) { CrewView() }
                .tag(DetourTab.crew)
                .toolbar(.hidden, for: .tabBar)

            tabRoot(Theme.lavender) { MemoriesView() }
                .tag(DetourTab.memories)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(Theme.plum)
        .environment(\.tabBarHeight, hidesTabBar ? 0 : tabBarHeight)
        .overlay(alignment: .bottom) {
            if !hidesTabBar {
                DetourTabBar(selection: $tab)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabBarHeight = $0 }
            }
        }
        .onPreferenceChange(HidesDetourTabBar.self) { hidesTabBar = $0 }
        .environment(app.calendarAvailability)
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
                .environment(\.wall, Theme.sky)
                .environment(app)
                .environment(app.calendarAvailability)
        }
    }

    private func tabRoot<Content: View>(_ wall: Color, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        HostAvatarButton(initials: initials) {
                            showSettings = true
                        }
                    }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        .environment(\.wall, wall)
    }

    private var initials: String {
        let handle = app.profile.handle
        let letters = handle.prefix(2).uppercased()
        return letters.isEmpty ? "ME" : String(letters)
    }
}

struct DetourTabBar: View {
    @Binding var selection: DetourTab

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
        .padding(.bottom, 6)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                .fill(.white)
                .ignoresSafeArea(edges: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab bar")
    }
}
