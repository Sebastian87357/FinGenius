//
//  SavingsService.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 04/01/2026.
//

import Foundation
import CoreData

final class SavingsService {

    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func recalculateAllSavings() {
        let cal = Calendar.current

        let balanceReq: NSFetchRequest<BalanceRecord> = BalanceRecord.fetchRequest()
        balanceReq.sortDescriptors = [
            NSSortDescriptor(keyPath: \BalanceRecord.year, ascending: true),
            NSSortDescriptor(keyPath: \BalanceRecord.month, ascending: true)
        ]

        let balanceRecords = (try? context.fetch(balanceReq)) ?? []

        for record in balanceRecords {
            let month = Int(record.month)
            let year  = Int(record.year)

            guard
                let start = cal.date(from: DateComponents(year: year, month: month, day: 1)),
                let end   = cal.date(byAdding: .month, value: 1, to: start)
            else { continue }

            let txReq: NSFetchRequest<Transaction> = Transaction.fetchRequest()
            txReq.predicate = NSPredicate(
                format: "date >= %@ AND date < %@",
                start as NSDate,
                end   as NSDate
            )

            let txs = (try? context.fetch(txReq)) ?? []

            let spent = txs.reduce(into: Decimal(0)) {
                $0 += Decimal($1.amount)
            }

            let starting = record.amount?.decimalValue ?? 0
            
            let monthSavings = max(starting - spent, 0)

            upsertSavingsSnapshot(
                month: month,
                year: year,
                monthSavings: monthSavings
            )
        }

        try? context.save()
    }

    private func upsertSavingsSnapshot(
        month: Int,
        year: Int,
        monthSavings: Decimal
    ) {
        let request: NSFetchRequest<SavingsSnapshot> = SavingsSnapshot.fetchRequest()
        request.predicate = NSPredicate(
            format: "month == %d AND year == %d",
            month, year
        )
        request.fetchLimit = 1

        let snapshot = (try? context.fetch(request).first)
            ?? SavingsSnapshot(context: context)

        snapshot.id = snapshot.id ?? UUID()
        snapshot.month = Int16(month)
        snapshot.year  = Int16(year)
        snapshot.monthSavings = monthSavings as NSDecimalNumber
        snapshot.availableAmount = monthSavings as NSDecimalNumber 
        snapshot.updatedAt = Date()
    }
}
