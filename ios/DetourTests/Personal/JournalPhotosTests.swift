import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest
@testable import Detour

final class JournalPhotosTests: XCTestCase {
    private var root: URL!
    private var previousRoot: URL!

    override func setUpWithError() throws {
        previousRoot = JournalPhotos.storageRoot
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("detour-journal-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        JournalPhotos.storageRoot = root
    }

    override func tearDownWithError() throws {
        JournalPhotos.storageRoot = previousRoot
        try? FileManager.default.removeItem(at: root)
    }

    func testSaveLoadReplaceAndRemove() throws {
        let user = "11111111-1111-4111-8111-111111111111"
        let memory = "22222222-2222-4222-8222-222222222222"
        try JournalPhotos.save(userId: user, memoryId: memory, imageData: solidImage(color: .red, size: 80))
        XCTAssertTrue(JournalPhotos.hasPhoto(userId: user, memoryId: memory))
        XCTAssertNotNil(JournalPhotos.loadImage(userId: user, memoryId: memory))

        try JournalPhotos.save(userId: user, memoryId: memory, imageData: solidImage(color: .blue, size: 120))
        let replaced = try XCTUnwrap(JournalPhotos.loadData(userId: user, memoryId: memory))
        XCTAssertFalse(replaced.isEmpty)

        try JournalPhotos.remove(userId: user, memoryId: memory)
        XCTAssertFalse(JournalPhotos.hasPhoto(userId: user, memoryId: memory))
        XCTAssertNil(JournalPhotos.loadImage(userId: user, memoryId: memory))
    }

    func testUnreadablePhotoFailsThenRetrySucceeds() throws {
        let user = "11111111-1111-4111-8111-111111111111"
        let memory = "22222222-2222-4222-8222-222222222222"
        XCTAssertThrowsError(
            try JournalPhotos.save(userId: user, memoryId: memory, imageData: Data("not-an-image".utf8))
        ) { error in
            XCTAssertEqual(error as? JournalPhotoError, .unreadable)
        }
        XCTAssertFalse(JournalPhotos.hasPhoto(userId: user, memoryId: memory))

        try JournalPhotos.save(userId: user, memoryId: memory, imageData: solidImage(color: .green, size: 64))
        XCTAssertTrue(JournalPhotos.hasPhoto(userId: user, memoryId: memory))
    }

    func testAccountIsolationAndPurge() throws {
        let alex = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
        let sam = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        let memory = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
        try JournalPhotos.save(userId: alex, memoryId: memory, imageData: solidImage(color: .red, size: 48))
        try JournalPhotos.save(userId: sam, memoryId: memory, imageData: solidImage(color: .blue, size: 48))

        XCTAssertNotNil(JournalPhotos.loadData(userId: alex, memoryId: memory))
        XCTAssertNotNil(JournalPhotos.loadData(userId: sam, memoryId: memory))
        XCTAssertNotEqual(
            JournalPhotos.loadData(userId: alex, memoryId: memory),
            JournalPhotos.loadData(userId: sam, memoryId: memory)
        )

        try JournalPhotos.purge(userId: alex)
        XCTAssertNil(JournalPhotos.loadData(userId: alex, memoryId: memory))
        XCTAssertNotNil(JournalPhotos.loadData(userId: sam, memoryId: memory))
    }

    func testSanitizedJPEGStripsGPSAndResizes() throws {
        let original = try jpegWithGPS(width: 2000, height: 1200)
        XCTAssertTrue(JournalPhotoMetadata.hasGPSOrSensitiveEXIF(original))

        let sanitized = try JournalPhotos.sanitizedJPEG(from: original)
        XCTAssertFalse(JournalPhotoMetadata.hasGPSOrSensitiveEXIF(sanitized))

        let image = try XCTUnwrap(UIImage(data: sanitized))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height), JournalPhotos.maxLongEdge)
    }

    func testSavedFileIsExcludedFromBackup() throws {
        let user = "11111111-1111-4111-8111-111111111111"
        let memory = "22222222-2222-4222-8222-222222222222"
        try JournalPhotos.save(userId: user, memoryId: memory, imageData: solidImage(color: .black, size: 32))
        let url = try JournalPhotos.fileURL(userId: user, memoryId: memory, createDirectory: false)
        let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
    }

    func testRejectsPathTraversalIdentifiers() {
        XCTAssertThrowsError(
            try JournalPhotos.save(userId: "../alex", memoryId: "memory", imageData: solidImage(color: .red, size: 16))
        )
    }

    private func solidImage(color: UIColor, size: CGFloat) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        let image = renderer.image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    private func jpegWithGPS(width: Int, height: Int) throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let image = renderer.image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let data = NSMutableData()
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        )
        let properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.8719,
                kCGImagePropertyGPSLongitude: 122.2585
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "DetourTest"
            ]
        ]
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
