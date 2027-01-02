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
    /// Nil until real accounts are configured; then the demo account is gone.
    let supabase: SupabaseClient?
    private var accessToken: String?
    private var renewal: Task<Void, Never>?
    let calendarAvailability: CalendarAvailability
    let stats = PlayerStats()
    private let completionStore: OnboardingCompletionStore
    private let firstNameStore: FirstNameStore
    private let companionStore: CompanionStore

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
    /// The alien that arrived on this phone, if one has.
    private(set) var companion: Companion?
    /// Your account already had an alien, and it replaced the one that just landed here.
    private(set) var reunited = false
    private var companionUpload: Task<Void, Never>?
    private let proSync = ProSync()
    private(set) var metAliens: Set<String> = []
    private let defaults: UserDefaults

    var isSignedIn: Bool { phase == .ready || phase == .onboarding }
    var needsOnboarding: Bool { phase == .onboarding }
    var isReplayingOnboarding: Bool { replayRoute != nil }

    init(
        api: APIClient = APIClient(),
        calendarAvailability: CalendarAvailability? = nil,
        defaults: UserDefaults = .standard,
        supabase: SupabaseConfig? = .forApp(),
        supabaseSession: URLSession = .shared
    ) {
        self.api = api
        self.supabase = supabase.map { SupabaseClient(config: $0, session: supabaseSession) }
        self.defaults = defaults
        self.calendarAvailability = calendarAvailability ?? CalendarAvailability()
        self.completionStore = OnboardingCompletionStore(defaults: defaults)
        self.firstNameStore = FirstNameStore(defaults: defaults)
        self.companionStore = CompanionStore(defaults: defaults)
        self.hasCompletedOnboarding = completionStore.isCompleted
        self.savedFirstName = firstNameStore.firstName
        self.companion = companionStore.companion
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-DetourResetOnboarding") {
            completionStore.clear()
            firstNameStore.clear()
            companionStore.clear()
            hasCompletedOnboarding = false
            savedFirstName = ""
            companion = nil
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
        guard canSignIn else {
            phase = .unavailable("Outside the Debug simulator, the app needs DETOUR_API_URL and DETOUR_SUPABASE_KEY in project.yml.")
            BillingSession.shared.setUser(nil)
            return
        }
        phase = .launching
        await refreshHealth()
        if let supabase, !api.hasToken, let stored = RefreshTokenStore.load() {
            if let tokens = try? await supabase.refresh(stored) {
                adopt(tokens)
            }
        }
        if api.hasToken {
            await restoreSession()
        } else {
            phase = .signedOut
            BillingSession.shared.setUser(nil)
        }
    }

    /// The demo account and plain HTTP are only for the Debug simulator.
    private var canSignIn: Bool {
        #if DEBUG && targetEnvironment(simulator)
        true
        #else
        supabase != nil && api.isSecure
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

    func sendSignInCode(to email: String) async throws {
        try await signingIn { try await supabase?.sendCode(to: email) }
    }

    func signIn(email: String, code: String) async throws {
        try await signingIn {
            guard let supabase else { return }
            try await openSession(try await supabase.verify(email: email, code: code))
        }
    }

    func signInWithApple(identityToken: String, nonce: String) async throws {
        try await signingIn {
            guard let supabase else { return }
            try await openSession(try await supabase.signInWithApple(identityToken: identityToken, nonce: nonce))
        }
    }

    private func openSession(_ tokens: SupabaseTokens) async throws {
        adopt(tokens)
        // The first call creates the Detour account.
        let me: Me = try await api.send("POST", "/auth/session", body: ["adult": true])
        applyMe(me)
    }

    func reportSignInError(_ error: Error) {
        lastError = readable(error)
    }

    private func signingIn(_ work: () async throws -> Void) async throws {
        isBusy = true
        lastError = nil
        defer { isBusy = false }
        do {
            try await work()
        } catch {
            lastError = readable(error)
            throw error
        }
    }

    private func adopt(_ tokens: SupabaseTokens) {
        accessToken = tokens.access_token
        api.setToken(tokens.access_token)
        RefreshTokenStore.save(tokens.refresh_token)
        sessionExpiresAt = Date().addingTimeInterval(tokens.expires_in)
        // Access tokens last about an hour, so swap in a new one shortly before.
        renewal?.cancel()
        renewal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(30, tokens.expires_in - 120)))
            guard !Task.isCancelled else { return }
            await self?.renewSession()
        }
    }

    /// Also runs when the app comes back to the front, since sleeping phones miss timers.
    func renewSessionIfStale() async {
        guard supabase != nil, isSignedIn, let expiry = sessionExpiresAt,
              expiry.timeIntervalSinceNow < 300 else { return }
        await renewSession()
    }

    private func renewSession() async {
        guard let supabase, let stored = RefreshTokenStore.load() else { return }
        guard let tokens = try? await supabase.refresh(stored) else { return }
        guard RefreshTokenStore.load() == stored else { return }
        adopt(tokens)
    }

    private func forgetSupabaseSession() {
        renewal?.cancel()
        accessToken = nil
        if supabase != nil {
            RefreshTokenStore.save(nil)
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
        let fallback = persona?.suggestedHandle
            ?? (supabase == nil ? "alex" : "guest_\(userId.prefix(8).lowercased())")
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
        reuniteWithCompanion()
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
        reuniteWithCompanion()
    }

    /// An alien lands once. Seeing the intro again brings back the same one.
    private func reuniteWithCompanion() {
        guard let companion else { return }
        onboardingDraft.companion = companion
        onboardingDraft.arrived = true
    }

    func renameCompanion(_ name: String) {
        guard var renamed = companion else { return }
        renamed.name = name
        guard NameFilter.isAllowed(name), !renamed.trimmedName.isEmpty else { return }
        companion = companionStore.save(renamed)
        uploadCompanion(after: .seconds(0.6))
    }

    func recolorCompanion(_ coat: AlienCoat) {
        dress(coat: coat, outfit: companion?.outfit ?? Outfit.none)
    }

    /// Changes coat and clothes together, in one upload.
    func dress(coat: AlienCoat, outfit: Outfit) {
        guard var changed = companion else { return }
        (changed.coat, changed.outfit) = (coat, outfit)
        guard changed != companion else { return }
        companion = companionStore.save(changed)
        uploadCompanion()
    }

    /// Sends your alien to your account, where crewmates' phones find it. Waits out fast typing.
    /// If it fails, the change stays marked and goes up at the next sign-in.
    private func uploadCompanion(after delay: Duration = .zero) {
        companionUpload?.cancel()
        guard isSignedIn, let sending = companion, companionStore.unsynced else { return }
        let sender = userId
        companionUpload = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, userId == sender else { return }
            let saved: Companion? = try? await api.send("PUT", "/me/alien", body: sending)
            guard saved != nil, userId == sender, companion == sending else { return }
            companionStore.markSynced()
        }
    }

    /// Crewmates whose alien hasn't been introduced yet.
    func strangers(in members: [Member]) -> [Member] {
        MetAliensStore.strangers(in: members, met: metAliens, userId: userId)
    }

    func meetAliens(_ ids: [String]) {
        let store = MetAliensStore(defaults: defaults, userId: userId)
        store.meet(ids)
        metAliens = store.met
    }

    private func settleCompanion(account: Companion?) {
        let landed = companion
        let landedHere = companionStore.owner == nil
        let settled = companionStore.settle(for: userId, account: account)
        reunited = landedHere && landed != nil && landed != settled
        companion = settled
        uploadCompanion()
    }

    /// Writes the first name and alien as soon as the story ends, including a returning sign-in that skips profile save.
    func rememberIntro() {
        persistFirstName()
        let saved = companionStore.save(onboardingDraft.companion)
        companion = saved
        onboardingDraft.companion = saved
        onboardingDraft.arrived = true
        uploadCompanion()
    }

    func invalidate() {
        revision += 1
    }

    /// Runs after sign-in, whenever Pro changes, and on returning to the app.
    func syncPro(billing: BillingSession? = nil, foreground: Bool = false) async {
        // The server refuses until a profile exists. Finishing onboarding opens the tabs, which calls again.
        guard phase == .ready else { return }
        let user = userId
        let billing = billing ?? .shared
        let claim = billing.currentUserID == user.lowercased() ? billing.proClaim : nil
        let changed = await proSync.sync(userID: user, claim: claim, foreground: foreground) { claimed in
            let response: BillingSyncResponse = try await api.send(
                "POST", "/billing/sync", body: BillingSyncBody(claimedPro: claimed)
            )
            return response.pro
        }
        if changed, userId == user { invalidate() }
    }

    func refreshCalendar() async {
        guard isSignedIn else { return }
        await calendarAvailability.refresh()
    }

    func signOut() async {
        isBusy = true
        defer { isBusy = false }
        if let supabase, let accessToken {
            await supabase.signOut(accessToken: accessToken)
        } else if api.hasToken {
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
        MetAliensStore(defaults: defaults, userId: deletingUserId).clear()
        defaults.removeObject(forKey: FriendFlames.key(userId: deletingUserId))
        clearLocalSession(keepError: false)
        completionStore.clear()
        firstNameStore.clear()
        companionStore.clear()
        hasCompletedOnboarding = false
        savedFirstName = ""
        companion = nil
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
            stats.reset()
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
        settleCompanion(account: me.alien)
        metAliens = MetAliensStore(defaults: defaults, userId: me.id).met
        lastError = nil
    }

    private func handleUnauthorized() {
        clearLocalSession(keepError: true)
        lastError = "Your session ended. Sign in again."
        phase = .signedOut
    }

    private func clearLocalSession(keepError: Bool) {
        forgetSupabaseSession()
        api.setToken(nil)
        companionUpload?.cancel()
        proSync.reset()
        stats.reset()
        JournalThumbnails.clear()
        reunited = false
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
