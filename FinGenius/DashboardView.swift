//
//  DashboardView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//

import SwiftUI
import CoreData
import Charts

struct DashboardView: View {
    @StateObject private var viewModel = DashboardViewModel()
    @AppStorage("defaultCurrency") private var currencyCode = "PLN"
    @AppStorage("defaultCurrency") private var defaultCurrency: String = "PLN"
    @StateObject private var aiService = AIChatService()
    
    @State private var hints: [String] = []
    @State private var selectedMonthIndex = Calendar.current.component(.month, from: Date()) - 1
    @State private var selectedYear = Calendar.current.component(.year, from: Date())
    @State private var isShowingSettings = false
    @State private var isShowingBalanceEditor = false
    @Environment(\.sizeCategory) var sizeCategory

    var monthNames: [String] {
        let fmt = DateFormatter()
        fmt.locale = Locale.current
        return fmt.standaloneMonthSymbols
    }
    var yearRange: [Int] {
        let currentYear = Calendar.current.component(.year, from: Date())
        return Array((currentYear - 5 ... currentYear + 1).reversed())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    balanceCard
                    monthYearSelector
                    expenseTrendSection
                    categoryBudgetsSection
                    hintsSection
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { isShowingSettings = true } label: {
                        Image(systemName: "gearshape")
                            .accessibilityLabel("Ustawienia")
                    }
                }
            }
            .sheet(isPresented: $isShowingSettings) { SettingsView() }
            .sheet(isPresented: $isShowingBalanceEditor) {
                let month = selectedMonthIndex + 1
                let year = selectedYear
                BalanceEditView(currentBalance: viewModel.availableBalance) { newBalance in
                    viewModel.updateBalance(to: newBalance, forMonth: month, year: year)
                    viewModel.setPeriod(month: month, year: year)
                    isShowingBalanceEditor = false
                }
            }
            .task { applyNewPeriod() }
            .onChange(of: selectedMonthIndex) { oldValue, newValue in
                applyNewPeriod()
            }
            .onChange(of: selectedYear) { oldValue, newValue in
                applyNewPeriod()
            }
            .onChange(of: defaultCurrency) { _, _ in
                applyNewPeriod()
            }
        }
    }

    private var balanceCard: some View {
        Button { isShowingBalanceEditor = true } label: {
            VStack(spacing: 10) {

                VStack(spacing: 4) {
                    Text("Dostępne saldo")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Text(
                        viewModel.availableBalance,
                        format: .currency(code: currencyCode)
                    )
                    .font(.system(.largeTitle, design: .rounded).bold())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundColor(
                        viewModel.availableBalance >= 0 ? .primary : .red
                    )
                }

                Divider()

                HStack {
                    Text("Saldo początkowe")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(
                        viewModel.startingBalance,
                        format: .currency(code: currencyCode)
                    )
                    .font(.caption.bold())
                }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.secondarySystemBackground))
            )
            .padding(.horizontal)
        }
        .buttonStyle(.plain)
    }


    private var monthYearSelector: some View {
        VStack(alignment: .leading, spacing: 12) {

            Text("Okres")
                .font(.headline)
                .padding(.horizontal)
            
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "calendar")
                        .foregroundColor(.blue)
                    Picker("Miesiąc", selection: $selectedMonthIndex) {
                        ForEach(monthNames.indices, id: \.self) { idx in
                            Text(monthNames[idx].capitalized).tag(idx)
                        }
                    }
                    .pickerStyle(.menu)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))

                HStack {
                    Image(systemName: "number")
                        .foregroundColor(.blue)
                    Picker("Rok", selection: $selectedYear) {
                        ForEach(yearRange, id: \.self) { year in
                            Text(String(format: "%d", year)).tag(year)
                        }
                    }
                    .pickerStyle(.menu)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.secondarySystemBackground)))
            }
            .padding(.horizontal)
        }
    }
    
    @ViewBuilder
    private var selectorContent: some View {
        Text("Okres:")
            .font(.headline)
        
        if sizeCategory < .accessibilityMedium { Spacer() }

        Picker("Miesiąc", selection: $selectedMonthIndex) {
            ForEach(monthNames.indices, id: \.self) { idx in
                Text(monthNames[idx].capitalized).tag(idx)
            }
        }
        .pickerStyle(.menu)

        Picker("Rok", selection: $selectedYear) {
            ForEach(yearRange, id: \.self) { year in
                Text(String(format: "%d", year)).tag(year)
            }
        }
        .pickerStyle(.menu)
    }

    private var categoryBudgetsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Budżety kategorii")
                .font(.headline)
                .padding(.horizontal, 16)

            ForEach(viewModel.categoryBudgets) { point in
                VStack(alignment: .leading, spacing: 4) {
                    GeometryReader { geo in
                        let fraction = calculateFraction(spent: point.spent, budget: point.budget)
                        
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(.systemGray5))
                            
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.forCategory(point.category))
                                .frame(width: geo.size.width * fraction)
                        }
                    }
                    .frame(height: 12)
                    
                    HStack(alignment: .top) {
                        Text(point.category)
                            .font(.subheadline).bold()
                        
                        Spacer()
                        
                        VStack(alignment: .trailing) {
                            Text(point.spent, format: .currency(code: currencyCode))
                            if let limit = point.budget, limit > 0 {
                                Text("z")
                                Text(limit, format: .currency(code: currencyCode))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .font(.caption2)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
    
    private var expenseTrendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Trend wydatków")
                .font(.headline)
                .padding(.horizontal, 16)

            DailyTrendChart(data: viewModel.chartData)
                .frame(minHeight: 200) 
                .padding(.horizontal, 16)
        }
    }

    private var hintsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Inteligentne podpowiedzi")
                .font(.headline)
                .padding(.horizontal)

            if aiService.isGeneratingHints && hints.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else {
                ForEach(viewModel.hints, id: \.self) { hint in
                    AIHintView(hint: hint)
                }
            }
        }
    }

    private func calculateFraction(spent: Decimal, budget: Decimal?) -> Double {
        guard let limit = budget, limit > 0 else { return 1.0 }
        let used = NSDecimalNumber(decimal: spent)
        let lim = NSDecimalNumber(decimal: limit)
        return min(used.dividing(by: lim).doubleValue, 1.0)
    }

    private func applyNewPeriod() {
        let month = selectedMonthIndex + 1
        let year = selectedYear
        viewModel.setPeriod(month: month, year: year)
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        let end = calendar.date(byAdding: .month, value: 1, to: start)!
        viewModel.loadTransactionsTrend(from: start, to: end)
        viewModel.loadCategoryBudgets(from: start, to: end)
        viewModel.updateHints(from: start, to: end)
    }
}
