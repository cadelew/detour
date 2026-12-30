import SwiftUI

struct CrewSafetySheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let member: Member
    var onBlocked: () -> Void

    @State private var reason = ""
    @State private var reported = false
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var confirmBlock = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    CrewTitle(text: member.handle, size: .title)
                    CrewMutedText(text: "Report first if you want a record of what happened. Blocking changes who can share a crew with you.")
                    reportCard
                    blockCard
                    if let errorMessage {
                        CrewBanner(text: errorMessage)
                    }
                }
                .padding(CrewChrome.margin)
            }
            .crewScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .confirmationDialog("Block \(member.handle)?", isPresented: $confirmBlock, titleVisibility: .visible) {
                Button("Block and leave shared crews", role: .destructive) {
                    Task { await block() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You will leave every crew you share, unless you host — then they are removed from your crew. Their votes, RSVPs, and availability in those crews are cleared. They cannot rejoin while the block stands.")
            }
        }
    }

    private var reportCard: some View {
        CrewCard {
            Text("Report")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Theme.forest)
            CrewMutedText(text: "Saves your reason for this account. This local build does not claim a person has reviewed it.")
            CrewField(title: "Reason", text: $reason, prompt: "What happened?", axis: .vertical)
            CrewPrimaryButton(
                title: isWorking ? "Sending…" : reported ? "Report saved" : "Send report",
                enabled: CrewLogic.validatedReportReason(reason) != nil && !isWorking && !reported
            ) {
                Task { await report() }
            }
        }
    }

    private var blockCard: some View {
        CrewCard {
            Text("Block")
                .font(.system(.headline, design: .serif))
                .foregroundStyle(Theme.forest)
            CrewMutedText(text: "Blocking is immediate. Consider sending a report first so the reason is stored.")
            if !reported {
                CrewSecondaryButton(title: "Report before blocking") {
                    errorMessage = CrewLogic.validatedReportReason(reason) == nil
                        ? "Add a report reason first, or block without reporting."
                        : nil
                    if CrewLogic.validatedReportReason(reason) != nil {
                        Task { await report() }
                    }
                }
            }
            CrewSecondaryButton(title: "Block \(member.handle)", role: .destructive, enabled: !isWorking) {
                confirmBlock = true
            }
        }
    }

    @MainActor
    private func report() async {
        guard let valid = CrewLogic.validatedReportReason(reason) else { return }
        isWorking = true
        errorMessage = nil
        do {
            _ = try await CrewAPI.report(api: app.api, userId: member.id, reason: valid)
            reported = true
            isWorking = false
        } catch {
            isWorking = false
            errorMessage = CrewFailure.from(error).message
        }
    }

    @MainActor
    private func block() async {
        isWorking = true
        errorMessage = nil
        do {
            _ = try await CrewAPI.block(api: app.api, userId: member.id)
            isWorking = false
            app.invalidate()
            dismiss()
            onBlocked()
        } catch {
            isWorking = false
            errorMessage = CrewFailure.from(error).message
        }
    }
}
