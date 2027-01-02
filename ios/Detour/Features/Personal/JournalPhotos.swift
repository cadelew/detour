import Foundation
import ImageIO
import UIKit

enum JournalPhotoError: LocalizedError, Equatable {
    case unreadable
    case encodeFailed
    case writeFailed
    case invalidIdentifier

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "That photo couldn't be read. Choose another image."
        case .encodeFailed:
            return "The photo couldn't be prepared for private storage."
        case .writeFailed:
            return "The photo couldn't be saved on this device."
        case .invalidIdentifier:
            return "This memory can't store a photo."
        }
    }
}

enum JournalPhotos {
    static let maxLongEdge: CGFloat = 1440
    static let jpegQuality: CGFloat = 0.82

    /// Tests may point storage at a temporary directory. Production uses Application Support.
    static var storageRoot: URL = defaultRoot()

    static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base
            .appendingPathComponent("Detour", isDirectory: true)
            .appendingPathComponent("Journal", isDirectory: true)
    }

    static func purge(userId: String) throws {
        let directory = try userDirectory(userId: userId, create: false)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory) else {
            return
        }
        defer { JournalThumbnails.clear() }
        try FileManager.default.removeItem(at: directory)
    }

    static func save(userId: String, memoryId: String, imageData: Data) throws {
        let jpeg = try sanitizedJPEG(from: imageData)
        let url = try fileURL(userId: userId, memoryId: memoryId, createDirectory: true)
        do {
            try jpeg.write(to: url, options: [.atomic, .completeFileProtection])
        } catch {
            throw JournalPhotoError.writeFailed
        }
        JournalThumbnails.clear()
        try excludeFromBackup(url)
        try excludeFromBackup(url.deletingLastPathComponent())
    }

    static func loadData(userId: String, memoryId: String) -> Data? {
        guard let url = try? fileURL(userId: userId, memoryId: memoryId, createDirectory: false) else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    static func loadImage(userId: String, memoryId: String) -> UIImage? {
        guard let data = loadData(userId: userId, memoryId: memoryId) else { return nil }
        return UIImage(data: data)
    }

    static func hasPhoto(userId: String, memoryId: String) -> Bool {
        guard let url = try? fileURL(userId: userId, memoryId: memoryId, createDirectory: false) else {
            return false
        }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func remove(userId: String, memoryId: String) throws {
        let url = try fileURL(userId: userId, memoryId: memoryId, createDirectory: false)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        defer { JournalThumbnails.clear() }
        try FileManager.default.removeItem(at: url)
    }

    static func sanitizedJPEG(from data: Data, maxLongEdge: CGFloat = maxLongEdge) throws -> Data {
        guard let image = UIImage(data: data) else {
            throw JournalPhotoError.unreadable
        }
        let rendered = redraw(image, maxLongEdge: maxLongEdge)
        guard let jpeg = rendered.jpegData(compressionQuality: jpegQuality) else {
            throw JournalPhotoError.encodeFailed
        }
        return jpeg
    }

    static func fileURL(userId: String, memoryId: String, createDirectory: Bool) throws -> URL {
        guard isSafeIdentifier(userId), isSafeIdentifier(memoryId) else {
            throw JournalPhotoError.invalidIdentifier
        }
        let directory = try userDirectory(userId: userId, create: createDirectory)
        return directory.appendingPathComponent("\(memoryId).jpg", isDirectory: false)
    }

    private static func userDirectory(userId: String, create: Bool) throws -> URL {
        guard isSafeIdentifier(userId) else {
            throw JournalPhotoError.invalidIdentifier
        }
        let directory = storageRoot.appendingPathComponent(userId, isDirectory: true)
        if create {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try excludeFromBackup(storageRoot)
            try excludeFromBackup(directory)
            try applyProtection(directory)
        }
        return directory
    }

    private static func isSafeIdentifier(_ value: String) -> Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        return !value.isEmpty && value.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func redraw(_ image: UIImage, maxLongEdge: CGFloat) -> UIImage {
        let size = image.size
        let longEdge = max(size.width, size.height)
        let scale = longEdge > maxLongEdge && longEdge > 0 ? maxLongEdge / longEdge : 1
        let target = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    private static func excludeFromBackup(_ url: URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try mutable.setResourceValues(values)
    }

    private static func applyProtection(_ url: URL) throws {
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: url.path
        )
    }
}

/// Downsized copies of journal photos, held in memory only and decoded off the main actor.
enum JournalThumbnails {
    private static let cache = NSCache<NSString, UIImage>()
    private static let lock = NSLock()
    /// Bumped by every clear, so a decode that started before one isn't kept.
    private static var generation = 0
    private static var owner = ""

    static func load(userId: String, memoryId: String, maxPixel: CGFloat) async -> UIImage? {
        let key = "\(userId)/\(memoryId)/\(Int(maxPixel))" as NSString
        let (cached, started) = lock.withLock {
            // One account's pictures never stay around for the next.
            if owner != userId {
                reset()
                owner = userId
            }
            return (cache.object(forKey: key), generation)
        }
        if let cached { return cached }
        let image = await Task.detached(priority: .userInitiated) {
            decode(userId: userId, memoryId: memoryId, maxPixel: maxPixel)
        }.value
        return lock.withLock {
            guard started == generation else { return nil }
            if let image { cache.setObject(image, forKey: key) }
            return image
        }
    }

    static func clear() {
        lock.withLock { reset() }
    }

    private static func reset() {
        generation += 1
        cache.removeAllObjects()
    }

    private static func decode(userId: String, memoryId: String, maxPixel: CGFloat) -> UIImage? {
        guard let data = JournalPhotos.loadData(userId: userId, memoryId: memoryId),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

enum JournalPhotoMetadata {
    static func hasGPSOrSensitiveEXIF(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return false
        }
        if properties[kCGImagePropertyGPSDictionary] != nil { return true }
        if let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
           exif[kCGImagePropertyExifDateTimeOriginal] != nil {
            return true
        }
        if let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
           tiff[kCGImagePropertyTIFFMake] != nil || tiff[kCGImagePropertyTIFFModel] != nil {
            return true
        }
        return false
    }
}
