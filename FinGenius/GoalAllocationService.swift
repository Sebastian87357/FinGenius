//
//  GoalAllocationService.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 04/01/2026.
//

import Foundation
import CoreData

final class GoalAllocationService {

    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func recalculateGoalAllocations() {
        let goalsReq: NSFetchRequest<Goal> = Goal.fetchRequest()
        goalsReq.predicate = NSPredicate(
            format: "isAutoAllocationEnabled == YES"
        )

        let goals = (try? context.fetch(goalsReq)) ?? []

        let snapshotsReq: NSFetchRequest<SavingsSnapshot> = SavingsSnapshot.fetchRequest()
        let snapshots = (try? context.fetch(snapshotsReq)) ?? []

        for goal in goals {
            goal.currentAmount = 0
        }

        for snapshot in snapshots {
            snapshot.availableAmount = snapshot.monthSavings
        }

        for snapshot in snapshots {
            let monthTotal = snapshot.monthSavings?.decimalValue ?? 0
            var remaining = monthTotal

            for goal in goals {
                let percent = goal.autoAllocationPercent
                guard percent > 0 else { continue }

                let allocation = monthTotal * Decimal(percent)
                remaining -= allocation

                let current = goal.currentAmount?.decimalValue ?? 0
                goal.currentAmount = (current + allocation) as NSDecimalNumber
            }

            snapshot.availableAmount = max(remaining, 0) as NSDecimalNumber
        }

        try? context.save()
    }
}


