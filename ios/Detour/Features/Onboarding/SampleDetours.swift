import Foundation

/// Bundled copies of portable catalog quests so onboarding can show a match before sign-in.
struct SampleDetour: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    var summary: String
    var category: String
    var minutes: Int
}

enum SampleDetours {
    static let fallbackCategory = "outdoors"

    static let all: [SampleDetour] = [
        SampleDetour(
            id: "name-the-sky",
            title: "Name the sky",
            summary: "Look up or out a window for one minute. Describe the sky in a short phrase, then move on.",
            category: "outdoors",
            minutes: 15
        ),
        SampleDetour(
            id: "three-outdoor-sits",
            title: "Three outdoor sits",
            summary: "Find three places you could sit outside. Choose the one with the best light or quiet, sit for five phone-down minutes, then go.",
            category: "outdoors",
            minutes: 30
        ),
        SampleDetour(
            id: "specific-compliment",
            title: "Specific compliment",
            summary: "Tell someone, or write to someone, one specific compliment about something they did, made, or noticed.",
            category: "social",
            minutes: 15
        ),
        SampleDetour(
            id: "one-curious-question",
            title: "One curious question",
            summary: "Ask someone one curious, easy question, in person or in a message, and listen to the answer.",
            category: "social",
            minutes: 20
        ),
        SampleDetour(
            id: "three-flavors",
            title: "Three flavors in a bite",
            summary: "Take one bite or sip of something already on hand. Name three flavors or sensations.",
            category: "food",
            minutes: 15
        ),
        SampleDetour(
            id: "pocket-picnic",
            title: "Pocket picnic",
            summary: "Pack food you already have. Sit somewhere pleasant you can already get to, eat slowly, and pack out every scrap.",
            category: "food",
            minutes: 45
        ),
        SampleDetour(
            id: "find-three-shapes",
            title: "Find three shapes",
            summary: "Stay in one spot. Find a circle, a rectangle, and a triangle, or any three different shapes already around you.",
            category: "creative",
            minutes: 15
        ),
        SampleDetour(
            id: "album-cover-photo-walk",
            title: "Album-cover photo walk",
            summary: "Walk a short stretch you can already reach and hunt for one scene that could be an album cover. Take exactly one photo, then head back.",
            category: "creative",
            minutes: 60
        ),
        SampleDetour(
            id: "read-one-nearby-line",
            title: "Read one nearby line",
            summary: "Find one line of text already near you: a book spine, a sign, a label, or a poster. Keep the line that sticks.",
            category: "culture",
            minutes: 15
        ),
        SampleDetour(
            id: "pocket-field-guide",
            title: "Pocket field guide",
            summary: "Make a five-entry field guide of the nearby area. For each entry write a name, one thing you observed, and a quick photo or sketch.",
            category: "culture",
            minutes: 60
        ),
        SampleDetour(
            id: "easy-stretch-sequence",
            title: "Easy stretch sequence",
            summary: "Stand or sit tall. Roll your shoulders, reach both arms up, then gently turn side to side. Repeat twice without forcing any stretch.",
            category: "sports",
            minutes: 15
        ),
        SampleDetour(
            id: "mobility-circuit",
            title: "Mobility circuit",
            summary: "Do three easy rounds: ten shoulder rolls, ten sit-to-stands or chair squats, and a 30-second march. Rest between rounds.",
            category: "sports",
            minutes: 45
        ),
    ]

    /// Longest sample that fits the chosen window, from the first craving. Outdoors if none were picked.
    static func match(interests: [String], minutes: Int) -> SampleDetour {
        let category = interests.first { interest in
            all.contains { $0.category == interest }
        } ?? fallbackCategory
        let window = Profile.minuteChoices.contains(minutes) ? minutes : Profile.defaults.minutes
        let fitting = all.filter { $0.category == category && $0.minutes <= window }
        if let longest = fitting.max(by: { $0.minutes < $1.minutes }) {
            return longest
        }
        return all.first { $0.category == category } ?? all[0]
    }
}
