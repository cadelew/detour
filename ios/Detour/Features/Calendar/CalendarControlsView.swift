import SwiftUI
import UIKit

struct CalendarControlsView: View {
    @Environment(CalendarAvailability.self) private var calendar
    @State private var showExplanation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                ProfileIcon(symbol: "calendar", fill: Theme.sky)
                statusCopy
                Spacer(minLength: 8)
                actionButton
            }
            if let message = calendar.statusMessage, calendar.connectionState != .connected, calendar.connectionState != .manual {
                Text(message)
                    .font(Theme.body(.caption))
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if calendar.connectionState == .denied || calendar.connectionState == .needsFullAccess {
                Button("Open iOS Settings") {
                    openSystemSettings()
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityHint("Opens system settings so you can change calendar permission")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .paperCard(padding: 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("calendar-controls")
        .sheet(isPresented: $showExplanation) {
            CalendarPermissionExplanationSheet(
                onContinue: {
                    showExplanation = false
                    Task { await calendar.connect() }
                },
                onCancel: { showExplanation = false }
            )
        }
    }

    private var statusCopy: some View {
        Text(title)
            .font(Theme.body(.body).weight(.semibold))
            .foregroundStyle(Theme.ink)
    }

    @ViewBuilder
    private var actionButton: some View {
        switch calendar.connectionState {
        case .connecting:
            ProgressView()
                .frame(width: 44, height: 44)
                .accessibilityLabel("Connecting calendar")
        case .connected:
            Button("Disconnect") {
                calendar.disconnect()
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityHint("Stops using calendar free time. iOS permission stays until you change it in Settings.")
        default:
            Button {
                startConnect()
            } label: {
                Text(calendar.connectionState == .failed ? "Retry" : "Use calendar")
                    .font(Theme.body(.caption).weight(.semibold))
                    .foregroundStyle(Theme.plum)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(Theme.lime)
                    .clipShape(Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(SquishButtonStyle())
            .accessibilityHint("Explains calendar access, then asks iOS only if needed")
        }
    }

    private var title: String {
        switch calendar.connectionState {
        case .manual:
            return "Calendar"
        case .connecting:
            return "Connecting"
        case .connected:
            if calendar.freeNowMinutes == 0 {
                return "Busy now"
            }
            if let minutes = calendar.freeNowMinutes {
                return "Free \(minutes) min"
            }
            return "Calendar on"
        case .denied:
            return "Calendar denied"
        case .restricted:
            return "Calendar restricted"
        case .needsFullAccess:
            return "Full access needed"
        case .failed:
            return "Calendar unavailable"
        }
    }

    private func startConnect() {
        if calendar.needsPermissionExplanation {
            showExplanation = true
        } else {
            Task { await calendar.connect() }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

private struct CalendarPermissionExplanationSheet: View {
    var onContinue: () -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(CalendarAvailability.explanationTitle)
                    .font(Theme.title(.title2))
                    .foregroundStyle(Theme.plum)
                    .accessibilityAddTraits(.isHeader)
                Text(CalendarAvailability.explanationBody)
                    .font(Theme.body(.body))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Continue", action: onContinue)
                    .buttonStyle(PrimaryButtonStyle())
                Button(action: onCancel) {
                    Text("Not now").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                Spacer()
            }
            .padding(16)
            .background(WallView())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onCancel)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
