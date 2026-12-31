import SwiftUI

@main
struct DetourApp: App {
    @State private var model = AppModel()

    init() { Theme.styleNavigationTitles() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.plum)
                .modifier(StatusBarInk())
        }
    }
}
