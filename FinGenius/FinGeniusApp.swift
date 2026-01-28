//
//  FinGeniusApp.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//

import SwiftUI
import CoreData

@main
struct FinGeniusApp: App {
    private let persistenceController = PersistenceController.shared
    @AppStorage("appThemeMode") private var appThemeMode = 0

    @StateObject
      private var dashboardVM = DashboardViewModel(
          context: PersistenceController.shared.container.viewContext
      )
    
    private var preferredScheme: ColorScheme? {
        switch appThemeMode {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(
                    \.managedObjectContext,
                    persistenceController.container.viewContext
                )
                .environmentObject(dashboardVM)
                .preferredColorScheme(preferredScheme)
        }
    }
}
