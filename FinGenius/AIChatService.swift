//
//  AIChatService.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 12/11/2025.
//

import Foundation
import CoreData
import UIKit
import SwiftUI

struct UniversalAIResponse: Codable {
    let choices: [Choice]?

    struct Choice: Codable {
        let message: Message
    }
    struct Message: Codable {
        let content: String
    }

    var textResponse: String {
        return choices?.first?.message.content ?? ""
    }
}

struct AIGoalAdvice: Identifiable {
    let id = UUID()
    let goalID: NSManagedObjectID
    let title: String
    let explanation: String
    let suggestedPercent: Double?
}

struct AISavingsAdvisorResult {
    let summary: String
    let advices: [AIGoalAdvice]
}

struct NBPResponse: Decodable {
    let rates: [NBPRate]
}

struct NBPRate: Decodable {
    let mid: Double
}

enum CurrencyRateResult {
    case success(Double)
    case unsupported
}

extension CurrencyRateResult {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}


@MainActor
class AIChatService: ObservableObject {
    
    //Testowane Modele:
    //google/gemini-2.5-pro
    //anthropic/claude-3.5-sonnet
    //openai/gpt-4o-mini
    //qwen/qwen2.5-vl-72b-instruct
    //meta-llama/llama-3.2-90b-vision-instruct
    
        @Published var activeModelID: String = "anthropic/claude-3.5-sonnet"
        
        private let openRouterKey =  "Klucz od api openRouter"
        private let openRouterURL = "https://openrouter.ai/api/v1/chat/completions"
        private var currentLanguage: String {
        let preferredLanguage = Locale.preferredLanguages.first ?? "pl"
        return preferredLanguage.hasPrefix("pl") ? "Polish" : "English"
    }
    
    @Published var isSearching = false
    @Published var lastHints: [String] = []
    private var lastStatsHash: String = ""
    @Published var isGeneratingHints = false
    
    
    
    func askFinanceAI(
        userQuery: String,
        context: NSManagedObjectContext,
        currency: String,
        currentBalance: Decimal
    ) async -> String {
        await MainActor.run { isSearching = true }
        defer { Task { await MainActor.run { isSearching = false } } }
        let systemLanguage = Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "en") ?? "English"
        let allTransactions = (try? context.fetch(NSFetchRequest<Transaction>(entityName: "Transaction"))) ?? []
        let allGoals = (try? context.fetch(NSFetchRequest<Goal>(entityName: "Goal"))) ?? []
        let allBalanceRecords = (try? context.fetch(NSFetchRequest<BalanceRecord>(entityName: "BalanceRecord"))) ?? []
        let goalsContext = allGoals.map {
            let current = ($0.currentAmount as Decimal? ?? 0.0)
            let target = ($0.targetAmount as Decimal? ?? 0.0)
            return "- Cel: \($0.name ?? "Cel"), Postęp: \(current.formatted())/\(target.formatted()) \(currency)"
        }.joined(separator: "\n")
        let balanceHistory = allBalanceRecords.sorted(by: { ($0.timestamp ?? Date()) > ($1.timestamp ?? Date()) }).map {
            let m = $0.month
            let y = $0.year
            let amt = $0.amount as Decimal? ?? 0.0
            return "- Okres: \(m)/\(y), Kwota: \(amt.formatted()) \(currency) (Zapisano: \($0.timestamp?.formatted() ?? "??"))"
        }.joined(separator: "\n")
        
