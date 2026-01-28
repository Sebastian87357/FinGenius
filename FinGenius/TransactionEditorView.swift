//
//  TransactionEditorView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//

import SwiftUI
import CoreData

struct TransactionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var context
    @Environment(\.sizeCategory) var sizeCategory

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Category.name, ascending: true)],
        animation: .default
    )
    private var allCategories: FetchedResults<Category>
    @Binding var transaction: Transaction?

    @State private var amountText               = ""
    @State private var selectedDate             = Date()
    @State private var noteText                 = ""
    @State private var selectedCategoryName     = ""
    @State private var isShowingCategoryPicker  = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Kwota")) {
                    HStack {
                        Image(systemName: "banknote")
                            .foregroundColor(.secondary)
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.body.bold())
                    }
                }
                Section(header: Text("Data")) {
                    DatePicker(
                        "Wybierz datę",
                        selection: $selectedDate,
                        displayedComponents: .date
                    )
                    .datePickerStyle(.compact)
                }
                Section(header: Text("Kategoria")) {
                    Button {
                        isShowingCategoryPicker = true
                    } label: {
                        HStack {
                            Text(selectedCategoryName.isEmpty ? "Wybierz kategorię" : selectedCategoryName)
                                .foregroundColor(selectedCategoryName.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Section(header: Text("Notatka")) {
                    TextField("Opis wydatku (opcjonalnie)", text: $noteText)
                }
            }
            .navigationTitle(transaction == nil ? "Nowa transakcja" : "Edytuj transakcję")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Anuluj") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        saveTransaction()
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear(perform: populateFields)
            .sheet(isPresented: $isShowingCategoryPicker) {
                CategorySelectionView(selectedCategory: $selectedCategoryName)
                    .environment(\.managedObjectContext, context)
            }
        }
    }

    private func populateFields() {
        guard let tx = transaction else {
            if selectedCategoryName.isEmpty {
                selectedCategoryName = allCategories.first?.name ?? ""
            }
            return
        }
        amountText = tx.amount > 0 ? String(format: "%.2f", tx.amount).replacingOccurrences(of: ".", with: ",") : ""
        selectedDate = tx.date ?? Date()
        noteText = tx.note ?? ""
        selectedCategoryName = tx.categoryName ?? ""
    }

    private func saveTransaction() {
        let tx = transaction ?? Transaction(context: context)
        if transaction == nil {
            tx.id = UUID()
        }

        let sanitizedAmount = amountText.replacingOccurrences(of: ",", with: ".")
        tx.amount = Double(sanitizedAmount) ?? 0
        tx.date = selectedDate
        tx.note = noteText
        tx.categoryName = selectedCategoryName

        do {
            try context.save()
            transaction = tx
        } catch {
            print("⚠️ Błąd zapisu transakcji:", error)
        }
    }
}
