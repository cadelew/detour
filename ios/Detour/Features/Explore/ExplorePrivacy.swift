import Foundation

enum ExplorePrivacy {
    static let appleMapsDisclosure =
        "Place search and walking estimates use Apple Maps on this device. Detour never receives your coordinates, searches, map pins, or chosen places."

    static let locationDisclosure =
        "Use my location asks once for When In Use access and takes a single fix. Manual search and dropped pins never start GPS."

    static let memoryOnlyDisclosure =
        "The chosen place and nearby ideas stay in memory on this iPhone. Reset or switching accounts clears them."

    static func straightLineLabel(meters: Int) -> String {
        "\(PersonalFormatting.distance(meters)) straight-line"
    }

    static func fitCopy(_ fit: ExploreFit) -> String {
        switch fit {
        case .fits(let total):
            return "Fits this window with walking and a 5-minute buffer · \(PersonalFormatting.minutesLabel(total))"
        case .unverified:
            return "Walking time is unverified, so this is an idea rather than a time fit."
        case .exceedsWindow:
            return "Walking there and back does not fit this window."
        case .suppressedForStepFree:
            return "Step-free routes are unverified, so walking fit is not claimed."
        }
    }
}
