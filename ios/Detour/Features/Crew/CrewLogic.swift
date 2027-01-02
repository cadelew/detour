import Foundation

enum CrewPlanState: String, Equatable {
    case poll
    case confirmed
}

enum CrewRSVP: String, Equatable {
    case going
    case declined
}

/// The crew limits the server enforces, kept here so the app's words about them agree.
enum CrewRules {
    static let freeCrews = 1
    static let maxCrews = 8
    static let freeCrewSize = 6
    static let proCrewSize = 12
}

/// What the two ways into a crew should offer right now.
enum CrewAddState: Equatable {
    case open
    /// Your free spot is taken: a new crew needs Pro, though you can still join a Pro crew.
    case locked
    /// Nobody gets past this, with Pro or without.
    case maxed
}

enum CrewLogic {
    static let nameLimit = 48
    static let optionMin = 2
    static let optionMax = 5
    static let optionLabelLimit = 100
    static let reasonLimit = 500
    static let intervalMin = 1
    static let intervalMax = 28

    static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func validatedCrewName(_ raw: String) -> String? {
        let name = trimmed(raw)
        guard (1...nameLimit).contains(name.count) else { return nil }
        return name
    }

    static func validatedReportReason(_ raw: String) -> String? {
        let reason = trimmed(raw)
        guard (1...reasonLimit).contains(reason.count) else { return nil }
        return reason
    }

    static func validatedInviteToken(_ raw: String) -> String? {
        let token = trimmed(raw)
        return token.isEmpty ? nil : token
    }

    static func isOwner(_ crew: Crew, userId: String) -> Bool {
        crew.ownerId == userId
    }

    static func isMember(_ crew: Crew, userId: String) -> Bool {
        crew.members.contains { $0.id == userId }
    }

    static func canLeave(_ crew: Crew, userId: String) -> Bool {
        isMember(crew, userId: userId) && !isOwner(crew, userId: userId)
    }

    static func canManageInvites(_ crew: Crew, userId: String) -> Bool {
        isOwner(crew, userId: userId)
    }

    static func canCreatePlan(_ crew: Crew, userId: String) -> Bool {
        isOwner(crew, userId: userId)
    }

    static func canConfirm(_ crew: Crew, userId: String, plan: Plan, now: Date) -> Bool {
        isOwner(crew, userId: userId) && pollIsOpen(plan, now: now)
    }

    static func planState(_ plan: Plan) -> CrewPlanState? {
        CrewPlanState(rawValue: plan.state)
    }

    static func pollIsOpen(_ plan: Plan, now: Date) -> Bool {
        guard planState(plan) == .poll else { return false }
        guard let start = CrewDate.parse(plan.start) else { return false }
        return start > now
    }

    static func planHasStarted(_ plan: Plan, now: Date) -> Bool {
        guard let start = CrewDate.parse(plan.start) else { return true }
        return start <= now
    }

    static func canVote(_ plan: Plan, now: Date) -> Bool {
        pollIsOpen(plan, now: now)
    }

    static func canRSVP(_ plan: Plan, now: Date) -> Bool {
        planState(plan) == .confirmed && !planHasStarted(plan, now: now)
    }

    static func inviteIsExpired(_ invite: InviteInfo, now: Date) -> Bool {
        CrewDate.isExpired(invite.expiresAt, now: now)
    }

    static func createdInviteIsExpired(_ invite: CreatedInvite, now: Date) -> Bool {
        CrewDate.isExpired(invite.expiresAt, now: now)
    }

    static func votedOption(in plan: Plan) -> PlanOption? {
        guard let id = plan.myVoteId else { return nil }
        return plan.options.first { $0.id == id }
    }

    static func selectedOption(in plan: Plan) -> PlanOption? {
        guard let id = plan.selectedOptionId else { return nil }
        return plan.options.first { $0.id == id }
    }

    static func rsvpStatus(in plan: Plan) -> CrewRSVP? {
        guard let raw = plan.myRsvp else { return nil }
        return CrewRSVP(rawValue: raw)
    }

    /// Vote and RSVP are independent fields; neither implies the other.
    static func participationSummary(in plan: Plan) -> String {
        let vote = votedOption(in: plan).map { "Voted \($0.label)" } ?? "No vote yet"
        let rsvp: String
        switch rsvpStatus(in: plan) {
        case .going: rsvp = "RSVP going"
        case .declined: rsvp = "RSVP declined"
        case nil: rsvp = "No RSVP yet"
        }
        return "\(vote) · \(rsvp)"
    }

    static func validatedPlanOptions(_ raw: [String]) -> [String]? {
        let labels = raw.map(trimmed).filter { !$0.isEmpty }
        guard (optionMin...optionMax).contains(labels.count) else { return nil }
        guard labels.allSatisfy({ (1...optionLabelLimit).contains($0.count) }) else { return nil }
        guard Set(labels).count == labels.count else { return nil }
        return labels
    }

    static func isAllowedDuration(_ minutes: Int) -> Bool {
        CrewDate.allowedDurations.contains(minutes)
    }

