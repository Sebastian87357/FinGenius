//
//  GoalEditorView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 19/06/2025.
//

import SwiftUI
import CoreData

struct GoalEditorView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.sizeCategory) var sizeCategory

    @Binding var goal: Goal?

    @State private var goalName           = ""
    @State private var targetAmountText   = ""
    @State private var currentAmountText  = ""
    @State private var dueDate            = Date()
    @State private var isAutoAllocationEnabled = false
    @State private var allocationPercent: Double = 0.1
    
    @FetchRequest(
        sortDescriptors: [],
        predicate: NSPredicate(
            format: "isAutoAllocationEnabled == YES"
        )
    )
    private var autoGoals: FetchedResults<Goal>
    
    var body: some View {
        NavigationView {
            Form {
                nameSection
                autoAllocationSection
                targetAmountSection
                currentAmountSection
                dueDateSection
            }
            .navigationTitle(goal == nil ? "Nowy cel" : "Edytuj cel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anuluj") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        saveAndRefresh()
                        dismiss()
                    }
                    .bold()
                    .disabled(!isFormValid)
                }
            }
            .onAppear(perform: populateFields)
        }
    }

    private var nameSection: some View {
        Section(header: Text("Nazwa celu")) {
            TextField("Np. Wycieczka", text: $goalName)
                .autocorrectionDisabled()
        }
    }
    
    private var autoAllocationSection: some View {
        Section(header: Text("Automatyczne oszczędzanie")) {
            Toggle(
                "Odkładaj automatycznie",
                isOn: $isAutoAllocationEnabled
            )

            if isAutoAllocationEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Procent oszczędności")
                        Spacer()
                        Text("\(Int(allocationPercent * 100))%")
                            .foregroundColor(.secondary)
                    }

                    Slider(
                        value: $allocationPercent,
                        in: 0.05...1.0,
                        step: 0.05
                    )

                    if isAutoAllocationEnabled && !isAutoAllocationValid {
                        Text("Suma automatycznych alokacji nie może przekroczyć 100%.")
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    Text("Kwota będzie wyliczana automatycznie na podstawie oszczędności.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }


    private var targetAmountSection: some View {
        Section(header: Text("Kwota docelowa")) {
            HStack {
                Text(Locale.current.currencySymbol ?? "PLN")
                    .foregroundColor(.secondary)
                TextField("np. 2000.00", text: $targetAmountText)
                    .keyboardType(.decimalPad)
                    .onChange(of: targetAmountText) { _, newValue in
                        let filtered = newValue.filter { "0123456789.,".contains($0) }
                        if filtered != newValue {
                            targetAmountText = filtered
                        }
                    }
            }
        }
    }

    private var currentAmountSection: some View {
        Section(header: Text("Obecnie zebrane")) {
            HStack {
                Text(Locale.current.currencySymbol ?? "PLN")
                    .foregroundColor(.secondary)
                TextField("np. 500.00", text: $currentAmountText)
                    .keyboardType(.decimalPad)
                    .disabled(isAutoAllocationEnabled)
                    .foregroundColor(isAutoAllocationEnabled ? .secondary : .primary)
                    .onChange(of: currentAmountText) { _, newValue in
                        let filtered = newValue.filter { "0123456789.,".contains($0) }
                        if filtered != newValue {
                            currentAmountText = filtered
                        }
                    }
            }
        }
    }

    private var dueDateSection: some View {
        Section(header: Text("Termin")) {
            DatePicker(
                "Wybierz datę",
                selection: $dueDate,
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
        }
    }

    private var isFormValid: Bool {
        !goalName.trimmingCharacters(in: .whitespaces).isEmpty
        && !targetAmountText.isEmpty
        && isAutoAllocationValid
    }

    private var totalAutoAllocationPercent: Double {
        autoGoals.reduce(0) { sum, g in
            if g == goal { return sum }
            return sum + g.autoAllocationPercent
        }
    }
    
    private var isAutoAllocationValid: Bool {
        guard isAutoAllocationEnabled else { return true }
        return totalAutoAllocationPercent + allocationPercent <= 1.0
    }


    private func populateFields() {
        guard let existing = goal else { return }
        goalName = existing.name ?? ""
        
        if let dec = existing.targetAmount?.decimalValue {
            let doubleVal = NSDecimalNumber(decimal: dec).doubleValue
            targetAmountText = String(format: "%.2f", doubleVal).replacingOccurrences(of: ".", with: ",")
        }
        if let dec = existing.currentAmount?.decimalValue {
            let doubleVal = NSDecimalNumber(decimal: dec).doubleValue
            currentAmountText = String(format: "%.2f", doubleVal).replacingOccurrences(of: ".", with: ",")
        }
        dueDate = existing.dueDate ?? Date()
        isAutoAllocationEnabled = existing.isAutoAllocationEnabled
        allocationPercent = existing.autoAllocationPercent > 0
            ? existing.autoAllocationPercent
            : 0.1
    }

    private func saveAndRefresh() {
        let g = goal ?? Goal(context: context)
        if goal == nil {
            g.id = UUID()
        }

        g.name = goalName.trimmingCharacters(in: .whitespaces)
        g.dueDate = dueDate

        let targetSanitized = targetAmountText.replacingOccurrences(of: ",", with: ".")
        g.targetAmount = NSDecimalNumber(string: targetSanitized)

        g.isAutoAllocationEnabled = isAutoAllocationEnabled
        g.autoAllocationPercent = isAutoAllocationEnabled ? allocationPercent : 0

        if !isAutoAllocationEnabled {
            let currentSanitized = currentAmountText.replacingOccurrences(of: ",", with: ".")
            g.currentAmount = NSDecimalNumber(string: currentSanitized)
        }

        do {
            try context.save()
            SavingsService(context: context).recalculateAllSavings()
            GoalAllocationService(context: context).recalculateGoalAllocations()
            context.refreshAllObjects()
            goal = g
        } catch {
            print("⚠️ Błąd zapisu celu:", error)
        }
    }

}
