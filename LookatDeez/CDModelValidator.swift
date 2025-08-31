//
//  CDModelValidator.swift
//  LookatDeez
//
//  Created by Phelps Merrell on 8/28/25.
//

import CoreData

enum CDModelValidator {

    static func dumpModel(_ container: NSPersistentContainer) {
        let model = container.managedObjectModel
        print("📐 Core Data model snapshot:")
        for entity in model.entitiesByName.keys.sorted() {
            if let e = model.entitiesByName[entity] {
                let attrs = (e.attributesByName.keys.sorted()).joined(separator: ", ")
                let rels  = (e.relationshipsByName.keys.sorted()).joined(separator: ", ")
                print("  • \(entity)")
                print("      attributes: [\(attrs)]")
                print("      relations : [\(rels)]")
            }
        }
    }

    /// Minimal sanity checks to catch the wrong model being loaded.
    static func assertMatchesBridge(_ container: NSPersistentContainer) {
        let names = Set(container.managedObjectModel.entitiesByName.keys)
        // We expect ONLY the Core Data mirror entities (with CD suffix).
        let mustHave: Set<String> = ["PlaylistCD", "PlaylistItemCD"]
        let mustNotHave: Set<String> = ["Playlist", "PlaylistItem"]

        if !mustHave.isSubset(of: names) {
            print("⚠️ CDModelValidator: Missing expected entities \(mustHave.subtracting(names))")
        }
        let bad = names.intersection(mustNotHave)
        if !bad.isEmpty {
            print("❌ CDModelValidator: Found unexpected entities (likely the wrong model): \(bad)")
        }
    }
}
