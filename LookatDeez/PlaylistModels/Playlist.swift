import SwiftData
import Foundation
import SwiftUI
import UIKit

enum PlaylistBackgroundKind: String, Codable, CaseIterable, Identifiable {
    case none, color, photo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none:  return "None"
        case .color: return "Color"
        case .photo: return "Photo"
        }
    }
}

struct RGBAColor: Codable, Hashable {
    var r: Double, g: Double, b: Double, a: Double
    init(_ c: Color) {
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 0
        UIColor(c).getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        r = Double(rr); g = Double(gg); b = Double(bb); a = Double(aa)
    }
    var color: Color { Color(red: r, green: g, blue: b).opacity(a) }
}

@Model
final class Playlist: Identifiable, Equatable {
    var id: UUID
    var title: String

    // Store owners as Data (encoded [String])
    private var ownersData: Data? = nil
    var owners: [String] {
        get {
            guard let ownersData,
                  let decoded = try? JSONDecoder().decode([String].self, from: ownersData)
            else { return [] }
            return decoded
        }
        set {
            ownersData = try? JSONEncoder().encode(newValue)
        }
    }

    // Relationship
    var items: [PlaylistItem]

    var createdAt: Date
    var updatedAt: Date

    private var bgKindRaw: String
    var bgKind: PlaylistBackgroundKind {
        get { PlaylistBackgroundKind(rawValue: bgKindRaw) ?? .none }
        set { bgKindRaw = newValue.rawValue }
    }

    private var bgColorData: Data? = nil
    var bgColor: RGBAColor? {
        get { bgColorData.flatMap { try? JSONDecoder().decode(RGBAColor.self, from: $0) } }
        set { bgColorData = try? JSONEncoder().encode(newValue) }
    }

    @Attribute(.externalStorage)
    var bgImageData: Data? = nil

    init(id: UUID = UUID(), title: String) {
        self.id = id
        self.title = title
        self.items = []
        self.createdAt = Date()
        self.updatedAt = Date()
        self.bgKindRaw = PlaylistBackgroundKind.none.rawValue
        self.bgColorData = nil
        self.bgImageData = nil
        self.ownersData = try? JSONEncoder().encode([String]()) // empty array by default
    }

    static func == (lhs: Playlist, rhs: Playlist) -> Bool { lhs.id == rhs.id }
}
