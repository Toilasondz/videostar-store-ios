import Foundation
import SwiftUI
import UIKit

enum CodeCategory: String, CaseIterable, Identifiable, Codable {
    case cube = "Cube"
    case wall = "Wall"
    case textCode = "Code chữ"
    case bg = "Bg"
    case vspack = "VSPack"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cube: return "cube.transparent"
        case .wall: return "square.grid.3x3.fill"
        case .textCode: return "textformat.abc"
        case .bg: return "photo.fill"
        case .vspack: return "shippingbox.fill"
        }
    }

    var badgeTint: Color {
        switch self {
        case .cube: return Color(red: 0.369, green: 0.784, blue: 1.000)
        case .wall: return Color(red: 0.45, green: 0.68, blue: 1.00)
        case .textCode: return Color(red: 1.00, green: 0.56, blue: 0.78)
        case .bg: return Color(red: 0.66, green: 0.60, blue: 1.00)
        case .vspack: return Color(red: 0.32, green: 0.88, blue: 0.72)
        }
    }
}

enum PackMediaKind: String, Codable, Hashable {
    case image = "image"
    case video = "video"
    case file = "file"

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "gif", "heic", "heif", "bmp", "avif", "tif", "tiff"
    ]
    private static let videoExtensions: Set<String> = [
        "mp4", "mov", "m4v", "webm", "mkv", "avi", "3gp"
    ]

    static func extractExtension(from text: String) -> String {
        let clean = text.components(separatedBy: "?").first?.components(separatedBy: "#").first ?? text
        let last = (clean as NSString).lastPathComponent
        let ext = (last as NSString).pathExtension.lowercased()
        return ext
    }

    static func isImageFilename(_ name: String) -> Bool {
        imageExtensions.contains(extractExtension(from: name))
    }

    static func isVideoFilename(_ name: String) -> Bool {
        videoExtensions.contains(extractExtension(from: name))
    }

    static func detect(url: String, filename: String = "", explicit: String? = nil) -> PackMediaKind {
        let extName = extractExtension(from: filename)
        let extURL = extractExtension(from: url)
        let ext = !extName.isEmpty ? extName : extURL

        if imageExtensions.contains(ext) { return .image }
        if videoExtensions.contains(ext) { return .video }

        if let exp = explicit, let parsed = PackMediaKind(rawValue: exp) {
            return parsed
        }
        return .file
    }
}

struct PackMediaItem: Identifiable, Codable, Hashable {
    let url: String
    let filename: String
    let kind: PackMediaKind

    var id: String { "\(kind.rawValue)_\(url)" }

    enum CodingKeys: String, CodingKey {
        case url, filename, kind
    }

    init(url: String, filename: String, kind: PackMediaKind) {
        self.url = url
        self.filename = filename
        self.kind = kind
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawURL = (try? c.decode(String.self, forKey: .url)) ?? ""
        let fallbackName = (rawURL.components(separatedBy: "?").first as NSString?)?.lastPathComponent ?? "code_item"
        let rawName = (try? c.decode(String.self, forKey: .filename)) ?? fallbackName
        let rawKind = try? c.decode(String.self, forKey: .kind)

        self.url = rawURL
        self.filename = rawName.isEmpty ? fallbackName : rawName
        self.kind = PackMediaKind.detect(url: rawURL, filename: self.filename, explicit: rawKind)
    }
}

struct CodePack: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var category: String
    var author: String
    var sampleVideo: String?
    var items: [PackMediaItem]
    var images: [String]
    var status: String
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, category, author, sampleVideo, items, images, status, createdAt
    }

    init(
        id: String,
        name: String,
        category: String,
        author: String,
        sampleVideo: String?,
        items: [PackMediaItem],
        images: [String],
        status: String,
        createdAt: String
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.author = author
        self.sampleVideo = sampleVideo
        self.items = items
        self.images = images
        self.status = status
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        name = (try? c.decode(String.self, forKey: .name)) ?? "Untitled"
        let decodedCategory = (try? c.decode(String.self, forKey: .category)) ?? "Cube"
        category = decodedCategory
        author = (try? c.decode(String.self, forKey: .author)) ?? "hson x pon"

        if let sv = try? c.decode(String.self, forKey: .sampleVideo), !sv.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sampleVideo = sv.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            sampleVideo = nil
        }

        let rawImages = (try? c.decode([String].self, forKey: .images)) ?? []
        if let decodedItems = try? c.decode([PackMediaItem].self, forKey: .items), !decodedItems.isEmpty {
            items = decodedItems.filter { !$0.url.isEmpty }
        } else {
            items = rawImages.enumerated().compactMap { idx, u in
                let trimmed = u.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return nil }
                let fn = (trimmed.components(separatedBy: "?").first as NSString?)?.lastPathComponent ?? "item_\(idx + 1)"
                let detected: PackMediaKind
                if decodedCategory == CodeCategory.vspack.rawValue && !PackMediaKind.isImageFilename(trimmed) {
                    detected = .file
                } else {
                    detected = PackMediaKind.detect(url: trimmed, filename: fn)
                }
                return PackMediaItem(url: trimmed, filename: fn, kind: detected)
            }
        }

        images = items.map { $0.url }
        status = (try? c.decode(String.self, forKey: .status)) ?? "approved"
        createdAt = (try? c.decode(String.self, forKey: .createdAt)) ?? ""
    }

    var resolvedCategory: CodeCategory {
        CodeCategory(rawValue: category) ?? .cube
    }

    var firstPreviewImageURL: String? {
        items.first(where: { $0.kind == .image })?.url
    }

    var firstPreviewVideoURL: String? {
        if let sv = sampleVideo, !sv.isEmpty { return sv }
        return items.first(where: { $0.kind == .video })?.url
    }
}

struct UploadDraftItem: Identifiable {
    let id = UUID()
    let filename: String
    let mimeType: String
    let kind: PackMediaKind
    let data: Data
    let previewImage: UIImage?
    let localVideoURL: URL?
}
