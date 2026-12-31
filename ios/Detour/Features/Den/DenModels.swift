import Foundation
import UIKit

struct Den: Codable, Equatable, Sendable {
    var crewId: String
    var name: String
    var energy: Int
    var goal: Int
    var kitchen: Bool
    var lore: [Lore]
}

struct Lore: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var userId: String
    var handle: String
    var title: String
    var category: String
    var caption: String
    var createdAt: String
    var canon: Bool
    var votes: Int
    var votesNeeded: Int
    var voted: Bool
    var canRemove: Bool
}

struct ShareLoreBody: Encodable, Equatable {
    var memoryId: String
    var caption: String
    /// `JSONEncoder` writes `Data` as base64, which is what the API expects.
    var photo: Data
}

struct LorePhoto: Decodable {
    var jpeg: Data
}

enum DenAPI {
    static func den(api: APIClient, crewId: String) async throws -> Den {
        try await api.send("GET", "/crews/\(crewId)/den")
    }

    static func share(
        api: APIClient, crewId: String, memoryId: String, caption: String, photo: Data
    ) async throws -> Den {
        try await api.send(
            "POST",
            "/crews/\(crewId)/den/lore",
            body: ShareLoreBody(memoryId: memoryId, caption: caption, photo: photo)
        )
    }

    static func voteCanon(api: APIClient, loreId: String) async throws -> Den {
        try await api.send("PUT", "/lore/\(loreId)/vote", body: EmptyJSONBody())
    }

    static func remove(api: APIClient, loreId: String) async throws -> Den {
        try await api.send("DELETE", "/lore/\(loreId)")
    }

    static func photo(api: APIClient, loreId: String) async throws -> Data {
        let response: LorePhoto = try await api.send("GET", "/lore/\(loreId)/photo")
        return response.jpeg
    }
}

enum DenLogic {
    static let captionLimit = 70
    /// Leaves room for base64 and JSON escaping under the server's 1.6 million character cap.
    static let maxPhotoBytes = 1_100_000
    static let wallCount = 5

    static func validatedCaption(_ raw: String) -> String? {
        let caption = CrewLogic.trimmed(raw)
        // The server counts Unicode code points, which can exceed Swift's character count for emoji.
        guard !caption.isEmpty, caption.unicodeScalars.count <= captionLimit else { return nil }
        return caption
    }

    static func progress(_ den: Den) -> Double {
        guard den.goal > 0 else { return 0 }
        return min(1, max(0, Double(den.energy) / Double(den.goal)))
    }

    static func goalLine(_ den: Den) -> String {
        if den.kitchen { return "Kitchen's open. Food quests are in your deck." }
        // Only on screen for the beat between the last spark landing and the planks coming down.
        if den.energy >= den.goal { return "The door is making a noise…" }
        return "\(den.goal - den.energy) more energy opens the kitchen"
    }

    static func needsVote(_ den: Den, userId: String) -> [Lore] {
        den.lore.filter { !$0.canon && !$0.voted && $0.userId != userId }
    }

    static func voteLine(_ lore: Lore, userId: String) -> String {
        if lore.canon { return "The crew agreed. This is history now." }
        let left = max(1, lore.votesNeeded - lore.votes)
        let votes = "\(left) more vote\(left == 1 ? "" : "s")"
        if lore.userId == userId { return "Your crew decides. \(votes) makes it canon." }
        return lore.voted ? "You said canon. \(votes) to go." : "\(votes) makes it canon."
    }

    /// Each memory hangs once per den, so the server keeps the first copy when it is shared again.
    static func contains(_ den: Den, caption: String, userId: String) -> Bool {
        let words = caption.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return den.lore.contains { $0.userId == userId && $0.caption == words }
    }

    static func uploadJPEG(from data: Data) throws -> Data {
        for edge in [CGFloat(1080), 800, 560] {
            let jpeg = try JournalPhotos.sanitizedJPEG(from: data, maxLongEdge: edge)
            if jpeg.count <= maxPhotoBytes { return jpeg }
        }
        throw JournalPhotoError.encodeFailed
    }
}

/// Remembers which kitchens this account has already celebrated, so the party happens once per person.
struct KitchenPartyStore {
    var defaults: UserDefaults = .standard

    private func key(_ userId: String, _ crewId: String) -> String { "den.kitchen.seen.\(userId).\(crewId)" }

    func shouldCelebrate(_ den: Den, userId: String) -> Bool {
        den.kitchen && !defaults.bool(forKey: key(userId, den.crewId))
    }

    func markSeen(_ den: Den, userId: String) {
        defaults.set(true, forKey: key(userId, den.crewId))
    }
}
