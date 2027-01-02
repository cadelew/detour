import SwiftUI

struct CrewView: View {
    @Environment(AppModel.self) private var app
    @State private var path: [CrewRoute] = []

    var body: some View {
        // Ships open their den from code, so this tab keeps its own path.
        NavigationStack(path: $path) {
            CrewDirectoryView(path: $path)
                .toolbar(.hidden, for: .navigationBar)
                .id(app.userId)
                .onChange(of: app.userId) { _, _ in
                    path.removeAll()
                }
                .navigationDestination(for: CrewRoute.self) { route in
                    switch route {
                    case .hub(let id):
                        CrewHubView(crewId: id) {
                            path.removeAll()
                        }
                    case .den(let id):
                        DenView(crewId: id) {
                            path.removeAll()
                        }
                    case .plan(let crewId, let planId):
                        CrewPlanDetailView(crewId: crewId, planId: planId)
                    case .availability(let crewId):
                        CrewAvailabilityView(crewId: crewId)
                    case .compose(let crewId):
                        CrewPlanComposerView(crewId: crewId)
                    }
                }
        }
        .accessibilityIdentifier("crew-root")
    }
}
