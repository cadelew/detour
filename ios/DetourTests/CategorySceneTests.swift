import XCTest
@testable import Detour

final class CategorySceneTests: XCTestCase {
    func testEveryCategoryGetsItsOwnKeepsakeAndUnknownFallsBackToOutdoors() {
        XCTAssertEqual(CategoryScene(category: "outdoors").keepsake, .cone)
        XCTAssertEqual(CategoryScene(category: " Food ").keepsake, .croissant)
        XCTAssertEqual(CategoryScene(category: "creative").keepsake, .splat)
        XCTAssertEqual(CategoryScene(category: "culture").keepsake, .bust)
        XCTAssertEqual(CategoryScene(category: "social").keepsake, .pigeon)
        XCTAssertEqual(CategoryScene(category: "sports").keepsake, .ball)
        XCTAssertEqual(CategoryScene(category: "unknown"), CategoryScene(category: "outdoors"))
        XCTAssertEqual(CategoryScene(category: ""), CategoryScene(category: "outdoors"))
    }

    /// The scenes and the den must agree on what a quest leaves behind.
    func testScenesMatchTheDensKeepsakes() {
        for category in PersonalLogic.categories {
            XCTAssertEqual(CategoryScene(category: category).keepsake, Keepsake(category: category), category)
        }
    }
}
