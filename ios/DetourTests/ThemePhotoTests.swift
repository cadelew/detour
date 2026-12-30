import XCTest
@testable import Detour

final class ThemePhotoTests: XCTestCase {
    func testPhotoNameMapsWireCategoriesAndFallsBackToHero() {
        XCTAssertEqual(Theme.photoName(for: "outdoors"), "DetourOutdoors")
        XCTAssertEqual(Theme.photoName(for: "Food"), "DetourFood")
        XCTAssertEqual(Theme.photoName(for: "creative"), "DetourCreative")
        XCTAssertEqual(Theme.photoName(for: "culture"), "DetourCulture")
        XCTAssertEqual(Theme.photoName(for: "social"), "DetourSocial")
        XCTAssertEqual(Theme.photoName(for: "sports"), "DetourSports")
        XCTAssertEqual(Theme.photoName(for: "unknown"), "DetourHero")
        XCTAssertEqual(Theme.photoName(for: ""), "DetourHero")
    }
}
