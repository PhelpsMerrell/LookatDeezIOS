// LookatDeezApp.swift
import SwiftUI
import SwiftData
import CloudKit
import CoreData

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
    ) {
        let pc = PersistenceControllerCK.shared
        guard let store = pc.container.persistentStoreCoordinator.persistentStores.first else {
            NSLog("Accept share: no persistent store")
            return
        }
        // NOTE: completion has TWO params: (Set<NSManagedObjectID>?, Error?)
        pc.container.acceptShareInvitations(from: [cloudKitShareMetadata], into: store) { _, error in
            if let error = error {
                NSLog("Accept share failed: \(error)")
            } else {
                NSLog("✅ Accepted CloudKit share")
            }
        }
    }
}

@main
struct LookatDeezApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // SwiftData container (explicitly local-only; no CloudKit)
    private var container: ModelContainer!

    
        init() {
            NSLog("🚀 LookatDeezApp starting…")

            // Bring up Core Data + CK first (unchanged)
            _ = PersistenceControllerCK.shared

            // SwiftData: local only, in your App Group
            do {
                let cfg = ModelConfiguration(
                  "Local",
                  groupContainer: .identifier("group.com.yourco.lookatdeez"),
                  cloudKitDatabase: .none
                )
                container = try ModelContainer(for: Playlist.self, PlaylistItem.self, configurations: cfg)

                // (Optional) log where SwiftData put the file
                if let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.yourco.lookatdeez") {
                    let guess = base.appendingPathComponent("Library/Application Support/SwiftData.store")
                    NSLog("🔎 Expecting SwiftData store near: \(guess.path)")
                }
                NSLog("✅ SwiftData local container ready")
            } catch {
                NSLog("❌ SwiftData container failed: \(String(describing: error))")
                let schema = Schema([Playlist.self, PlaylistItem.self])
                let conf   = ModelConfiguration(isStoredInMemoryOnly: true)
                container  = try? ModelContainer(for: schema, configurations: [conf])
            }
        }
    

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                ContentView()
                    // Bridge Core Data remote changes → SwiftData (observer is a lightweight View)
                    .overlay(CloudBridgeObserver())
            }
            .modelContainer(container) // safe: container is set in init()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                processInbox(context: container.mainContext)
                writePlaylistIndex(context: container.mainContext)
            }
        }
    }
}
