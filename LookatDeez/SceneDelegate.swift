//
//  SceneDelegate.swift
//  LookatDeez
//
//  Created by Phelps Merrell on 8/28/25.
//

import UIKit
import CloudKit
import CoreData

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    func scene(_ scene: UIScene,
               userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {

        let pc = PersistenceControllerCK.shared
        
        // Find the SHARED store specifically (not the private one)
        guard let sharedStore = pc.container.persistentStoreCoordinator.persistentStores.first(where: { store in
            store.url?.lastPathComponent.contains("Shared") ?? false
        }) else {
            NSLog("❌ CK Accept: no shared store found")
            return
        }

        NSLog("🔄 CK Accept: Processing share from \(metadata.share.owner.userIdentity.nameComponents?.formatted() ?? "Unknown")")
        
        // Accept the share invitation into the SHARED store
        pc.container.acceptShareInvitations(from: [metadata], into: sharedStore) { objectIDs, error in
            if let error = error {
                NSLog("❌ CK Accept failed: \(error)")
                
                // Show user-friendly error
                DispatchQueue.main.async {
                    if let windowScene = scene as? UIWindowScene,
                       let window = windowScene.keyWindow,
                       let rootVC = window.rootViewController {
                        let alert = UIAlertController(
                            title: "Unable to Join Playlist",
                            message: "There was an error accepting the shared playlist. Please try again.",
                            preferredStyle: .alert
                        )
                        alert.addAction(UIAlertAction(title: "OK", style: .default))
                        rootVC.present(alert, animated: true)
                    }
                }
            } else {
                NSLog("✅ CK Accept OK, imported: \(objectIDs?.count ?? 0) objects")
                
                // Force immediate sync to SwiftData
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: .NSPersistentStoreRemoteChange, object: nil
                    )
                    
                    // Show success message
                    if let windowScene = scene as? UIWindowScene,
                       let window = windowScene.keyWindow,
                       let rootVC = window.rootViewController {
                        let alert = UIAlertController(
                            title: "Playlist Added!",
                            message: "The shared playlist has been added to your library.",
                            preferredStyle: .alert
                        )
                        alert.addAction(UIAlertAction(title: "View Playlists", style: .default) { _ in
                            // Navigate to playlist menu if needed
                            NotificationCenter.default.post(
                                name: NSNotification.Name("NavigateToPlaylists"), object: nil
                            )
                        })
                        rootVC.present(alert, animated: true)
                    }
                }
            }
        }
    }
}
