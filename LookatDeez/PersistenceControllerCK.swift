import CoreData
import CloudKit

final class PersistenceControllerCK {
    static let shared = PersistenceControllerCK()

    let container: NSPersistentCloudKitContainer

    private init() {
        print("🚀 LookatDeezApp starting…")

        // 1) Load the compiled model
        guard
            let modelURL = Bundle.main.url(forResource: "CDModels", withExtension: "momd"),
            let model    = NSManagedObjectModel(contentsOf: modelURL)
        else { fatalError("❌ Could not load CDModels.momd") }

        container = NSPersistentCloudKitContainer(name: "CDModels", managedObjectModel: model)
        print("✅ Loaded model: CDModels.momd")

        // 2) App Group base
        guard let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.yourco.lookatdeez"
        ) else { fatalError("❌ App Group containerURL nil") }

        // 3) Build TWO descriptions: private + shared
        //    (Apple’s recommended pattern for CK sharing)
        let support = groupURL
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")

        // Private store (your own data)
        let privateURL = support.appendingPathComponent("CloudKit.store")
        let privateDesc = NSPersistentStoreDescription(url: privateURL)
        let privateOpts = NSPersistentCloudKitContainerOptions(containerIdentifier: "iCloud.lookatdeezdb")
        privateOpts.databaseScope = .private    // ← important (explicit)
        privateDesc.cloudKitContainerOptions = privateOpts

        // Shared store (incoming shares you accept)
        let sharedURL = support.appendingPathComponent("CloudKit-Shared.store")
        let sharedDesc = NSPersistentStoreDescription(url: sharedURL)
        let sharedOpts = NSPersistentCloudKitContainerOptions(containerIdentifier: "iCloud.lookatdeezdb")
        sharedOpts.databaseScope = .shared      // ← critical
        sharedDesc.cloudKitContainerOptions = sharedOpts

        // Common options
        for d in [privateDesc, sharedDesc] {
            d.setOption(true as NSNumber, forKey: NSMigratePersistentStoresAutomaticallyOption)
            d.setOption(true as NSNumber, forKey: NSInferMappingModelAutomaticallyOption)
            d.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            d.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        }

        // 4) Use *both* descriptions
        container.persistentStoreDescriptions = [privateDesc, sharedDesc]
        print("🧾 Store descriptions now:", container.persistentStoreDescriptions.map { $0.url?.lastPathComponent ?? "nil" })

        // 5) Load both stores
        container.loadPersistentStores { desc, error in
            if let error = error {
                fatalError("❌ Unresolved error loading CK store: \(error)")
            }
            print("✅ Core Data CK store loaded:", desc.url?.lastPathComponent ?? "nil")
        }

        // Merge changes automatically
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyStoreTrumpMergePolicy

        // Optional: validate schema vs bridge (your helper)
        CDModelValidator.dumpModel(self.container)
        CDModelValidator.assertMatchesBridge(self.container)
    }
}
