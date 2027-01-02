import Foundation

/// A small on-device word filter for the names people type. It catches the obvious, not everything.
enum NameFilter {
    /// Blocked wherever they appear.
    private static let anywhere = [
        "fuck", "bitch", "cunt", "nigg", "faggot", "whore", "slut", "retard", "rapist",
        "asshole", "dickhead", "shithead", "bullshit", "penis", "vagina",
    ]
    /// Blocked only as a whole word, so names like Cassie or Shital still work.
    private static let wholeWords: Set<String> = [
        "ass", "cock", "cum", "fag", "hitler", "kkk", "nazi", "piss", "porn", "rape",
        "sex", "shit", "tit", "tits", "twat", "wank",
    ]
    private static let lookalikes: [Character: Character] = [
        "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i",
    ]
    static let rejection = "Try a different name."

    static func isAllowed(_ raw: String) -> Bool {
        let folded = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let plain = String(folded.map { lookalikes[$0] ?? $0 })
        let words = plain.split { !$0.isLetter }.map(String.init)
        let joined = words.joined()
        return !wholeWords.contains(joined)
            && !words.contains(where: wholeWords.contains)
            && !anywhere.contains { joined.contains($0) }
    }
}
