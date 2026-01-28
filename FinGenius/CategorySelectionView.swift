//
//  CategorySelectionView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 19/06/2025.
//

import SwiftUI
import CoreData

struct CategorySelectionView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @Binding var selectedCategory: String

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Category.name, ascending: true)],
        animation: .default
    )
    private var categories: FetchedResults<Category>

    @State private var showEditor = false
    @State private var editingCategory: Category?

    var body: some View {
        NavigationView {
            List {
                Button {
                    editingCategory = nil
                    showEditor = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .imageScale(.large)
                        Text("Utwórz nową kategorię")
                            .font(.headline)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(categories) { cat in
                    categoryRow(cat)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedCategory = cat.name ?? ""
                            dismiss()
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                delete(cat)
                            } label: {
                                Label("Usuń", systemImage: "trash")
                            }

                            Button {
                                editingCategory = cat
                                showEditor = true
                            } label: {
                                Label("Edytuj", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Wybierz kategorię")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Gotowe") { dismiss() }
                        .bold()
                }
            }
            .sheet(isPresented: $showEditor) {
                CategoryEditorView(category: $editingCategory)
                    .environment(\.managedObjectContext, context)
            }
        }
    }

    private func categoryRow(_ cat: Category) -> some View {
        HStack(spacing: 12) {
            if let icon = cat.icon, !icon.isEmpty {
                Text(icon)
                    .font(.title3)
                    .frame(width: 30)
            } else {
                Image(systemName: "tag")
                    .foregroundColor(.secondary)
                    .frame(width: 30)
            }

            Text(cat.name ?? "")
                .font(.body)
                .foregroundColor(.primary)

            Spacer()

            if cat.name == selectedCategory {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.accentColor)
                    .font(.system(size: 20))
            }
        }
        .padding(.vertical, 4)
    }

    private func delete(_ cat: Category) {
        let nameToDelete = cat.name
        context.delete(cat)
        try? context.save()
        
        if selectedCategory == nameToDelete {
            selectedCategory = ""
        }
    }
}
