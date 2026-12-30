import Foundation

struct AcceptKeyStore: Equatable, Sendable {
    private var keys: [String: String] = [:]
    private(set) var boundUserId: String?

    mutating func bind(userId: String) {
        if boundUserId != userId {
            keys.removeAll()
            boundUserId = userId
        }
    }

    mutating func key(for questId: String) -> String {
        if let existing = keys[questId] {
            return existing
        }
        let created = UUID().uuidString.lowercased()
        keys[questId] = created
        return created
    }

    func existingKey(for questId: String) -> String? {
        keys[questId]
    }

    mutating func clear(questId: String) {
        keys.removeValue(forKey: questId)
    }

    mutating func reset() {
        keys.removeAll()
        boundUserId = nil
    }
}

@MainActor
final class PersonalAcceptKeys {
    static let shared = PersonalAcceptKeys()
    private var store = AcceptKeyStore()

    func bind(userId: String) {
        store.bind(userId: userId)
    }

    func key(for questId: String, userId: String) -> String {
        store.bind(userId: userId)
        return store.key(for: questId)
    }

    func clear(questId: String) {
        store.clear(questId: questId)
    }

    func reset() {
        store.reset()
    }
}
