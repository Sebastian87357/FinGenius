//
//  DashboardViewModel.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 17/06/2025.
//

import Foundation
import CoreData
import SwiftUI

protocol FinanceServiceProtocol {
    func fetchSummary() async throws -> DashboardSummary
}

struct CategoryDataPoint: Identifiable {
    let id       = UUID()
    let category: String
    let amount:   Double
}

struct DashboardSummary {
    let balance:          Decimal
    let expenseTrend:     [DataPoint]
    let hints:            [String]
    let categorySpending: [CategoryDataPoint]
}

struct CategoryBudgetPoint: Identifiable {
    let id       = UUID()
    let category: String
    let spent:    Decimal
    let budget:   Decimal?  
}
struct DataPoint: Identifiable {
  let id = UUID()
  let date: Date
  let value: Double
}

@MainActor
final class DashboardViewModel: ObservableObject {
    @AppStorage("defaultCurrency") private var defaultCurrency: String = "PLN"

    @Published private(set) var chartData:        [DataPoint]           = []
    @Published private(set) var categorySpending: [CategoryDataPoint]   = []
    @Published private(set) var categoryBudgets:  [CategoryBudgetPoint] = []
    @Published private(set) var hints:            [String]              = []
    @Published private(set) var startingBalance:  Decimal               = 0
    @Published private(set) var availableBalance: Decimal               = 0
    @Published var selectedDate: Date
    
    private lazy var savingsService = SavingsService(context: context)
    private lazy var goalAllocationService = GoalAllocationService(context: context)
    private var hintsTask: Task<Void, Never>? = nil
    private var lastDataHash: Int = 0
    private let aiService = AIChatService()

    private let context: NSManagedObjectContext
    private var periodStart: Date = Date()
    private var periodEnd:   Date = Date()
    
    private var currentMonth: Int {
        Calendar.current.component(.month, from: selectedDate)
    }
    private var currentYear: Int {
        Calendar.current.component(.year, from: selectedDate)
    }
    
    private var lastSavedSavingsPeriod: (month: Int, year: Int)?


    private lazy var currencyFormatter: NumberFormatter = {
        let formatter           = NumberFormatter()
        formatter.numberStyle   = .currency
        formatter.currencyCode  = "PLN"
        formatter.locale        = Locale(identifier: "pl_PL")
        return formatter
    }()

    init(
        context: NSManagedObjectContext = PersistenceController
            .shared
            .container
            .viewContext
    ) {
        self.context = context
        self.selectedDate = Date()
    }

    func setPeriod(month: Int, year: Int) {
        savingsService.recalculateAllSavings()
        goalAllocationService.recalculateGoalAllocations()

        let cal = Calendar.current
        guard
            let start = cal.date(from: DateComponents(year: year, month: month, day: 1)),
            let end   = cal.date(byAdding: .month, value: 1, to: start)
        else { return }

        periodStart = start
        periodEnd   = end

        loadStartingBalance(forMonth: month, year: year)
        recalculateBalance()
        loadTransactionsTrend(from: start, to: end)
        loadCategoryBudgets(from: start, to: end)
        updateHints(from: start, to: end)
    }

    func updateBalance(to newBalance: Decimal, forMonth month: Int, year: Int) {
        let request: NSFetchRequest<BalanceRecord> = BalanceRecord.fetchRequest()
        request.predicate  = NSPredicate(
            format: "month == %d AND year == %d",
            month, year
        )
        request.fetchLimit = 1

        do {
            if let record = try context.fetch(request).first {
                record.amount = newBalance as NSDecimalNumber
            } else {
                let record = BalanceRecord(context: context)
                record.amount    = newBalance as NSDecimalNumber
                record.month     = Int16(month)
                record.year      = Int16(year)
                record.timestamp = Date()
            }
            try context.save()
            loadStartingBalance(forMonth: month, year: year)
            recalculateBalance()

        } catch {
            print("⚠️ Błąd updateBalance:", error)
        }
    }

    private func loadStartingBalance(forMonth month: Int, year: Int) {
        let request: NSFetchRequest<BalanceRecord> = BalanceRecord.fetchRequest()
        request.predicate    = NSPredicate(
            format: "month == %d AND year == %d",
            month, year
        )
        request.sortDescriptors = [
            NSSortDescriptor(
                keyPath: \BalanceRecord.timestamp,
                ascending: false
            )
        ]
        request.fetchLimit = 1

        do {
            if let rec = try context.fetch(request).first,
               let amt = rec.amount
            {
                startingBalance = amt.decimalValue
            } else {
                startingBalance = 0
            }
        } catch {
            startingBalance = 0
            print("⚠️ Błąd loadStartingBalance:", error)
        }
    }

