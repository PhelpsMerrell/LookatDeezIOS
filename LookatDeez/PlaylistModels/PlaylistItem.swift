import SwiftData
import Foundation

@Model
final class PlaylistItem: Identifiable, Equatable {
    var id: UUID
    var isWatched: Bool
    var watchedAt: Date?
    var playCount: Int
    var label: String
    var videoURL: URL
    var orderIndex: Int
    var playlist: Playlist?   // optional backref

    init(id: UUID = UUID(),
         label: String,
         videoURL: URL,
         orderIndex: Int,
         playlist: Playlist? = nil) {
        self.id = id
        self.label = label
        self.videoURL = videoURL
        self.orderIndex = orderIndex
        self.playlist = playlist
        self.isWatched = false
        self.watchedAt = nil
        self.playCount = 0
    }

    static func == (lhs: PlaylistItem, rhs: PlaylistItem) -> Bool { lhs.id == rhs.id }
}
