import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.sizeCategory) var sizeCategory

    @AppStorage("appThemeMode") private var appThemeMode: Int = 0
    @AppStorage("defaultCurrency") private var defaultCurrency: String = "PLN"

    private let availableCurrencies = ["PLN", "EUR", "USD"]

    private var preferredScheme: ColorScheme? {
        switch appThemeMode {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some View {
        NavigationView {
            Form {
                appearanceSection
                currencySection
                aboutSection
            }
            .navigationTitle("Ustawienia")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gotowe") { dismiss() }
                }
            }
        }
        .preferredColorScheme(preferredScheme)
        .animation(.easeInOut, value: appThemeMode)
    }

    private var appearanceSection: some View {
        Section(header: Text("Wygląd")) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Motyw")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                if sizeCategory.isAccessibilityCategory {
                    Picker("Wybierz motyw", selection: $appThemeMode) {
                        Text("Systemowy").tag(0)
                        Text("Jasny").tag(1)
                        Text("Ciemny").tag(2)
                    }
                    .pickerStyle(.menu)
                } else {
                    Picker("Motyw", selection: $appThemeMode) {
                        Text("System").tag(0)
                        Text("Jasny").tag(1)
                        Text("Ciemny").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var currencySection: some View {
        Section(header: Text("Waluta")) {
            Picker("Domyślna waluta", selection: $defaultCurrency) {
                ForEach(availableCurrencies, id: \.self) { currency in
                    Text(currency)
                }
            }
            .pickerStyle(.menu)
        }
    }

    private var aboutSection: some View {
        Section(header: Text("O aplikacji")) {
            AdaptiveLabeledContent(
                label: String(localized: "Nazwa"),
                value: Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "FinGenius"
            )
            AdaptiveLabeledContent(
                label: String(localized: "Wersja"),
                value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            )
            AdaptiveLabeledContent(
                label: String(localized: "Developer"),
                value: "Sebastian Kowalczyk"
            )
        }
    }
}

struct AdaptiveLabeledContent: View {
    @Environment(\.sizeCategory) var sizeCategory
    let label: String
    let value: String

    var body: some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(alignment: .leading, spacing: 4) {
                Text(label)
                Text(value)
                    .foregroundColor(.secondary)
                    .font(.subheadline)
            }
            .padding(.vertical, 4)
        } else {
            HStack {
                Text(label)
                Spacer()
                Text(value)
                    .foregroundColor(.secondary)
            }
        }
    }
}