    private func recalculateBalance() {
        let request: NSFetchRequest<Transaction> = Transaction.fetchRequest()
        request.predicate = NSPredicate(
            format: "date >= %@ AND date < %@",
            periodStart as NSDate,
            periodEnd   as NSDate
        )

        let transactions: [Transaction]
        do {
            transactions = try context.fetch(request)
        } catch {
            transactions = []
            print("⚠️ Błąd recalculateBalance fetch:", error)
        }

        let spent = transactions.reduce(into: Decimal(0)) { acc, tx in
            acc += Decimal(tx.amount)
        }
        availableBalance = startingBalance - spent
        
    }

    
    

    func loadTransactionsTrend(from startDate: Date, to endDate: Date) {
        let cal    = Calendar.current
        let start  = cal.startOfDay(for: startDate)
        guard let end = cal.date(
            bySettingHour: 23,
            minute: 59,
            second: 59,
            of: endDate
        ) else {
            chartData = []
            return
        }

        let request: NSFetchRequest<Transaction> = Transaction.fetchRequest()
        request.predicate       = NSPredicate(
            format: "date >= %@ AND date <= %@",
            start as NSDate,
            end   as NSDate
        )
        request.sortDescriptors = [
            NSSortDescriptor(
                keyPath: \Transaction.date,
                ascending: true
            )
        ]

        do {
            let txs = try context.fetch(request)
            var points: [DataPoint] = []
            var current = start

            while current <= end {
                let day = cal.startOfDay(for: current)
                let sum = txs
                    .filter { tx in
                        cal.isDate(tx.date ?? day, inSameDayAs: day)
                    }
                    .reduce(0) { $0 + $1.amount }
                points.append(DataPoint(date: day, value: sum))
                guard let next = cal.date(byAdding: .day, value: 1, to: current) else {
                    break
                }
                current = next
            }

            chartData = points

        } catch {
            chartData = []
            print("⚠️ Błąd loadTransactionsTrend:", error)
        }

        recalculateBalance()
    }

    func loadCategoryBudgets(from startDate: Date, to endDate: Date) {
        let cal    = Calendar.current
        let start  = cal.startOfDay(for: startDate)
        guard let end = cal.date(
            bySettingHour: 23,
            minute: 59,
            second: 59,
            of: endDate
        ) else {
            categoryBudgets = []
            return
        }

        let catReq: NSFetchRequest<Category> = Category.fetchRequest()
        let categories = (try? context.fetch(catReq)) ?? []

        var result: [CategoryBudgetPoint] = []
        for cat in categories {
            let name  = cat.name ?? "—"
            let limit = cat.budget?.decimalValue

            let txReq: NSFetchRequest<Transaction> = Transaction.fetchRequest()
            txReq.predicate = NSPredicate(
                format: "categoryName ==[c] %@ AND date >= %@ AND date <= %@",
                name,
                start as NSDate,
                end   as NSDate
            )

            let spent: Decimal = (try? context.fetch(txReq))?
                .reduce(into: Decimal(0)) { acc, tx in
                    acc += Decimal(tx.amount)
                } ?? 0

            result.append(
                CategoryBudgetPoint(
                    category: name,
                    spent:    spent,
                    budget:   limit
                )
            )
        }

        categoryBudgets = result.sorted { $0.category < $1.category }
        recalculateBalance()
    }
    
    func updateHints(from startDate: Date, to endDate: Date) {
        func fetchTxs(between s: Date, and e: Date) -> [Transaction] {
            let req: NSFetchRequest<Transaction> = Transaction.fetchRequest()
            req.predicate = NSPredicate(format: "date >= %@ AND date <= %@", s as NSDate, e as NSDate)
            return (try? context.fetch(req)) ?? []
        }
        
        let current = fetchTxs(between: startDate, and: endDate)
        let currentHash = current.reduce(0) { $0 + $1.hashValue } ^ current.count
        guard currentHash != lastDataHash || hints.isEmpty else { return }
        self.lastDataHash = currentHash
        let cal = Calendar.current
        let prevEnd = cal.date(byAdding: .second, value: -1, to: startDate) ?? startDate
        let prevStart = cal.date(from: cal.dateComponents([.year, .month], from: prevEnd)) ?? prevEnd
        let previous = fetchTxs(between: prevStart, and: prevEnd)

        let curMap = Dictionary(grouping: current, by: { $0.categoryName ?? "—" })
            .mapValues { $0.reduce(into: Decimal(0)) { $0 += Decimal($1.amount) } }

        let prevMap = Dictionary(grouping: previous, by: { $0.categoryName ?? "—" })
            .mapValues { $0.reduce(into: Decimal(0)) { $0 += Decimal($1.amount) } }

        hintsTask?.cancel()
        
        hintsTask = Task {
            await MainActor.run { self.recalculateBalance() }
            
            let newAiHints = await aiService.generateSmartHints(currentMap: curMap, prevMap: prevMap, currency: defaultCurrency,startingBalance: startingBalance)
            
            if !Task.isCancelled {
                await MainActor.run {
                    withAnimation(.smooth) {
                        self.hints = newAiHints
                    }
                }
            }
        }
    }

    private func format(dec: Decimal) -> String {
        currencyFormatter.string(from: dec as NSDecimalNumber)
        ?? "\(dec) PLN"
    }
}