        let detectionPrompt = "Z poniższego zapytania wyodrębnij tylko 3-literowy kod waluty ISO (np. USD, EUR, GBP), o którą pyta użytkownik. Jeśli nie pyta o konkretną walutę, zwróć kod: \(currency). Zapytanie: '\(userQuery)'"
        let targetCurrency = await getRawResponse(for: detectionPrompt).trimmingCharacters(in: .whitespacesAndNewlines)
        let rateResult = await fetchRate(from: currency, to: targetCurrency)
        let rate: Double
        let rateInfo: String
        let convertedBalance: Double
        switch rateResult {
        case .success(let r):
            rate = r
            rateInfo = "1 \(currency) = \(r) \(targetCurrency)"
            convertedBalance = (currentBalance as NSDecimalNumber).doubleValue * r
        case .unsupported:
            rate = 1.0
            rateInfo = "⚠️ Waluta \(targetCurrency) nieobsługiwana przez NBP"
            convertedBalance = (currentBalance as NSDecimalNumber).doubleValue
        }
        let transactionsContext = allTransactions.map {
            let amount = $0.amount as Double? ?? 0.0

            let convertedAmount =
                (rateResult.isSuccess)
                ? amount * rate
                : amount
            return "[\($0.date?.formatted(date: .numeric, time: .omitted) ?? "??")] " +
                   "\(amount) \(currency) → " +
                   "\(String(format: "%.2f", convertedAmount)) \(targetCurrency) | " +
                   "Kat: \($0.categoryName ?? "-") | Notatka: \($0.note ?? "")"
        }
        .joined(separator: "\n")
    
        let prompt = """
            SYSTEM: Jesteś FinGenius , Odpowiadaj w języku: \(systemLanguage).
            
            AKTUALNY STATUS (PRAWDA SYSTEMOWA):
            - BIEŻĄCE SALDO: \(currentBalance.formatted(.currency(code: currency)))
            - WALUTA: \(currency)
            - Kurs wymiany: \(rateInfo)
            - DZISIAJ: \(Date().formatted(date: .complete, time: .omitted))
            
            Saldo (przeliczone):
                \(convertedBalance)
            
            HISTORIA ZAPISÓW SALDA (BalanceRecord):
            \(balanceHistory.isEmpty ? "Brak historycznych zapisów salda." : balanceHistory)
            
            CELE OSZCZĘDNOŚCIOWE:
            \(goalsContext.isEmpty ? "Brak aktywnych celów." : goalsContext)
            
            PEŁNA LISTA TRANSAKCJI:
            \(transactionsContext.isEmpty ? "Brak transakcji w bazie." : transactionsContext)
            
            ZADANIE:
            Jesteś analitykiem. Jeśli użytkownik zapyta o trend (np. "czy oszczędzam więcej niż w zeszłym miesiącu"), porównaj dane z sekcji 'BalanceRecord' z historią 'Transactions'. 
            Zawsze podawaj precyzyjne kwoty. Nie zmyślaj liczb.
            Zawsze staraj sie odpowiadać krótką odpowiedzią bez wyjaśnienia.
            
            ZAPYTANIE UŻYTKOWNIKA: "\(userQuery)"
            """
        
