//
//  TransactionsListView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 17/06/2025.
//

import SwiftUI
import CoreData

struct TransactionsListView: View {
    @Environment(\.managedObjectContext) private var context
    @AppStorage("defaultCurrency") private var currencyCode = "PLN"
    @StateObject var aiService = AIChatService()
    
    @Environment(\.sizeCategory) var sizeCategory
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Transaction.date, ascending: false)],
        animation: .default
    )
    private var transactions: FetchedResults<Transaction>

    @State private var showEditor = false
    @State private var editingTx: Transaction?
    @State private var searchText = ""
    @State private var fromDate = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    @State private var toDate = Date()
    @State private var isDateFiltering = false
    @State private var isImporting = false
    @State private var selectedImage: UIImage?
    @State private var activeSource: SourceTypeWrapper?
    
    struct SourceTypeWrapper: Identifiable {
        let id = UUID()
        let type: UIImagePickerController.SourceType
    }
    
    private var filteredTransactions: [Transaction] {
        let lower = searchText.lowercased()
        return transactions.filter { tx in
            let matchesText = searchText.isEmpty
                || (tx.categoryName?.lowercased().contains(lower) ?? false)
                || (tx.note?.lowercased().contains(lower) ?? false)
                || String(format: "%.2f", tx.amount).contains(lower)

            guard isDateFiltering else { return matchesText }

            let cal = Calendar.current
            let start = cal.startOfDay(for: fromDate)
            let end = cal.date(bySettingHour: 23, minute: 59, second: 59, of: toDate)!
            let txDate = tx.date ?? Date()
            return txDate >= start && txDate <= end && matchesText
        }
    }

    var body: some View {
        ZStack {
            NavigationStack {
                List {
                    dateFilterSection
                    
                    ForEach(filteredTransactions) { tx in
                        transactionRow(tx)
                    }
                    .onDelete(perform: delete)
                }
                .frame(maxWidth: .infinity)
                .navigationTitle("Wydatki")
                .navigationBarTitleDisplayMode(.large)
                .listStyle(.insetGrouped)
                .searchable(text: $searchText, prompt: "Szukaj wydatków…")
                .toolbar { navigationBar }
                .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
                ) { result in
                    if case .success(let urls) = result, let selectedFile = urls.first {
                        importCSV(from: selectedFile)
                    }
                }
                .sheet(isPresented: $showEditor) {
                    TransactionEditorView(transaction: $editingTx)
                        .environment(\.managedObjectContext, context)
                }
                .sheet(item: $activeSource) { wrapper in
                    ImagePicker(image: $selectedImage, sourceType: wrapper.type)
                }
                .onChange(of: selectedImage) { _, newValue in
                    if let image = newValue { processReceipt(image) }
                }
                .onAppear { isDateFiltering = false }
            }
            
            if aiService.isSearching {
                loadingOverlay
            }
        }
    }

    private var dateFilterSection: some View {
        ViewThatFits(in: .horizontal) {
            HStack { datePickers }
            VStack { datePickers }
        }
        .padding(.vertical, 4)
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private var datePickers: some View {
        let systemLocale = Locale(identifier: Locale.preferredLanguages.first ?? "pl")
        DatePicker("Od", selection: $fromDate, displayedComponents: .date)
            .environment(\.locale, systemLocale)
            .onChange(of: fromDate) { isDateFiltering = true }
        
        DatePicker("Do", selection: $toDate, displayedComponents: .date)
            .environment(\.locale, systemLocale)
            .onChange(of: toDate) { isDateFiltering = true }
    }

    private func transactionRow(_ tx: Transaction) -> some View {
        let category = tx.categoryName ?? "Inne"
        let accent = Color.forCategory(category)

        return HStack(spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 4)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(category)
                        .font(.headline)
                        .lineLimit(1)
                    if let note = tx.note, !note.isEmpty {
                        Text(note)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 2) {
                    Text(tx.amount, format: .currency(code: currencyCode))
                        .font(.body.bold())
                        .foregroundColor(.red)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    
                    if let date = tx.date {
                        Text(date, style: .date)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.leading, 8)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            editingTx = tx
            showEditor = true
        }
    }

        @ToolbarContentBuilder
        private var navigationBar: some ToolbarContent {


            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button(action: {
                        editingTx = nil
                        showEditor = true
                    }) {
                        Label("Dodaj wydatek", systemImage: "plus")
                    }

                    Button(action: { activeSource = SourceTypeWrapper(type: .camera) }) {
                        Label("Skanuj paragon", systemImage: "camera")
                    }

                    Button(action: { activeSource = SourceTypeWrapper(type: .photoLibrary) }) {
                        Label("Wybierz z galerii", systemImage: "photo.on.rectangle")
                    }

                    Button(action: { isImporting = true }) {
                        Label("Importuj CSV", systemImage: "square.and.arrow.down")
                    }

                    Section {
                        Button(role: .destructive, action: deleteAllTransactions) {
                            Label("Usuń wszystko", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 20))
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
            }
        }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                Text("Trwa analiza pliku...")
                    .font(.headline)
                    .foregroundColor(.white)
            }
            .padding(30)
            .background(RoundedRectangle(cornerRadius: 15).fill(Color.secondary.opacity(0.9)))
        }
    }

    private func importCSV(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        do {
            let rawContent = try String(contentsOf: url, encoding: .utf8)
            
            Task {
                await MainActor.run {
                    aiService.isSearching = true
                }
                let aiCleanedData = await aiService.parseCSVWithAI(rawContent: rawContent,currency: currencyCode )
                
                await MainActor.run {
                    let rows = aiCleanedData.components(separatedBy: "\n").filter { !$0.isEmpty }
                    
                    for row in rows {
                        let columns = row.components(separatedBy: ";")
                        if columns.count >= 3 {
                            let newTx = Transaction(context: context)
                            newTx.id = UUID()
                            
                            let df = DateFormatter()
                            df.dateFormat = "yyyy-MM-dd"
                            newTx.date = df.date(from: columns[0].trimmingCharacters(in: .whitespaces)) ?? Date()
                            
                            let amountStr = columns[1].trimmingCharacters(in: .whitespaces)
                            newTx.amount = Double(amountStr) ?? 0.0
                            
                            newTx.categoryName = columns[2].trimmingCharacters(in: .whitespaces)
                            newTx.note = columns.count > 3 ? columns[3] : ""
                        }
                    }
                    
                    try? context.save()
                    aiService.isSearching = false
                    print("Import zakończony sukcesem!")
                }
            }
        } catch {
            print("Błąd odczytu pliku: \(error)")
            aiService.isSearching = false
        }
    }
    private func processReceipt(_ image: UIImage) {
        Task {
            let result = await aiService.scanReceiptWithAI(image: image,currency: currencyCode)
            
            await MainActor.run {
                let columns = result.components(separatedBy: ";")
                
                if columns.count >= 3 {
                    let newTx = Transaction(context: context)
                    newTx.id = UUID()
                    
                    let df = DateFormatter()
                    df.dateFormat = "yyyy-MM-dd"
                    let dateStr = columns[0].trimmingCharacters(in: .whitespaces)
                    newTx.date = df.date(from: dateStr) ?? Date()
             
                    let amountStr = columns[1].trimmingCharacters(in: .whitespaces)
                        .replacingOccurrences(of: ",", with: ".")
                    newTx.amount = Double(amountStr) ?? 0.0
                    
                    newTx.categoryName = columns[2].trimmingCharacters(in: .whitespaces)
                    
                    if columns.count > 3 {
                        newTx.note = columns[3].trimmingCharacters(in: .whitespaces)
                    } else {
                        newTx.note = "Skan paragonu"
                    }
                    
                    do {
                        try context.save()
                        print("✅ Sukces: Transakcja zapisana i utrwalona w Core Data.")
                    } catch {
                        print("❌ Błąd krytyczny zapisu: \(error.localizedDescription)")
                    }
                } else {
                    print("⚠️ Błąd: AI zwróciło nieprawidłowy format danych: \(result)")
                }
                selectedImage = nil
            }
        }
    }
    
    private func deleteAllTransactions() {
        let fetchRequest: NSFetchRequest<NSFetchRequestResult> = Transaction.fetchRequest()
        let deleteRequest = NSBatchDeleteRequest(fetchRequest: fetchRequest)
        deleteRequest.resultType = .resultTypeObjectIDs

        do {
            let result = try context.execute(deleteRequest) as? NSBatchDeleteResult
            let objectIDArray = result?.result as? [NSManagedObjectID] ?? []
            
            let changes = [NSDeletedObjectsKey: objectIDArray]
            NSManagedObjectContext.mergeChanges(fromRemoteContextSave: changes, into: [context])
            
            try context.save()
            
            print("Baza wyczyszczona i UI odświeżone!")
        } catch {
            print("Błąd podczas usuwania danych: \(error)")
        }
    }

    private func toolbarButton(systemName: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .medium)) 
                .foregroundColor(isDestructive ? .red : .primary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
    }
    
    private func delete(at offsets: IndexSet) {
        let toDelete = offsets.map { filteredTransactions[$0] }
        toDelete.forEach(context.delete)
        try? context.save()
    }
}
