import Foundation
import Observation

enum AppPhase: Equatable {
    case launching
    case unavailable(String)
    case signedOut
    case onboarding
    case ready
}

@MainActor
@Observable
final class AppModel {
    let api: APIClient
    let calendarAvailability: CalendarAvailability
    private let completionStore: OnboardingCompletionStore
    private let firstNameStore: FirstNameStore

    private(set) var userId: String = ""
    private(set) var profile: Profile = .defaults
    private(set) var revision: Int = 0
    private(set) var phase: AppPhase = .launching
    private(set) var persona: Persona?
    private(set) var health: HealthStatus?
    private(set) var lastError: String?
    private(set) var isBusy = false
    private(set) var sessionExpiresAt: Date?
    private(set) var cleanupWarning: String?

    /// Pre-login and replay answers. Weekly hours stay in memory only.
    var onboardingDraft = OnboardingDraft.fresh()
    private(set) var replayRoute: OnboardingRoute?
    var pendingHandleEdit = false
    private(set) var hasCompletedOnboarding = false
    private(set) var savedFirstName = ""

    var isSignedIn: Bool { phase == .ready || phase == .onboarding }
    var needsOnboarding: Bool { phase == .onboarding }
    var isReplayingOnboarding: Bool { replayRoute != nil }

    init(
        api: APIClient = APIClient(),
        calendarAvailability: CalendarAvailability? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.api = api
        self.calendarAvailability = calendarAvailability ?? CalendarAvailability()
        self.completionStore = OnboardingCompletionStore(defaults: defaults)
        self.firstNameStore = FirstNameStore(defaults: defaults)
        self.hasCompletedOnboarding = completionStore.isCompleted
        self.savedFirstName = firstNameStore.firstName
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-DetourResetOnboarding") {
            completionStore.clear()
            firstNameStore.clear()
            hasCompletedOnboarding = false
            savedFirstName = ""
        }
        #endif
        api.setUnauthorizedHandler { [weak self] in
            Task { @MainActor in
                self?.handleUnauthorized()
            }
        }
    }

    func bootstrap() async {
        lastError = nil
        cleanupWarning = nil
        #if DEBUG && targetEnvironment(simulator)
        phase = .launching
        await refreshHealth()
        if api.hasToken {
            await restoreSession()
        } else {
            phase = .signedOut
            BillingSession.shared.setUser(nil)
        }
        #else
        phase = .unavailable("This build needs real sign-in and HTTPS. Local persona access is limited to the Debug simulator.")
        BillingSession.shared.setUser(nil)
        #endif
    }

    func refreshHealth() async {
        do {
            let status: HealthStatus = try await api.send("GET", "/health")
            health = status
            lastError = nil
        } catch {
            health = nil
            lastError = readable(error)
        }
    }

    func login(persona: Persona, adult: Bool) async throws {
        isBusy = true
        lastError = nil
        defer { isBusy = false }
        do {
            let response: DevLoginResponse = try await api.send(
                "POST",
                "/dev/login",
                body: DevLoginRequest(persona: persona.rawValue, adult: adult)
            )
            applyLogin(response, persona: persona)
        } catch {
            lastError = readable(error)
            throw error
        }
    }

    func saveProfile(_ profile: Profile) async throws {
        let payload = profile.replacingHandleWithNormalized()
        let me: Me = try await api.send("PUT", "/me", body: payload)
        guard let saved = me.profile else {
            throw APIError(status: 500, code: "internal", message: "The server did not return a saved profile.")
        }
        userId = me.id
        self.profile = saved
        phase = .ready
        pendingHandleEdit = false
        markOnboardingCompleted()
        BillingSession.shared.setUser(me.id)
        invalidate()
    }

    /// Completes first-run or replay onboarding. Returning accounts keep their saved profile unless this is an explicit replay save.
    func finishOnboardingSave(origin: String? = nil) async throws {
        let fallback = persona?.suggestedHandle ?? "alex"
        var payload = onboardingDraft.makeProfile(
            handle: fallback,
            origin: origin ?? (replayRoute == nil ? Profile.portableOrigin : profile.origin)
        )
        if replayRoute != nil {
            payload.origin = profile.origin
            payload.budgetCents = profile.budgetCents
            payload.radiusM = profile.radiusM
            payload.stepFree = profile.stepFree
            if payload.handle.isEmpty {
                payload.handle = profile.handle
            }
        }
        guard payload.isComplete else {
            pendingHandleEdit = true
            throw APIError(status: 422, code: "invalid", message: "Handle must be 3–20 characters using a–z, 0–9, or underscore.")
        }
        do {
            try await saveProfile(payload)
            persistFirstName()
            replayRoute = nil
        } catch {
            if let apiError = error as? APIError, apiError.code == "handle_taken" {
                pendingHandleEdit = true
            }
            throw error
        }
    }

    func beginReplay(_ route: OnboardingRoute) {
        onboardingDraft = OnboardingDraft.from(profile: profile, route: route)
        onboardingDraft.persona = persona ?? .alex
        onboardingDraft.firstName = savedFirstName
        replayRoute = route
        pendingHandleEdit = false
        lastError = nil
    }

    func cancelReplay() {
        replayRoute = nil
        pendingHandleEdit = false
        onboardingDraft = OnboardingDraft.from(profile: profile, route: .guided)
        onboardingDraft.firstName = savedFirstName
        lastError = nil
    }

    /// Starts a signed-out intro replay, keeping any first name already saved on this phone.
    func prepareIntroReplay() {
        onboardingDraft = .fresh(route: .guided)
        onboardingDraft.firstName = savedFirstName
    }

    /// Writes the first name as soon as the story ends, including a returning sign-in that skips profile save.
    func rememberFirstName() {
        persistFirstName()
    }

    func invalidate() {
        revision += 1
    }

    func refreshCalendar() async {
        guard isSignedIn else { return }
        await calendarAvailability.refresh()
    }

    func signOut() async {
        isBusy = true
        defer { isBusy = false }
        if api.hasToken {
            do {
                let _: OK = try await api.send("POST", "/logout", body: EmptyBody())
            } catch {
                lastError = readable(error)
            }
        }
        clearLocalSession(keepError: lastError != nil)
        phase = .signedOut
    }

    func switchAccount() async {
        await signOut()
    }

    func deleteAccount() async throws {
        isBusy = true
        lastError = nil
        cleanupWarning = nil
        defer { isBusy = false }
        let deletingUserId = userId
        do {
            let _: OK = try await api.send("DELETE", "/account")
        } catch {
            lastError = readable(error)
            throw error
        }
        do {
            try JournalPhotos.purge(userId: deletingUserId)
        } catch {
            cleanupWarning = "Account deleted, but local photos could not be removed. \(error.localizedDescription)"
        }
        clearLocalSession(keepError: false)
        completionStore.clear()
        firstNameStore.clear()
        hasCompletedOnboarding = false
        savedFirstName = ""
        phase = .signedOut
    }

    func restoreSession() async {
        guard api.hasToken else {
            phase = .signedOut
            BillingSession.shared.setUser(nil)
            return
        }
        if let expiry = sessionExpiresAt, expiry <= Date() {
            clearLocalSession(keepError: false)
            phase = .signedOut
            lastError = "Your session expired. Sign in again."
            return
        }
        do {
            let me: Me = try await api.send("GET", "/me")
            applyMe(me)
        } catch {
            lastError = readable(error)
            if let apiError = error as? APIError, apiError.isUnauthorized {
                clearLocalSession(keepError: true)
                phase = .signedOut
            } else if phase == .launching {
                phase = .signedOut
            }
        }
    }

    private func applyLogin(_ response: DevLoginResponse, persona: Persona) {
        api.setToken(response.token)
        sessionExpiresAt = WireDate.parse(response.expiresAt)
        self.persona = persona
        onboardingDraft.persona = persona
        if onboardingDraft.handle.isEmpty {
            onboardingDraft.handle = persona.suggestedHandle
        }
        applyMe(response.me)
    }

    private func applyMe(_ me: Me) {
        let previousUser = userId
        userId = me.id
        BillingSession.shared.setUser(me.id)
        if previousUser != me.id {
            calendarAvailability.disconnect()
        }
        if let saved = me.profile {
            profile = saved
            phase = .ready
            markOnboardingCompleted()
        } else {
            profile = .defaults
            phase = .onboarding
        }
        lastError = nil
    }

    private func handleUnauthorized() {
        clearLocalSession(keepError: true)
        lastError = "Your session ended. Sign in again."
        phase = .signedOut
    }

    private func clearLocalSession(keepError: Bool) {
        api.setToken(nil)
        userId = ""
        profile = .defaults
        persona = nil
        sessionExpiresAt = nil
        replayRoute = nil
        pendingHandleEdit = false
        onboardingDraft = OnboardingDraft.fresh()
        calendarAvailability.disconnect()
        BillingSession.shared.setUser(nil)
        revision += 1
        if !keepError {
            lastError = nil
        }
    }

    private func persistFirstName() {
        firstNameStore.save(onboardingDraft.firstName)
        savedFirstName = firstNameStore.firstName
        onboardingDraft.firstName = savedFirstName
    }

    private func markOnboardingCompleted() {
        completionStore.markCompleted()
        hasCompletedOnboarding = true
    }

    private func readable(_ error: Error) -> String {
        if let apiError = error as? APIError {
            if apiError.code == "age_required" {
                return "Detour is for adults 18 and older."
            }
            if apiError.code == "handle_taken" {
                return "That handle is taken. Choose another."
            }
            if let retry = apiError.retryAfter, apiError.code == "rate_limited" {
                return "\(apiError.message) Try again in \(retry) seconds."
            }
            return apiError.message
        }
        return error.localizedDescription
    }
}
