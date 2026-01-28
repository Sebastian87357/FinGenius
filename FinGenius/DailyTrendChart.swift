//
//  DailyTrendChart.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 23/06/2025.
//

import SwiftUI
import Charts

struct DailyTrendChart: View {
    let data: [DataPoint]
    @State private var selectedDate: Date?
    @AppStorage("defaultCurrency") private var currencyCode = "PLN"
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView
            
            Chart {
                ForEach(data) { point in
                    LineMark(
                        x: .value("Data", point.date),
                        y: .value("Kwota", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .foregroundStyle(Color.accentColor)
                    
                    AreaMark(
                        x: .value("Data", point.date),
                        y: .value("Kwota", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(gradient)
                }
                
                if let selectedDate {
                    RuleMark(x: .value("Selected", selectedDate))
                        .foregroundStyle(.gray.opacity(0.3))
                        .zIndex(-1)
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartXAxis { xAxis }
            .chartYAxis { yAxis }
            .frame(height: 220)
            .contentShape(Rectangle())
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground).opacity(0.5)))
    }
    
    private var headerView: some View {
        Group {
            if let selectedDate,
               let point = data.first(where: { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }) {
                VStack(alignment: .leading) {
                    Text(point.value, format: .currency(code: currencyCode))
                        .font(.title3.bold())
                    Text(selectedDate, format: .dateTime.day().month().year())
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Przytrzymaj wykres, aby zobaczyć detale")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(height: 50)
    }
    
    private var gradient: LinearGradient {
        LinearGradient(
            colors: [Color.accentColor.opacity(0.2), Color.accentColor.opacity(0.0)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    private var xAxis: some AxisContent {
        AxisMarks(values: .stride(by: .day, count: data.count > 10 ? 5 : 2)) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.secondary.opacity(0.2))
            AxisValueLabel(format: .dateTime.day())
        }
    }
    
    private var yAxis: some AxisContent {
        AxisMarks(position: .trailing) { value in
            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(.secondary.opacity(0.2))
            AxisValueLabel(format: .currency(code: currencyCode).precision(.fractionLength(0)))
        }
    }
}
