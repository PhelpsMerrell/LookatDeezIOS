import UIKit
import CoreData
import CloudKit

enum SharePermission { case viewOnly, collaborate }

final class ShareManager: NSObject {
    static let shared = ShareManager()

    private let ckContainerID = "iCloud.lookatdeezdb"
    private var cdContainer: NSPersistentCloudKitContainer { PersistenceControllerCK.shared.container }
    private var cdContext: NSManagedObjectContext { cdContainer.viewContext }
    private var ckContainer: CKContainer { CKContainer(identifier: ckContainerID) }

    /// Present system UI to share a SwiftData playlist by mirroring it into Core Data (CloudKit) first.
    func presentShare(for playlist: Playlist, permission: SharePermission, from presenter: UIViewController) {
        NSLog("🔗 Share: begin for SD playlist \(playlist.id)")

        cdContext.perform { [weak self] in
            guard let self else { return }

            do {
                // 1) Mirror SwiftData → Core Data
                let rootCD = try SD2CD.upsertPlaylistCD(from: playlist, in: self.cdContext)
                try self.cdContext.save()
                NSLog("🔗 Share: mirrored to CD objectID=\(rootCD.objectID)")

                // 2) Check if already shared
                if let existingShare = try? self.cdContainer.fetchShares(matching: [rootCD.objectID])[rootCD.objectID] {
                    // Already shared - present existing share controller
                    DispatchQueue.main.async {
                        let controller = UICloudSharingController(share: existingShare, container: self.ckContainer)
                        controller.delegate = self
                        controller.availablePermissions = (permission == .collaborate)
                            ? [.allowReadWrite, .allowReadOnly]
                            : [.allowReadOnly]
                        
                        if let popover = controller.popoverPresentationController {
                            popover.sourceView = presenter.view
                            popover.sourceRect = CGRect(x: presenter.view.bounds.midX,
                                                      y: presenter.view.bounds.midY,
                                                      width: 0, height: 0)
                            popover.permittedArrowDirections = []
                        }
                        
                        presenter.present(controller, animated: true) {
                            NSLog("✅ Share: presented existing share controller")
                        }
                    }
                    return
                }
                
                // 3) WAIT for CloudKit sync before creating new share
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    self.cdContext.perform {
                        // Check if record exists in CloudKit by looking for CK metadata
                        if rootCD.objectID.isTemporaryID {
                            NSLog("❌ Share: Record still has temporary ID, CloudKit sync incomplete")
                            // Show user-friendly error
                            DispatchQueue.main.async {
                                let alert = UIAlertController(
                                    title: "Sync in Progress",
                                    message: "Please wait a moment for the playlist to sync with iCloud, then try sharing again.",
                                    preferredStyle: .alert
                                )
                                alert.addAction(UIAlertAction(title: "OK", style: .default))
                                presenter.present(alert, animated: true)
                            }
                            return
                        }
                        
                        // 4) Now create new share
                        self.cdContainer.share([rootCD], to: nil) { objectIDs, share, ckContainer, error in
                    if let error = error {
                        NSLog("❌ Share: share() error: \(error)")
                        return
                    }
                    guard let share = share, let ckContainer = ckContainer else {
                        NSLog("❌ Share: no share or container returned")
                        return
                    }

                    NSLog("🔗 Share: Share created with \(share.participants.count) participants")
                    NSLog("🔗 Share: Share URL: \(share.url?.absoluteString ?? "nil")")

                    // 4) Configure the share
                    share.publicPermission = .none
                    share[CKShare.SystemFieldKey.title] = playlist.title as NSString
                    share[CKShare.SystemFieldKey.shareType] = "com.lookatdeez.playlist" as NSString

                    // 5) Present the system controller on the main thread
                    DispatchQueue.main.async {
                        let controller = UICloudSharingController(share: share, container: ckContainer)
                        controller.delegate = self

                        // CRITICAL FIX: Include both permissions so users have options
                        controller.availablePermissions = (permission == .collaborate)
                            ? [.allowReadWrite, .allowReadOnly]
                            : [.allowReadOnly]

                        // Add popover configuration for iPad
                        if let popover = controller.popoverPresentationController {
                            popover.sourceView = presenter.view
                            popover.sourceRect = CGRect(x: presenter.view.bounds.midX,
                                                      y: presenter.view.bounds.midY,
                                                      width: 0, height: 0)
                            popover.permittedArrowDirections = []
                        }

                        presenter.present(controller, animated: true) {
                            NSLog("✅ Share: presented UICloudSharingController")
                            
                            // Save metadata after successful presentation
                            self.cdContext.perform {
                                do {
                                    try self.cdContext.save()
                                    NSLog("✅ Share: saved share metadata")
                                } catch {
                                    NSLog("⚠️ Share: failed to save metadata: \(error)")
                                }
                            }
                        }
                    }
                }
                    }
                }

            } catch {
                NSLog("❌ Share: mirror upsert failed: \(error)")
            }
        }
    }
}

extension ShareManager: UICloudSharingControllerDelegate {
    func itemTitle(for csc: UICloudSharingController) -> String? {
        "Playlist"
    }
    
    func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
        NSLog("❌ Share: controller failedToSave: \(error)")
    }
    
    func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
        NSLog("✅ Share: saved successfully")
    }
    
    func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
        NSLog("ℹ️ Share: stopped sharing")
    }
}