    static func intervalValidationMessage(
        _ intervals: [TimeIntervalDTO],
        now: Date
    ) -> String? {
        guard (intervalMin...intervalMax).contains(intervals.count) else {
            return "Share between 1 and 28 time ranges."
        }
        let earliest = CrewDate.nextQuarterUTC(from: now)
        let latest = CrewDate.horizonEnd(from: now)
        for interval in intervals {
            guard let start = CrewDate.parse(interval.start),
                  let end = CrewDate.parse(interval.end)
            else {
                return "Each range needs a valid start and end."
            }
            guard end > start else {
                return "Each range must end after it starts."
            }
            guard CrewDate.isUTCQuarterHour(start), CrewDate.isUTCQuarterHour(end) else {
                return "Times must land on 15-minute marks."
            }
            guard start >= earliest else {
                return "Ranges must start at the next quarter hour or later."
            }
            guard end <= latest else {
                return "Ranges must stay within the next 7 days."
            }
        }
        return nil
    }

    static func planStartValidationMessage(start: Date, minutes: Int, now: Date) -> String? {
        guard isAllowedDuration(minutes) else {
            return "Choose 30, 60, 90, or 120 minutes."
        }
        let earliest = CrewDate.nextQuarterUTC(from: now)
        let latest = CrewDate.horizonEnd(from: now)
        guard CrewDate.isUTCQuarterHour(start) else {
            return "Start time must land on a 15-minute mark."
        }
        guard start >= earliest else {
            return "Pick a future quarter hour."
        }
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        guard end <= latest else {
            return "Plans must finish within the next 7 days."
        }
        return nil
    }

    static func ownerHandle(in crew: Crew) -> String? {
        crew.members.first { $0.id == crew.ownerId }?.handle
    }

    static func initials(for handle: String) -> String {
        let trimmed = trimmed(handle)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    static func visibleMembers(_ members: [Member], limit: Int = 4) -> (shown: [Member], extra: Int) {
        let shown = Array(members.prefix(limit))
        return (shown, max(0, members.count - shown.count))
    }

    static func openPolls(in crew: Crew, now: Date) -> [Plan] {
        crew.plans.filter { pollIsOpen($0, now: now) }
    }

    static func upcomingPlans(in crew: Crew, now: Date) -> [Plan] {
        crew.plans.filter { plan in
            planState(plan) == .confirmed && !planHasStarted(plan, now: now)
        }
    }

    static func otherMembers(in crew: Crew, userId: String) -> [Member] {
        crew.members.filter { $0.id != userId }
    }

    /// Unknown limits leave both open; the server still has the last word.
    static func addState(_ limits: CrewLimits?) -> CrewAddState {
        guard let limits else { return .open }
        if limits.total >= limits.maxTotal { return .maxed }
        return limits.canCreate || limits.pro ? .open : .locked
    }

    static func memberCountText(_ crew: Crew) -> String {
        "\(crew.members.count) of \(crew.maxMembers)"
    }

    static func isFull(_ crew: Crew) -> Bool {
        crew.members.count >= crew.maxMembers
    }

    static func emptyGrant() -> Grant {
        Grant(intervals: [], updatedAt: nil)
    }

    static func hasOptedIn(_ grant: Grant) -> Bool {
        !grant.intervals.isEmpty
    }
}

enum CrewFailure: Equatable {
    case offline
    case unauthorized
    case blocked
    case forbidden
    case notFound
    case inviteInvalid
    case expired
    case overlapChanged
    case closed
    case alreadyMember
    /// Pro would allow it.
    case crewLimit
    case crewMax
    case crewFull
    case rateLimited
    case invalid(String)
    case other(String)

    static func from(_ error: Error) -> CrewFailure {
        if let api = error as? APIError {
            switch api.code {
            case "unauthorized": return .unauthorized
            case "blocked": return .blocked
            case "forbidden": return .forbidden
            case "not_found": return .notFound
            case "invite_invalid": return .inviteInvalid
            case "expired": return .expired
            case "overlap_changed": return .overlapChanged
            case "closed": return .closed
            case "already_member": return .alreadyMember
            case "crew_limit": return .crewLimit
            case "crew_max": return .crewMax
            case "crew_full": return .crewFull
            case "rate_limited":
                if let retry = api.retryAfter {
                    return .other("Too many tries. Try again in \(retry) seconds.")
                }
                return .rateLimited
            case "invalid", "bad_json": return .invalid(api.message)
            default: return .other(api.message)
            }
        }
        if let transport = error as? TransportError {
            switch transport {
            case .offline: return .offline
            case .invalidResponse, .decoding:
                return .other(transport.localizedDescription)
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return .offline
        }
        return .other(error.localizedDescription)
    }

    /// When joining, crew_limit also covers a free crew that is already full, which Pro would open up.
    static let joinLimitMessage = "You're already in a crew, or this one is full."

    var message: String {
        switch self {
        case .offline:
            return "Couldn't reach Detour. Check your connection and try again."
        case .unauthorized:
            return "Your session ended. Sign in again to continue."
        case .blocked:
            return "You no longer have access to this crew."
        case .forbidden:
            return "You don't have permission to do that."
        case .notFound:
            return "This crew or plan is no longer available."
        case .inviteInvalid:
            return "This invite is no longer valid. Ask the host for a new one."
        case .expired:
            return "This item has expired."
        case .overlapChanged:
            return "The group's free count changed. Review the updated overlap before confirming."
        case .closed:
            return "This poll is closed."
        case .alreadyMember:
            return "You're already in this crew."
        case .crewLimit:
            return "You can be in one crew for now."
        case .crewMax:
            return "You're already in \(CrewRules.maxCrews) crews."
        case .crewFull:
            return "That crew is full."
        case .rateLimited:
            return "Too many tries. Wait a minute and try again."
        case .invalid(let message), .other(let message):
            return message
        }
    }

    var accessRevoked: Bool {
        switch self {
        case .blocked, .notFound, .forbidden:
            return true
        default:
            return false
        }
    }
}
