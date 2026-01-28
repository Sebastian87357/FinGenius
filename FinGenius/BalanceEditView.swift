//
//  BalanceEditView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 17/06/2025.
//

import SwiftUI

struct BalanceEditView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var editableText: String
    let onSave: (Decimal) -> Void
    
    // Pobieramy walutę z ustawień
    @AppStorage("defaultCurrency") private var currencyCode = "PLN"

    init(currentBalance: Decimal, onSave: @escaping (Decimal) -> Void) {
        let savedCurrency = UserDefaults.standard.string(forKey: "defaultCurrency") ?? "PLN"
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = savedCurrency
        _editableText = State(initialValue: formatter.string(from: currentBalance as NSNumber) ?? "")
        self.onSave = onSave
    }

    var body: some View {
        NavigationView {
            Form {
                Section("Dostępne saldo") {
                    TextField("Kwota", text: $editableText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Edytuj saldo")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anuluj") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        let newBalance = parseBalance(from: editableText, code: currencyCode)
                        onSave(newBalance)
                        dismiss()
                    }
                }
            }
        }
    }

    private func parseBalance(from text: String, code: String) -> Decimal {
        let currencyFormatter = NumberFormatter()
        currencyFormatter.numberStyle = .currency
        currencyFormatter.currencyCode = code
        currencyFormatter.locale = Locale.current

        if let num = currencyFormatter.number(from: text) {
            return num.decimalValue
        }
        
        let cleaned = text
            .replacingOccurrences(of: "[^0-9,\\.]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        let decimalFormatter = NumberFormatter()
        decimalFormatter.numberStyle = .decimal
        decimalFormatter.locale = Locale.current

        return decimalFormatter.number(from: cleaned)?.decimalValue ?? 0
    }
}
