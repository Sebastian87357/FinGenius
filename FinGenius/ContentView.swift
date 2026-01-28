//
//  ContentView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("Start", systemImage: "house")
                }
            TransactionsListView()
                .tabItem {
                    Label("Wydatki", systemImage: "list.bullet")
                }
            GoalsView()
                .tabItem {
                    Label("Cele", systemImage: "target")
                }
            AssistantView()
                .tabItem {
                    Label("Asystent", systemImage: "message")
                }
        }
    }
}