        return await getRawResponse(for: prompt)
    }

    func generateSmartHints(currentMap: [String: Decimal], prevMap: [String: Decimal], currency: String, startingBalance:Decimal ) async -> [String] {
        guard !isGeneratingHints else { return lastHints }
        let statsString = currentMap.map { "\($0.key):\($0.value)" }.sorted().joined() + currency
        if statsString == lastStatsHash && !lastHints.isEmpty {
            return lastHints
        }
        guard !currentMap.isEmpty else {
            let message = String(localized: "Brak wydatków. Dodaj coś, aby otrzymać analizę.")
            return ["👋 \(message)"]
        }
        await MainActor.run { isGeneratingHints = true }
        defer { Task { @MainActor in isGeneratingHints = false } }
        let currentTotal = currentMap.values.reduce(0, +)
        let availableBalance = startingBalance - currentTotal
        let usedPercent = startingBalance > 0
            ? (currentTotal / startingBalance * 100)
            : 0
        let prevTotal = prevMap.values.reduce(0, +)
        let topCategory = currentMap.max(by: { $0.value < $1.value })
        let topCatName = topCategory?.key ?? ""
        let topCatValue = topCategory?.value ?? 0
        let topCatPercent = currentTotal > 0 ? (topCatValue / currentTotal * 100) : 0
        let totalDiff = currentTotal - prevTotal
        let diffStatus = totalDiff >= 0 ? "wzrost o \(totalDiff)" : "spadek o \(abs(totalDiff))"
        let stats = currentMap.map { "\($0.key): \($0.value) \(currency)" }.joined(separator: ", ")

        let prompt = """
        Jesteś analitykiem finansowym FinGenius. Odpowiadaj w języku: \(currentLanguage).

        Oto TWOJE JEDYNE ŹRÓDŁO PRAWDY (Dane systemowe):

        1. Saldo początkowe miesiąca: \(startingBalance) \(currency)
        2. Wydano w tym miesiącu: \(currentTotal) \(currency)
        3. Pozostało: \(availableBalance) \(currency)
        4. Wykorzystanie budżetu: \(usedPercent.formatted(.number.precision(.fractionLength(0))))%
        5. Zmiana vs poprzedni miesiąc: \(diffStatus)
        6. Największa kategoria: \(topCatName) (\(topCatValue) \(currency)), \(topCatPercent.formatted(.number.precision(.fractionLength(0))))%
        7. Pełna lista kategorii: \(stats)

        TWOJE ZADANIE:
        Stwórz 3 konkretne podpowiedzim, mają być to tylko podpowiedzi na podstawie dostepnych danych.

        ZASADY:
        - Jeśli wykorzystanie > 80% → ostrzeż.
        - Jeśli < 50% → wskaż nadwyżkę.
        - Jeśli największa kategoria > 40% → wskaż ryzyko.
        - Zawsze używaj liczb lub procentów.

        FORMAT:
        - 1 zdanie
        - zaczynaj od emoji
        - max 30 słów
        """
        
        let rawResponse = await getRawResponse(for: prompt)
        // ... parsowanie odpowiedzi
        
        
        let hints = rawResponse.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        
        let finalHints = Array(hints.prefix(3))
        
        await MainActor.run {
            self.lastStatsHash = statsString
            self.lastHints = finalHints
        }
        
        return finalHints
    }

    func parseCSVWithAI(rawContent: String, currency: String) async -> String {
        let currentYear = Calendar.current.component(.year, from: Date())
        await MainActor.run { isSearching = true }

        let prompt = """
        Jesteś silnikiem ETL. Ekstrahuj WYDATKI i zwróć format: DATA;KWOTA_SUROWA;WALUTA_ISO;KATEGORIA;NOTATKA.
        Język odpowiedzi: \(currentLanguage).

        LOGIKA:
        1. Szukaj wydatków (kwoty ujemne, płatności kartą). Ignoruj wpływy.
        2. DATA: Konwertuj na RRRR-MM-DD. Jeśli brak roku, użyj \(currentYear).
        3. KWOTA_SUROWA: Liczba dodatnia z kropką (np. 15.50).
        4. WALUTA_ISO: Rozpoznaj walutę transakcji (np. PLN, EUR, USD). Jeśli nie ma w wierszu, załóż PLN.
        5. KATEGORIA: Jedno słowo (np. Jedzenie, Transport, Rozrywka, Dom, Zdrowie, Inne).
        6. NOTATKA: Nazwa odbiorcy/sklepu.

        WYNIK: TYLKO linie rozdzielone średnikiem. Zero komentarzy.
        DANE:
        \(rawContent.prefix(4500))
        """

        let aiResponse = await getRawResponse(for: prompt)
        
        // ... przetwarzanie linii i konwersja walut
        
        let lines = aiResponse.components(separatedBy: .newlines)
        var processedLines: [String] = []

        for line in lines {
            let parts = line.components(separatedBy: ";")
            guard parts.count >= 5 else { continue }

            let date = parts[0]
            let rawAmount = Double(parts[1]) ?? 0.0
            let sourceCurrency = parts[2].trimmingCharacters(in: .whitespaces)
            let category = parts[3]
            let note = parts[4]
            var finalAmount = rawAmount
            
            if sourceCurrency != currency {

                switch await fetchRate(from: sourceCurrency, to: currency) {

                case .success(let rate):
                    finalAmount = rawAmount * rate

                case .unsupported:
                    return "🤖 AI: Waluta \(sourceCurrency) nie jest obsługiwana przez NBP. Import przerwany."
                }
            }

            let formattedLine = "\(date);\(String(format: "%.2f", finalAmount));\(category);\(note) (\(sourceCurrency))"
            processedLines.append(formattedLine)
        }

        await MainActor.run { isSearching = false }
        return processedLines.joined(separator: "\n")
    }
    
    
    func scanReceiptWithAI(image: UIImage, currency: String) async -> String {
        await MainActor.run { isSearching = true }
        
        guard let imageData = image.jpegData(compressionQuality: 0.5)?.base64EncodedString() else {
            await MainActor.run { isSearching = false }
            return ""
        }

        let prompt = """
        Analizuj ten paragon z najwyższą precyzją. Jeśli obraz nie przedstawia paragonu lub nie ma na nim cen, zwróć słowo "BŁĄD".
        BARDZO WAŻNE: Odpowiadaj WYŁĄCZNIE w języku: \(currentLanguage). 
        Jeśli język to Polish, nie używaj słów angielskich.

        ZADANIA:
        1. Zidentyfikuj sklep, datę oraz listę produktów.
        2. Rozpoznaj walutę paragonu i podaj jej kod ISO (np. PLN, EUR, USD, GBP, CHF).
        3. Stwórz JEDNOSŁOWNĄ kategorię (np. Zakupy, Auto, Dom, Zdrowie).
        
        WYNIK (TYLKO JEDNA LINIA):
        DATA;KWOTA_SUROWA;WALUTA_ISO;KATEGORIA;SKLEP
        
        ZASADY:
        - DATA: RRRR-MM-DD.
        - KWOTA_SUROWA: Liczba z kropką (np. 12.99). Nie przeliczaj jej jeszcze.
        - WALUTA_ISO: 3-literowy kod waluty z paragonu.
        """

        let rawResponse = await getRawResponse(for: prompt, imageBase64: imageData)
        
        // ... parsowanie odpowiedzi i konwersja walut.

        if rawResponse.contains("BŁĄD") || rawResponse.isEmpty {
            await MainActor.run { isSearching = false }
            return "BŁĄD"
        }
        let parts = rawResponse.components(separatedBy: ";")
        guard parts.count >= 5 else {
            await MainActor.run { isSearching = false }
            return rawResponse
        }
        let date = parts[0]
        let rawAmount = Double(parts[1]) ?? 0.0
        let sourceCurrency = parts[2].trimmingCharacters(in: .whitespaces)
        let category = parts[3]
        let shop = parts[4]

        var finalAmount = rawAmount
        var rateNote = ""

        if sourceCurrency != currency {
            switch await fetchRate(from: sourceCurrency, to: currency) {

            case .success(let rate):
                finalAmount = rawAmount * rate
                rateNote = " (Kurs NBP \(sourceCurrency)/\(currency): \(rate))"

            case .unsupported:
                await MainActor.run { isSearching = false }
                return "🤖 AI: Waluta \(sourceCurrency) nie jest obsługiwana przez NBP. Kwota nie została przeliczona."
            }
        }

        await MainActor.run { isSearching = false }

        return "\(date);\(String(format: "%.2f", finalAmount));\(category);\(shop)\(rateNote)"
    }
    
    func generateSavingsAdvisor(
        context: NSManagedObjectContext,
        currency: String
    ) async -> AISavingsAdvisorResult {
        let systemLanguage = Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "en") ?? "English"
        let snapshots = (try? context.fetch(
            NSFetchRequest<SavingsSnapshot>(entityName: "SavingsSnapshot")
        )) ?? []
        let goals = (try? context.fetch(
            NSFetchRequest<Goal>(entityName: "Goal")
        )) ?? []
        let goalMap: [String: NSManagedObjectID] =
            goals.reduce(into: [:]) { dict, goal in
                if let name = goal.name {
                    dict[name] = goal.objectID
                }
            }
        let monthsContext = snapshots
            .sorted { ($0.year, $0.month) < ($1.year, $1.month) }
            .map {
                let value = $0.monthSavings?.decimalValue ?? 0
                return "- \($0.month)/\($0.year): oszczędzono \(value.formatted()) \(currency)"
            }
            .joined(separator: "\n")
        let goalsContext = goals.map {
            let current = $0.currentAmount?.decimalValue ?? 0
            let target  = $0.targetAmount?.decimalValue ?? 0
            let percent = Int($0.autoAllocationPercent * 100)
            return "- Cel: \($0.name ?? "—"), \(current.formatted()) / \(target.formatted()) \(currency), \(percent)%"
        }
        .joined(separator: "\n")
        let prompt = """
        Jesteś analitycznym doradcą finansowym w aplikacji FinGenius.
        Twoim zadaniem jest OCENA i EWENTUALNA KOREKTA procentowego podziału oszczędności między cele.
        Odpowiadaj w języku: \(systemLanguage).
        KLUCZOWA ZASADA:
        - ZAWSZE analizuj podział w kontekście PEŁNYCH 100% miesięcznych oszczędności.
        - Jeśli suma aktualnych procentów < 100%, oceń czy pozostała część jest uzasadniona.
        - Jeśli proponujesz zmiany, Twoje sugestie POWINNY razem prowadzić do logicznego wykorzystania 100%.
        KIEDY NIE DAWAĆ SUGESTII:
        - Jeśli uznasz, że obecny podział procentów jest rozsądny,
        - cele są osiągalne w akceptowalnym czasie,
        - a brakujące procenty (jeśli istnieją) są uzasadnione elastycznością,
        WÓWCZAS:
        - ZWRÓĆ TYLKO PODSUMOWANIE
        - NIE ZWRACAJ żadnej linii zaczynającej się od „SUGESTIA:”
        KIEDY DAWAĆ SUGESTIE:
        - Jeśli którykolwiek cel jest zagrożony czasowo,
        - jeśli procenty są zbyt niskie lub nieproporcjonalne,
        - jeśli duża część 100% pozostaje niewykorzystana bez uzasadnienia,
        WÓWCZAS:
        - ZWRÓĆ PODSUMOWANIE
        - ORAZ JEDNĄ LUB WIĘCEJ LINII „SUGESTIA:”
        ZASADY:
        - Nie sugeruj inwestycji ani wydatków.
        - Skup się wyłącznie na procentach.
        - Nigdy nie przekraczaj 100% w proponowanych zmianach.
        - Jeśli proponujesz zmianę, podaj KONKRETNY NOWY PROCENT.
        - Odpowiadaj konkretnie i zwięźle.
        HISTORIA OSZCZĘDNOŚCI (miesięczne):
        \(monthsContext)
        CELE I AKTUALNE PROCENTY:
        \(goalsContext.isEmpty ? "Brak aktywnych celów." : goalsContext)
        FORMAT ODPOWIEDZI:
        PODSUMOWANIE: <krótka ocena całego podziału>
        (opcjonalnie, tylko jeśli potrzebne)
        SUGESTIA: <NAZWA_CELU> | <konkretne uzasadnienie> | <NOWY PROCENT>
        PRZYKŁADY:
        PODSUMOWANIE: Obecny podział jest spójny i pozwala realizować cele w realistycznym tempie.
        PODSUMOWANIE: Duża część oszczędności nie jest celowo alokowana, co spowalnia realizację celów.
        SUGESTIA: Wakacje | Zbyt niski udział przy dostępnym budżecie | 25%
        SUGESTIA: Poduszka | Warto wykorzystać niewykorzystaną część oszczędności | 30%
        """
        let raw = await getRawResponse(for: prompt)
        print("🤖 AI RAW RESPONSE:\n\(raw)")
        let lines = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let summary =
            lines.first(where: { $0.lowercased().contains("podsumowanie") })?
                .components(separatedBy: ":")
                .dropFirst()
                .joined(separator: ":")
                .trimmingCharacters(in: .whitespaces)
            ?? lines.first
            ?? "Brak podsumowania."
        var advices: [AIGoalAdvice] = []
        var buffer: String?
        for line in lines {
            if line.uppercased().hasPrefix("SUGESTIA:") {
                if let candidate = buffer {
                    parseCandidate(candidate)
                }
                buffer = line
                if line.contains("|") {
                    parseCandidate(line)
                    buffer = nil
                }
                continue
            }
            if let existing = buffer {
                let combined = existing + " " + line
                buffer = combined
                if combined.contains("|") {
                    parseCandidate(combined)
                    buffer = nil
                }
            }
        }

        
        func parseCandidate(_ candidate: String) {
            let clean = candidate
                .replacingOccurrences(of: "SUGESTIA:", with: "")
                .trimmingCharacters(in: .whitespaces)

            let parts = clean
                .components(separatedBy: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }

            guard parts.count >= 2,
                  let goalID = goalMap[parts[0]] else {
                return
            }

            let percent = parts.count >= 3
                ? Double(
                    parts[2]
                        .replacingOccurrences(of: "%", with: "")
                        .replacingOccurrences(of: ",", with: ".")
                  )
                : nil

            advices.append(
                AIGoalAdvice(
                    goalID: goalID,
                    title: parts[0],
                    explanation: parts[1],
                    suggestedPercent: percent.map { $0 / 100 }
                )
            )
        }


        return AISavingsAdvisorResult(
            summary: summary,
            advices: advices
        )
    }


    
    func prepareMap(for transactions: [Transaction]) -> [String: Decimal] {
        var summary: [String: Decimal] = [:]
        for tx in transactions {
            let category = tx.categoryName ?? "Inne"
            let amount = Decimal(tx.amount)
            summary[category, default: 0] += amount
        }
        return summary
    }

    private func getRawResponse(for prompt: String, imageBase64: String? = nil) async -> String {
        guard let url = URL(string: openRouterURL) else { return "" }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(openRouterKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("FinGenius-App", forHTTPHeaderField: "HTTP-Referer")
        var contentArray: [[String: Any]] = [
            ["type": "text", "text": prompt]
        ]
        if let base64 = imageBase64 {
            contentArray.append([
                "type": "image_url",
                "image_url": ["url": "data:image/jpeg;base64,\(base64)"]
            ])
        }
        let payload: [String: Any] = [
            "model": activeModelID,
            "messages": [
                ["role": "user", "content": contentArray]
            ],
            "temperature": 0.3
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let result = try? JSONDecoder().decode(UniversalAIResponse.self, from: data)
            return result?.textResponse ?? ""
        } catch {
            print("❌ OpenRouter Error: \(error)")
            return ""
        }
    }
   
    func fetchRate(from base: String, to target: String) async -> CurrencyRateResult {

        let from = base.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let to   = target.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if from == to {
            return .success(1.0)
        }

        guard
            let fromPLN = await fetchNBPRateToPLN(from),
            let toPLN   = await fetchNBPRateToPLN(to)
        else {
            return .unsupported
        }

        return .success(fromPLN / toPLN)
    }


    private func fetchNBPRateToPLN(_ code: String) async -> Double? {

        let currency = code.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if currency == "PLN" {
            return 1.0
        }

        let urlString =
          "https://api.nbp.pl/api/exchangerates/rates/A/\(currency)?format=json"

        guard let url = URL(string: urlString) else {
            return nil
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(NBPResponse.self, from: data)
            return response.rates.first?.mid
        } catch {
            return nil
        }
    }
}
