//
//  CategoryEditorView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 19/06/2025.
//

import SwiftUI
import CoreData

struct CategoryEditorView: View {
    @AppStorage("defaultCurrency") private var defaultCurrency: String = "PLN"
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Binding var category: Category?

    @State private var name       = ""
    @State private var icon       = ""
    @State private var budgetText = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Nazwa")) {
                    TextField("Np. Jedzenie", text: $name)
                        .autocorrectionDisabled()
                }
                
                Section(header: Text("Ikona (opcjonalnie)")) {
                    HStack {
                        TextField("🍔, 🚗 …", text: $icon)
                            .onChange(of: icon) { _, newValue in
                                if newValue.count > 2 {
                                    icon = String(newValue.prefix(2))
                                }
                            }
                        Spacer()
                        Text("Podgląd:") 
                        Text(icon)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Section(header: Text("Budżet miesięczny")) {
                    HStack {
                        Text(defaultCurrency)
                            .foregroundColor(.secondary)
                        TextField("np. 500.00", text: $budgetText)
                            .keyboardType(.decimalPad)
                            .onChange(of: budgetText) { _, newValue in
                                let filtered = newValue.filter { "0123456789.,".contains($0) }
                                if filtered != newValue {
                                    budgetText = filtered
                                }
                            }
                    }
                }
            }
            .navigationTitle(category == nil ? "Nowa kategoria" : "Edytuj kategorię")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anuluj") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        saveCategory()
                        dismiss()
                    }
                    .bold()
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                populateFields()
            }
        }
    }

    private func populateFields() {
            guard let cat = category else { return }
            name = cat.name ?? ""
            icon = cat.icon ?? ""
            
            if let b = cat.budget?.decimalValue {
                let doubleValue = NSDecimalNumber(decimal: b).doubleValue
                budgetText = String(format: "%.2f", doubleValue).replacingOccurrences(of: ".", with: ",")
            }
        }

    private func saveCategory() {
        let cat: Category
        if let existing = category {
            cat = existing
        } else {
            cat = Category(context: context)
            cat.id = UUID()
        }
        cat.name = name.trimmingCharacters(in: .whitespaces)
        cat.icon = icon.trimmingCharacters(in: .whitespaces)
        
        let sanitized = budgetText.replacingOccurrences(of: ",", with: ".")
        if let value = Decimal(string: sanitized) {
            cat.budget = NSDecimalNumber(decimal: value)
        } else {
            cat.budget = nil
        }

        do {
            try context.save()
        } catch {
            print("Błąd zapisu kategorii:", error)
        }
    }
}
