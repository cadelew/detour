import SwiftUI
import UIKit

struct CalendarControlsView: View {
    @Environment(CalendarAvailability.self) private var calendar
    @State private var showExplanation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                statusCopy
                Spacer(minLength: 8)
                actionButton
            }
            if let next = calendar.nextFree, calendar.isConnected {
                Text(nextGapCopy(next))
                    .font(.caption)
                    .foregroundStyle(Theme.ink.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let message = calendar.statusMessage, calendar.connectionState != .connected {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Theme.ink.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if calendar.connectionState == .denied || calendar.connectionState == .needsFullAccess {
                Button("Open iOS Settings") {
                    openSystemSettings()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.forest)
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityHint("Opens system settings so you can change calendar permission")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.ink.opacity(0.08), lineWidth: 1)
        )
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
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.forest)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Theme.ink.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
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
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.forest)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityHint("Stops using calendar free time. iOS permission stays until you change it in Settings.")
        default:
            Button(calendar.connectionState == .failed ? "Retry" : "Use calendar") {
                startConnect()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.forest)
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(Theme.lime)
            .clipShape(Capsule())
            .accessibilityHint("Explains calendar access, then asks iOS only if needed")
        }
    }

    private var title: String {
        switch calendar.connectionState {
        case .manual:
            return "Manual time"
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

    private var subtitle: String {
        switch calendar.connectionState {
        case .manual:
            return "Quest length uses your profile window."
        case .connecting:
            return "Waiting for iOS calendar access."
        case .connected:
            if calendar.freeNowMinutes == 0 {
                return "Later free time is shown separately."
            }
            return "On-device calendars, including Google synced to iOS."
        case .denied, .restricted, .needsFullAccess, .failed:
            return "Manual mode until calendar access works."
        }
    }

    private func nextGapCopy(_ interval: DateInterval) -> String {
        let formatter = DateIntervalFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return "Next free \(formatter.string(from: interval.start, to: interval.end))"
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
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .accessibilityAddTraits(.isHeader)
                Text(CalendarAvailability.explanationBody)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Continue", action: onContinue)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.lime)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button("Not now", action: onCancel)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.forest)
                    .frame(maxWidth: .infinity, minHeight: 44)
                Spacer()
            }
            .padding(16)
            .background(Theme.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: onCancel)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
