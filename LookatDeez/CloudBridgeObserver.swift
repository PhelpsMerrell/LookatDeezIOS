import SwiftUI
import CoreData
import SwiftData

struct CloudBridgeObserver: View {
    @Environment(\.modelContext) private var sCtx

    var body: some View {
        Color.clear
            .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)) { _ in
                importFromCoreDataToSwiftData()
            }
    }

    private func importFromCoreDataToSwiftData() {
        let cdCtx = PersistenceControllerCK.shared.container.viewContext

        // 1) Fetch Core Data on its queue
        cdCtx.perform {
            // Reset the context to ensure we get fresh data
            cdCtx.reset()
            
            let req: NSFetchRequest<PlaylistCD> = PlaylistCD.fetchRequest()
            // Include both owned and shared playlists
            req.includesPendingChanges = true
            
            guard let cds = try? cdCtx.fetch(req) else { 
                NSLog("⚠️ Bridge: Failed to fetch Core Data playlists")
                return 
            }
            
            NSLog("🔄 Bridge: Syncing \(cds.count) playlists from Core Data to SwiftData")

            // 2) Hop to main to touch SwiftData context
            Task { @MainActor in
                for cd in cds {
                    CD2SD.upsertSwiftDataPlaylist(from: cd, in: sCtx)
                }
                do { 
                    try sCtx.save()
                    NSLog("✅ Bridge: SwiftData sync complete")
                } catch {
                    NSLog("⚠️ Bridge: SwiftData save failed: \(error)")
                }
            }
        }
    }
}
