import SwiftUI
import SwiftData
import UIKit
import CoreData

// MARK: - Files export helper (kept here for convenience)
struct FolderExportPicker: UIViewControllerRepresentable {
    let urls: [URL]            // directories or files to export
    let onDone: (() -> Void)?  // optional

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        vc.allowsMultipleSelection = false
        vc.shouldShowFileExtensions = true
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onDone: (() -> Void)?
        init(onDone: (() -> Void)?) { self.onDone = onDone }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { onDone?() }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onDone?() }
    }
}

struct PlaylistMenu: View {
    @Environment(\.modelContext) private var context
    @Environment(\.concentricRadii) private var R

    @Query(sort: \Playlist.updatedAt, order: .reverse) private var localPlaylists: [Playlist]
    @State private var sharedPlaylists: [Playlist] = []
    @State private var isLoadingShared = false

    @State private var addSheetShowing = false
    @State private var showExport = false

    // Persisted color (JSON-encoded RGBAColor)
    @AppStorage("playlistMenuBgColor_v1") private var bgColorData: Data = Data()
    @State private var bgColor: RGBAColor? = nil

    // Combined playlists (local + shared)
    private var allPlaylists: [Playlist] {
        let combined = localPlaylists + sharedPlaylists
        return combined.sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        ZStack {
            (bgColor?.color ?? Color(.systemBackground))
                .ignoresSafeArea()

            Group {
                if allPlaylists.isEmpty {
                    VStack(spacing: 16) {
                        if isLoadingShared {
                            ProgressView("Loading shared playlists...")
                        } else {
                            ContentUnavailableView(
                                "No Playlists Yet",
                                systemImage: "music.note.list",
                                description: Text("Tap the '+' to create your first list or wait for shared playlists to sync.")
                            )
                        }
                    }
                    .padding(.top, 12)
                } else {
                    List {
                        ForEach(allPlaylists) { playlist in
                            NavigationLink(value: playlist.id) {
                                VStack(alignment: .leading, spacing: 4) {
                                    PlaylistCard(playlist: playlist)
                                    if sharedPlaylists.contains(where: { $0.id == playlist.id }) {
                                        HStack {
                                            Image(systemName: "person.2")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            Text("Shared")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: R.md, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(.init(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                        .onDelete(perform: deletePlaylists)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .navigationDestination(for: UUID.self) { id in
                        PlaylistEditor(playlistId: id)
                    }
                    .refreshable {
                        await loadSharedPlaylists()
                    }
                }
            }
        }
        .navigationTitle("Playlists")
        .tint(.primary)

        // Bottom bar: color + add
        .safeAreaInset(edge: .bottom) {
            HStack {
                // Left: Color picker icon (persists)
                ColorPicker("",
                    selection: Binding(
                        get: { bgColor?.color ?? .blue },
                        set: { newColor in bgColor = RGBAColor(newColor) }
                    ),
                    supportsOpacity: true
                )
                .labelsHidden()

                Spacer()

                // Right: add playlist pill (icon only)
                ConcentricPillButton(systemName: "plus", radius: R.sm) {
                    addSheetShowing = true
                }
                .accessibilityLabel("New Playlist")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.regularMaterial)
            .overlay(Divider(), alignment: .top)
        }

        // Add playlist sheet
        .sheet(isPresented: $addSheetShowing) {
            ConcentricModalContainer(radius: R.lg) {
                PlaylistAdd()
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }

        // Load shared playlists on appear
        .task {
            loadBgColor()
            await loadSharedPlaylists()
        }
        .onChange(of: bgColor) { _, _ in saveBgColor() }
    }

    // MARK: - Shared Playlists Loading
    @MainActor
    private func loadSharedPlaylists() async {
        isLoadingShared = true
        defer { isLoadingShared = false }
        
        let cdContext = PersistenceControllerCK.shared.container.viewContext
        
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            cdContext.perform {
                do {
                    let request = NSFetchRequest<PlaylistCD>(entityName: "PlaylistCD")
                    let cdPlaylists = try cdContext.fetch(request)
                    
                    NSLog("Found \(cdPlaylists.count) Core Data playlists")
                    
                    // Filter for playlists from shared store
                    let sharedCDPlaylists = cdPlaylists.filter { playlist in
                        guard let store = playlist.objectID.persistentStore else {
                            return false
                        }
                        let isSharedStore = store.url?.lastPathComponent == "CloudKit-Shared.store"
                        let storeFileName = store.url?.lastPathComponent ?? "unknown"
                        NSLog("Playlist '\(playlist.title ?? "untitled")' in store: \(storeFileName), isShared: \(isSharedStore)")
                        return isSharedStore
                    }
                    
                    NSLog("Found \(sharedCDPlaylists.count) shared playlists")
                    
                    // Convert to SwiftData playlists for display
                    DispatchQueue.main.async {
                        var convertedPlaylists: [Playlist] = []
                        
                        for cdPlaylist in sharedCDPlaylists {
                            // Check if we already have this playlist in SwiftData
                            if let existingIndex = self.sharedPlaylists.firstIndex(where: { $0.id == cdPlaylist.id }) {
                                // Update existing
                                let existing = self.sharedPlaylists[existingIndex]
                                self.updatePlaylistFromCD(existing, from: cdPlaylist)
                                convertedPlaylists.append(existing)
                            } else {
                                // Create new SwiftData playlist for display (don't insert into context)
                                let newPlaylist = self.createDisplayPlaylistFromCD(cdPlaylist)
                                convertedPlaylists.append(newPlaylist)
                            }
                        }
                        
                        self.sharedPlaylists = convertedPlaylists
                        NSLog("Updated shared playlists: \(convertedPlaylists.count)")
                        continuation.resume()
                    }
                    
                } catch {
                    NSLog("Failed to load shared playlists: \(error)")
                    DispatchQueue.main.async {
                        continuation.resume()
                    }
                }
            }
        }
    }
    
    private func updatePlaylistFromCD(_ playlist: Playlist, from cdPlaylist: PlaylistCD) {
        playlist.title = cdPlaylist.title ?? "Untitled"
        playlist.updatedAt = cdPlaylist.updatedAt ?? Date()
        playlist.createdAt = cdPlaylist.createdAt ?? Date()
        
        // Update background
        if let raw = cdPlaylist.bgKindRaw, let kind = PlaylistBackgroundKind(rawValue: raw) {
            playlist.bgKind = kind
        }
        if let colorData = cdPlaylist.bgColorData,
           let rgba = try? JSONDecoder().decode(RGBAColor.self, from: colorData) {
            playlist.bgColor = rgba
        }
        playlist.bgImageData = cdPlaylist.bgImageData
        
        // Update items
        let cdItems = ((cdPlaylist.items as? Set<PlaylistItemCD>) ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }
        
        playlist.items.removeAll()
        for cdItem in cdItems {
            guard let id = cdItem.id,
                  let urlString = cdItem.url,
                  let url = URL(string: urlString) else { continue }
            
            let item = PlaylistItem(
                label: cdItem.label ?? "",
                videoURL: url,
                orderIndex: Int(cdItem.orderIndex),
                playlist: playlist
            )
            item.id = id
            item.isWatched = cdItem.isWatched
            item.watchedAt = cdItem.watchedAt
            item.playCount = Int(cdItem.playCount)
            playlist.items.append(item)
        }
    }
    
    private func createDisplayPlaylistFromCD(_ cdPlaylist: PlaylistCD) -> Playlist {
        let playlist = Playlist(title: cdPlaylist.title ?? "Untitled")
        playlist.id = cdPlaylist.id ?? UUID()
        playlist.createdAt = cdPlaylist.createdAt ?? Date()
        playlist.updatedAt = cdPlaylist.updatedAt ?? Date()
        
        // Background
        if let raw = cdPlaylist.bgKindRaw, let kind = PlaylistBackgroundKind(rawValue: raw) {
            playlist.bgKind = kind
        }
        if let colorData = cdPlaylist.bgColorData,
           let rgba = try? JSONDecoder().decode(RGBAColor.self, from: colorData) {
            playlist.bgColor = rgba
        }
        playlist.bgImageData = cdPlaylist.bgImageData
        
        // Items
        let cdItems = ((cdPlaylist.items as? Set<PlaylistItemCD>) ?? [])
            .sorted { $0.orderIndex < $1.orderIndex }
        
        for cdItem in cdItems {
            guard let id = cdItem.id,
                  let urlString = cdItem.url,
                  let url = URL(string: urlString) else { continue }
            
            let item = PlaylistItem(
                label: cdItem.label ?? "",
                videoURL: url,
                orderIndex: Int(cdItem.orderIndex),
                playlist: playlist
            )
            item.id = id
            item.isWatched = cdItem.isWatched
            item.watchedAt = cdItem.watchedAt
            item.playCount = Int(cdItem.playCount)
            playlist.items.append(item)
        }
        
        return playlist
    }

    // MARK: - Paths / Export
    private func appGroupSupportFolder() -> URL? {
        guard let base = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) else { return nil }
        return base.appendingPathComponent("Library/Application Support", isDirectory: true)
    }

    // MARK: - Color persistence
    private func loadBgColor() {
        guard !bgColorData.isEmpty,
              let decoded = try? JSONDecoder().decode(RGBAColor.self, from: bgColorData) else {
            return
        }
        bgColor = decoded
    }

    private func saveBgColor() {
        if let c = bgColor, let data = try? JSONEncoder().encode(c) {
            bgColorData = data
        } else {
            bgColorData = Data()
        }
    }

    // MARK: - Data ops
    private func deletePlaylists(_ offsets: IndexSet) {
        for i in offsets {
            let playlistToDelete = allPlaylists[i]
            
            // Remove from appropriate array
            if let localIndex = localPlaylists.firstIndex(where: { $0.id == playlistToDelete.id }) {
                context.delete(localPlaylists[localIndex])
            } else if let sharedIndex = sharedPlaylists.firstIndex(where: { $0.id == playlistToDelete.id }) {
                // For shared playlists, just remove from our local array
                // (You might want to handle CloudKit share leaving here)
                sharedPlaylists.remove(at: sharedIndex)
            }
        }
        
        do {
            try context.save()
            writePlaylistIndex(context: context)
        } catch {
            print("Delete failed:", error)
        }
    }
}

#Preview {
    do {
        let container = try ModelContainer(for: Playlist.self, PlaylistItem.self)
        let ctx = container.mainContext

        var lists = try ctx.fetch(FetchDescriptor<Playlist>())
        if lists.isEmpty {
            let p1 = Playlist(title: "My Shorts")
            p1.items.append(
                PlaylistItem(label: "Cool vid",
                             videoURL: URL(string: "https://example.com/a")!,
                             orderIndex: 0,
                             playlist: p1)
            )
            let p2 = Playlist(title: "Music Vids")
            p2.items.append(
                PlaylistItem(label: "Track 1",
                             videoURL: URL(string: "https://example.com/b")!,
                             orderIndex: 0,
                             playlist: p2)
            )
            ctx.insert(p1); ctx.insert(p2)
            try ctx.save()
            lists = [p1, p2]
        }

        return ConcentricLayout { _, _ in
            NavigationStack { PlaylistMenu() }
                .modelContainer(container)
        }
    } catch {
        return NavigationStack { Text("Preview error: \(error.localizedDescription)") }
    }
}
