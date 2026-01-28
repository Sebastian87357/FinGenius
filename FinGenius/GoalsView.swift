//
//  GoalsView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//

import SwiftUI
import CoreData

struct GoalsView: View {
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.managedObjectContext) private var context
      @StateObject private var vm: GoalsViewModel

      init() {
          _vm = StateObject(
              wrappedValue: GoalsViewModel(
                  context: PersistenceController.shared.container.viewContext
              )
          )
      }
    @AppStorage("defaultCurrency") private var currencyCode = "PLN"
    @Environment(\.sizeCategory) var sizeCategory

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Goal.dueDate, ascending: true)],
        animation: .default
    )
    private var goals: FetchedResults<Goal>
    
    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(
                keyPath: \SavingsSnapshot.updatedAt,
                ascending: false
            )
        ],
        animation: .default
    )
    private var savingsSnapshots: FetchedResults<SavingsSnapshot>
    
    private var availableSavings: Decimal {
        savingsSnapshots.reduce(0) {
            $0 + ($1.availableAmount?.decimalValue ?? 0)
        }
    }

    private var allocatedSavings: Decimal {
        goals.reduce(0) {
            $0 + ($1.currentAmount?.decimalValue ?? 0)
        }
    }
    

    @State private var isShowingEditor = false
    @State private var selectedGoal: Goal?

    var body: some View {
        NavigationStack {
            List {
                savingsSection
                goalsSection
                asystentSection
            }
            .frame(maxWidth: .infinity)
            .listStyle(.insetGrouped)
            .navigationTitle("Cele")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        selectedGoal = nil
                        isShowingEditor = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                    }
                }
            }
            .sheet(isPresented: $isShowingEditor) {
                GoalEditorView(goal: $selectedGoal)
                    .environment(\.managedObjectContext, context)
            }
        }
    }
    private var savingsSection: some View {
        Section("Oszczędności") {
            VStack(spacing: 8) {

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Dostępne środki")
                            .font(.headline)

                        Text("Pozostałe po celach")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Text(
                        availableSavings,
                        format: .currency(code: currencyCode)
                    )
                    .bold()
                }

                HStack {
                    Text("Przeznaczone na cele")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(
                        allocatedSavings,
                        format: .currency(code: currencyCode)
                    )
                    .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var goalsSection: some View {
        Section("Cele") {
            ForEach(goals) { goal in
                goalRow(for: goal)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedGoal = goal
                        isShowingEditor = true
                    }
            }
            .onDelete(perform: delete)
        }
    }
    
    private var asystentSection: some View {
        Section("Asystent AI") {

            switch vm.aiState {

            case .loading:
                ProgressView("Analizuję oszczędności…")

            case .ready:
                if let advice = vm.aiAdvice {
                    VStack(alignment: .leading, spacing: 12) {

                        Text(advice.summary)
                            .fixedSize(horizontal: false, vertical: true)

                        ForEach(advice.advices) { a in
                            VStack(alignment: .leading, spacing: 6) {

                                Text(a.title)
                                    .bold()

                                Text(a.explanation)
                                    .font(.caption)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)

                                if let p = a.suggestedPercent {
                                    HStack {
                                        Text("Sugestia: \(Int(p * 100))%")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)

                                        Spacer()

                                        Button {
                                            vm.applySuggestion(a)
                                        } label: {
                                            Label("Zastosuj", systemImage: "checkmark.circle.fill")
                                        }
                                        .font(.caption)
                                        .buttonStyle(.borderedProminent)
                                        .tint(.green)
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                        }

                        HStack {
                            Spacer()

                            Button(role: .destructive) {
                                vm.resetAIAdvisor()
                            } label: {
                                Label("Usuń", systemImage: "trash")
                            }
                        }
                        .font(.caption)
                        .padding(.top, 8)
                    }
                }

            case .idle:
                Button {
                    vm.startAIAdvisor()
                } label: {
                    Label("Dotknij, aby uzyskać analizę AI", systemImage: "sparkles")
                }
                .font(.caption)
            }
        }
    }




    private func goalRow(for goal: Goal) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(goal.name ?? "—")
                    .font(.headline)
                    .lineLimit(2)
                
                Spacer()
                
                if let due = goal.dueDate {
                    Text(due, style: .date)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            progressView(for: goal)
            amountView(for: goal)
        }
        .padding(.vertical, 8)
    }

    private func progressView(for goal: Goal) -> some View {
        let target = goal.targetAmount?.decimalValue ?? 0
        let current = goal.currentAmount?.decimalValue ?? 0
        let fraction: Double = {
            guard target > 0 else { return 0.0 }
            let used = (current / target) as NSDecimalNumber
            return min(used.doubleValue, 1.0)
        }()
        
        return ProgressView(value: fraction)
            .progressViewStyle(.linear)
            .tint(fraction >= 1.0 ? .green : .accentColor)
    }

    private func amountView(for goal: Goal) -> some View {
        let target = goal.targetAmount?.decimalValue ?? 0
        let current = goal.currentAmount?.decimalValue ?? 0

        return ViewThatFits {
            HStack(spacing: 4) {
                Text(current, format: .currency(code: currencyCode))
                    .bold()
                Text("/")
                Text(target, format: .currency(code: currencyCode))
                    .foregroundColor(.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(current, format: .currency(code: currencyCode))
                    .bold()
                Text("z")
                Text(target, format: .currency(code: currencyCode))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .font(.subheadline)
    }
    
    private func delete(at offsets: IndexSet) {
        offsets.map { goals[$0] }.forEach(context.delete)
        do {
            try context.save()
        } catch {
            print("⚠️ Błąd usuwania celu:", error)
        }
    }
}
