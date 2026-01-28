//
//  GoalsViewModel.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 04/01/2026.
//

import Foundation
import CoreData
import SwiftUI

@MainActor
final class GoalsViewModel: ObservableObject {

    private let context: NSManagedObjectContext
    private let aiService = AIChatService()

    @AppStorage("defaultCurrency")
    private var defaultCurrency: String = "PLN"

    @Published var aiAdvice: AISavingsAdvisorResult?
    @Published var aiState: AIState = .idle


    init(context: NSManagedObjectContext) {
        self.context = context
    }
    enum AIState {
        case idle
        case loading
        case ready       
    }

    func applySuggestion(_ suggestion: AIGoalAdvice) {
        guard let newPercent = suggestion.suggestedPercent else { return }

        guard let goal = try? context.existingObject(
            with: suggestion.goalID
        ) as? Goal else { return }

        let allGoals = (try? context.fetch(Goal.fetchRequest())) ?? []

        let usedPercent = allGoals
            .filter { $0 != goal && $0.isAutoAllocationEnabled }
            .reduce(0.0) { $0 + $1.autoAllocationPercent }

        guard usedPercent + newPercent <= 1.0 else {
            print("❌ AI przekroczyłoby 100%")
            return
        }

        goal.isAutoAllocationEnabled = true
        goal.autoAllocationPercent = newPercent

        do {
            try context.save()

            SavingsService(context: context).recalculateAllSavings()
            GoalAllocationService(context: context).recalculateGoalAllocations()

            context.refreshAllObjects()

            print("✅ Applied AI suggestion to:", goal.name ?? "—")
        } catch {
            print("⚠️ Błąd zastosowania sugestii AI:", error)
        }
    }
    
    func startAIAdvisor() {
        aiState = .loading
        aiAdvice = nil

        Task {
            let result = await aiService.generateSavingsAdvisor(
                context: context,
                currency: defaultCurrency
            )

            await MainActor.run {
                self.aiAdvice = result
                self.aiState = .ready
            }
        }
    }

    func resetAIAdvisor() {
        aiAdvice = nil
        aiState = .idle
    }
}

