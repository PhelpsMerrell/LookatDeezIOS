// SwiftDataBridge.swift
// LookatDeez

import Foundation
import CoreData
import SwiftData

// MARK: SwiftData -> Core Data (mirror before sharing)
enum SD2CD {
    static func upsertPlaylistCD(from s: Playlist, in ctx: NSManagedObjectContext) throws -> PlaylistCD {
        // Requires Core Data entities: PlaylistCD, PlaylistItemCD (Codegen: Class Definition)
        let req: NSFetchRequest<PlaylistCD> = PlaylistCD.fetchRequest()
        req.fetchLimit = 1
        req.predicate = NSPredicate(format: "id == %@", s.id as CVarArg)

        let cd = try ctx.fetch(req).first ?? PlaylistCD(context: ctx)

        // Scalars
        cd.id        = s.id
        cd.title     = s.title
        cd.createdAt = s.createdAt
        cd.updatedAt = s.updatedAt

        // Background appearance
        cd.bgKindRaw    = s.bgKind.rawValue                // String in CD
        cd.bgColorData  = try? JSONEncoder().encode(s.bgColor)  // Binary Data (Allows external)
        cd.bgImageData  = s.bgImageData

        // Items: upsert by id
        let existing = (cd.items as? Set<PlaylistItemCD>) ?? []
        var byId: [UUID: PlaylistItemCD] = Dictionary(uniqueKeysWithValues:
            existing.compactMap { e in
                guard let id = e.id else { return nil }
                return (id, e)
            }
        )

        for it in s.items {
            let m = byId[it.id] ?? PlaylistItemCD(context: ctx)
            m.id         = it.id
            m.label      = it.label
            m.url        = it.videoURL.absoluteString
            m.orderIndex = Int32(it.orderIndex)
            m.isWatched  = it.isWatched
            m.watchedAt  = it.watchedAt
            m.playCount  = Int32(it.playCount)
            m.playlist   = cd
            byId.removeValue(forKey: it.id)
        }

        // Remove orphans
        for orphan in byId.values { ctx.delete(orphan) }

        return cd
    }
}

// MARK: Core Data -> SwiftData (if you need to import changes from CK)
enum CD2SD {
    static func upsertSwiftDataPlaylist(from cd: PlaylistCD, in sctx: ModelContext) {
        guard let cdId = cd.id else { return }

        let req = FetchDescriptor<Playlist>(predicate: #Predicate { $0.id == cdId })
        let existing = (try? sctx.fetch(req))?.first

        let p = existing ?? Playlist(title: cd.title ?? "Untitled")
        p.id        = cdId
        p.title     = cd.title ?? "Untitled"
        p.createdAt = cd.createdAt ?? Date()
        p.updatedAt = cd.updatedAt ?? Date()

        // Background
        if let raw = cd.bgKindRaw, let kind = PlaylistBackgroundKind(rawValue: raw) {
            p.bgKind = kind
        } else {
            p.bgKind = .none
        }
        if let colorData = cd.bgColorData,
           let rgba = try? JSONDecoder().decode(RGBAColor.self, from: colorData) {
            p.bgColor = rgba
        } else {
            p.bgColor = nil
        }
        p.bgImageData = cd.bgImageData

        // Items (sorted)
        let cdItems = ((cd.items as? Set<PlaylistItemCD>) ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }

        p.items.removeAll()
        for ci in cdItems {
            guard let id = ci.id,
                  let urlString = ci.url,
                  let url = URL(string: urlString) else { continue }

            let it = PlaylistItem(label: ci.label ?? "",
                                  videoURL: url,
                                  orderIndex: Int(ci.orderIndex),
                                  playlist: p)
            it.id        = id
            it.isWatched = ci.isWatched
            it.watchedAt = ci.watchedAt
            it.playCount = Int(ci.playCount)
            p.items.append(it)
        }

        if existing == nil { sctx.insert(p) }
    }
}
