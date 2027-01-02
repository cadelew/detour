import Foundation
import Observation

/// Coins and streak, shared by the top bar and every screen that shows or changes them.
@MainActor
@Observable
final class PlayerStats {
    private(set) var wallet: Wallet?
    private(set) var streak: StreakStatus?
    /// Goes up on every reset, so an answer meant for the last account is dropped.
    private var generation = 0

    func refresh(_ api: APIClient) async {
        let started = generation
        async let walletTask = try? WalletAPI.load(api)
        async let streakTask = try? StreakAPI.load(api)
        let (wallet, streak) = await (walletTask, streakTask)
        guard started == generation else { return }
        // Keep the last known numbers when a refresh fails.
        self.wallet = wallet ?? self.wallet
        self.streak = streak ?? self.streak
    }

    func buy(_ coat: AlienCoat, api: APIClient) async throws {
        let started = generation
        let bought = try await WalletAPI.buy(api, coat: coat)
        if started == generation { wallet = bought }
    }

    /// One to four coats and wearables.
    func buy(items: [String], api: APIClient) async throws {
        let started = generation
        let bought = try await WalletAPI.buy(api, items: items)
        if started == generation { wallet = bought }
    }

    func buyFreeze(api: APIClient) async throws {
        let started = generation
        let bought = try await StreakAPI.buyFreeze(api)
        guard started == generation else { return }
        streak = bought
        await refresh(api)
    }

    func reset() {
        generation += 1
        wallet = nil
        streak = nil
    }
}
