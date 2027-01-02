import SwiftUI

/// Four short pages: the pitch, Free beside Pro, how the trial works, then the plans.
struct PaywallView: View {
    private enum Step { case pitch, compare, timeline, plans }

    /// Only the offer after a detour starts the 24 hours. Opening from the Shop shows the deal if it is already running.
    var startsWelcomeDeal = false

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var step = Step.pitch
    @State private var offers: PaywallOffers?
    @State private var selectedID: String?
    @State private var dealEnd: Date?
    @State private var message: String?
    @State private var busy = false
    @State private var loadFailed = false

    private var plans: [PaywallPlan] { offers?.plans(welcomeActive: dealEnd != nil) ?? [] }
    private var selected: PaywallPlan? { plans.first { $0.id == selectedID } ?? plans.first }
    private var trialDays: Int? { plans.compactMap(\.trialDays).first }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .frame(width: Theme.target, height: Theme.target)
                        .background(.white, in: Circle())
                }
                .buttonStyle(SquishButtonStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("paywall-close")
                Spacer()
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, Theme.margin)

            ScrollView {
                VStack(spacing: Theme.rhythm * 2) {
                    switch step {
                    case .pitch: pitch
                    case .compare: compare
                    case .timeline: timeline
                    case .plans: planList
                    }
                }
                .padding(Theme.margin)
                .frame(maxWidth: .infinity)
            }

            footer
        }
        .background(Theme.lavender.ignoresSafeArea())
        .fontDesign(.rounded)
        .task { await load() }
    }

    // MARK: Pages

    private var pitch: some View {
        VStack(spacing: Theme.rhythm * 2) {
            let mine = app.companion?.coat ?? .original
            let others = AlienCoat.allCases.filter { $0 != mine && $0 != .original }
            HStack(alignment: .bottom, spacing: Theme.rhythm) {
                AlienView(alien: app.companion?.alien ?? .sunny, coat: others[0]).frame(width: 60)
                AlienView(alien: app.companion?.alien ?? .sunny, coat: mine).frame(width: 84)
                AlienView(alien: app.companion?.alien ?? .sunny, coat: others[1]).frame(width: 60)
            }
            .accessibilityHidden(true)

            heading("Dress up for your next detour")
            Text("Detour Pro gives your alien more to wear and more to come home to.")
                .font(Theme.body())
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                benefit("person.3.fill", "More and bigger crews", "Up to \(CrewRules.maxCrews) crews, \(CrewRules.proCrewSize) people in each.")
                benefit("tshirt.fill", "Pro coats", "Looks only members can wear.")
                benefit("lamp.floor.fill", "Furniture and den pieces", "Make home, and the crew den, yours.")
                benefit("sparkles", "A new drop every month", "Something new to collect.")
            }
            .paperCard()
        }
    }

    private var compare: some View {
        VStack(spacing: Theme.rhythm * 2) {
            heading("Free stays fun. Pro adds more.")
            comparison
                .foregroundStyle(Theme.ink)
                .paperCard()
        }
    }

    /// Side by side, until the text is too large for three columns.
    @ViewBuilder
    private var comparison: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.rhythm * 2) {
                ForEach(PaywallRow.all) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.title).font(Theme.body(.subheadline).weight(.heavy))
                        HStack(spacing: 8) {
                            Text("Free")
                            cell(row.free)
                        }
                        HStack(spacing: 8) {
                            Text("Pro")
                            cell(row.pro)
                        }
                    }
                    .font(Theme.body(.subheadline))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.spoken)
                }
            }
        } else {
            Grid(horizontalSpacing: 12, verticalSpacing: 14) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    Text("Free")
                    Text("Pro")
                }
                .font(Theme.body(.subheadline).weight(.heavy))
                .accessibilityHidden(true)
                ForEach(PaywallRow.all) { row in
                    GridRow {
                        // The title speaks for the whole row.
                        Text(row.title)
                            .font(Theme.body(.subheadline))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(row.spoken)
                        cell(row.free).accessibilityHidden(true)
                        cell(row.pro).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private var timeline: some View {
        let days = trialDays ?? 0
        return VStack(spacing: Theme.rhythm * 2) {
            heading("How your free trial works")
            VStack(alignment: .leading, spacing: Theme.rhythm * 3) {
                benefit("lock.open.fill", "Today", "All of Pro unlocks. You pay nothing.")
                if days > 2 {
                    benefit("bell.fill", "Day \(days - 2)", "We send a reminder, if you allow notifications.")
                }
                benefit("creditcard.fill", "Day \(days)", "Your plan starts and you are charged, unless you cancel at least a day before.")
            }
            .paperCard()
        }
    }

    private var planList: some View {
        VStack(spacing: Theme.rhythm * 2) {
            heading("Pick your plan")
            ForEach(plans) { plan in
                planCard(plan)
            }
            if let selected {
                Text(selected.disclosure)
                    .font(Theme.body(.footnote))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: Theme.margin) {
                Button("Restore purchases") { Task { await restore() } }
                    .disabled(busy)
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            }
            .font(Theme.body(.footnote).weight(.bold))
            .tint(Theme.plum)
            .frame(minHeight: Theme.target)
        }
    }

    // MARK: Pieces

    private var footer: some View {
        VStack(spacing: Theme.rhythm) {
            if let dealEnd { banner(until: dealEnd) }
            if let message {
                Text(message)
                    .font(Theme.body(.footnote).weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
            }
            if loadFailed {
                Button("Try again") { Task { await load() } }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                Button(primaryTitle) { advance() }
                    .buttonStyle(PrimaryButtonStyle(enabled: offers != nil && !busy))
                    .disabled(offers == nil || busy)
                    .accessibilityIdentifier("paywall-continue")
            }
            Button("Maybe later") { dismiss() }
                .font(Theme.body(.subheadline).weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(minHeight: Theme.target)
        }
        .padding(.horizontal, Theme.margin)
    }

    private var primaryTitle: String {
        guard offers != nil else { return "Loading plans…" }
        if busy { return "One moment…" }
        guard step == .plans else { return "Continue" }
        return selected?.actionTitle ?? "Continue"
    }

    private func banner(until end: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(context.date < end
                 ? "Welcome price ends in \(WelcomeDeal.countdown(to: end, from: context.date))"
                 : "The welcome price has ended")
                .font(Theme.body(.subheadline).weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(Theme.canvas)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Theme.berry, in: Capsule())
                .onChange(of: context.date >= end) { _, over in
                    if over { dealEnd = nil; selectedID = nil }
                }
        }
    }

    private func planCard(_ plan: PaywallPlan) -> some View {
        let isSelected = selected?.id == plan.id
        return Button {
            selectedID = plan.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title)
                        .font(Theme.body(.subheadline).weight(.heavy))
                    // The billed amount is the largest price on the card, as Apple requires.
                    Text(plan.billing)
                        .font(Theme.title(.title2))
                    if let perMonth = plan.perMonth {
                        Text("about \(perMonth) a month")
                            .font(Theme.body(.footnote))
                    }
                    if let days = plan.trialDays {
                        Text("\(days) days free first")
                            .font(Theme.body(.footnote))
                    }
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.ink)
            .paperCard(isSelected ? Theme.lime : .white)
        }
        .buttonStyle(SquishButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("paywall-plan-\(plan.isWelcome ? "welcome" : plan.term == .annual ? "annual" : "monthly")")
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(Theme.title(.title))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.plum)
                .frame(width: 40, height: 40)
                .background(Theme.lavender.opacity(0.5), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.body(.headline).weight(.heavy))
                Text(detail).font(Theme.body(.subheadline))
            }
            .foregroundStyle(Theme.ink)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func cell(_ value: PaywallRow.Value) -> some View {
        switch value {
        case .yes, .no:
            Image(systemName: value == .yes ? "checkmark" : "minus")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(value == .yes ? Theme.plum : Theme.inkSoft)
        case .count(let number):
            Text("\(number)")
                .font(Theme.body(.subheadline).weight(.heavy))
                .foregroundStyle(Theme.plum)
        }
    }

    // MARK: Actions

    private func load() async {
        loadFailed = false
        message = nil
        do {
            let loaded = try await PaywallStore.offers()
            guard !loaded.standard.isEmpty else { throw BillingPurchasingError.unavailable }
            if loaded.welcome != nil {
                let deal = WelcomeDeal()
                if startsWelcomeDeal { deal.start(userID: app.userId) }
                dealEnd = deal.end(userID: app.userId)
            }
            offers = loaded
        } catch {
            loadFailed = true
            message = "Plans couldn't load. Check your connection."
        }
    }

    private func advance() {
        message = nil
        switch step {
        case .pitch: step = .compare
        case .compare: step = trialDays == nil ? .plans : .timeline
        case .timeline: step = .plans
        case .plans: Task { await buy() }
        }
    }

    private func buy() async {
        guard let plan = selected, !busy else { return }
        if PaywallStore.isPreview {
            message = "Preview only. Nothing was charged."
            return
        }
        // Checked again at the moment of purchase, so an expired deal can't be bought from an open screen.
        if plan.isWelcome, WelcomeDeal().end(userID: app.userId) == nil {
            dealEnd = nil
            selectedID = nil
            message = "The welcome price has ended."
            return
        }
        busy = true
        defer { busy = false }
        do {
            _ = try await BillingSession.shared.purchase(planID: plan.id)
            guard BillingSession.shared.hasPro else {
                message = "Your purchase is still processing. Try Restore purchases in a moment."
                return
            }
            if let days = plan.trialDays {
                await TrialReminder.schedule(trialDays: days, price: plan.billing)
            }
            dismiss()
        } catch BillingPurchasingError.cancelled {
            return
        } catch {
            message = "The purchase didn't go through. \(error.localizedDescription)"
        }
    }

    private func restore() async {
        guard !PaywallStore.isPreview else {
            message = "Preview only. There is nothing to restore."
            return
        }
        busy = true
        defer { busy = false }
        _ = await BillingSession.shared.restorePurchases()
        if BillingSession.shared.hasPro {
            dismiss()
        } else {
            message = "No Pro subscription found for this Apple Account."
        }
    }
}
