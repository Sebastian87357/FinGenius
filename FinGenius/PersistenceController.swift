//
//  PersistenceController.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 17/06/2025.
//

import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "FinGenius")

        if inMemory {
            let description = container.persistentStoreDescriptions.first
            description?.url = URL(fileURLWithPath: "/dev/null")
        }

        container.loadPersistentStores { storeDescription, error in
            if let error = error as NSError? {
                fatalError(
                    "Unresolved Core Data store error: \(error), \(error.userInfo)"
                )
            }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}
