//
//  ChatbotView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 15/06/2025.
//
import SwiftUI

struct Message: Identifiable {
    let id = UUID()
    let content: String
    let isUser: Bool
}

struct AssistantView: View {
    @AppStorage("defaultCurrency") private var defaultCurrency: String = "PLN"
    @AppStorage("userBalance") private var userBalance: Double = 0.0
    @StateObject private var aiService = AIChatService()
    @State private var question: String = ""
    @State private var messages: [Message] = []
    @Environment(\.managedObjectContext) var viewContext
    @FocusState private var isTextFieldFocused: Bool
    @Environment(\.sizeCategory) var sizeCategory

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 15) {
                            if messages.isEmpty {
                                ContentUnavailableView(
                                    String(localized: "Asystent FinGenius"),
                                    systemImage: "sparkles",
                                    description: Text("Zadaj pytanie dotyczące Twoich finansów, aby rozpocząć.")
                                )
                                .padding(.top, 50)
                            }
                            ForEach(messages) { message in
                                ChatBubble(message: message)
                            }
                            if aiService.isSearching {
                                loadingIndicator
                                    .id("loadingIndicator")
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    }
                    .onChange(of: messages.count) { _, _ in
                        scrollToBottom(proxy: proxy)
                    }
                }
                inputArea
            }
            .navigationTitle("Asystent")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !messages.isEmpty {
                        Button("Wyczyść") {
                            messages.removeAll()
                        }
                        .font(.subheadline)
                    }
                }
            }
        }
    }

    private var loadingIndicator: some View {
        HStack {
            ProgressView()
                .padding(.trailing, 8)
            Text("Analizuję Twoje wydatki...")
                .font(.footnote)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.leading, 4)
    }

    private var inputArea: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(alignment: .bottom, spacing: 12) {
                TextField("Zapytaj o wydatki...", text: $question, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(12)
                    .background(Color(.systemGray6))
                    .cornerRadius(20)
                    .focused($isTextFieldFocused)
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: sizeCategory.isAccessibilityCategory ? 44 : 32))
                        .foregroundColor(question.isEmpty ? .gray : .blue)
                }
                .disabled(question.isEmpty || aiService.isSearching)
                .padding(.bottom, 4)
            }
            .padding()
            .background(.ultraThinMaterial)
        }
    }

    private func sendMessage() {
        let trimmedQuestion = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuestion.isEmpty else { return }
        
        let userMsg = Message(content: trimmedQuestion, isUser: true)
        messages.append(userMsg)
        
        let currentQuestion = trimmedQuestion
        question = ""
        isTextFieldFocused = false
        
        Task {
                let currentBalanceDecimal = Decimal(userBalance)
            
                let aiResponse = await aiService.askFinanceAI(
                    userQuery: currentQuestion,
                    context: viewContext,
                    currency: defaultCurrency,
                    currentBalance: currentBalanceDecimal
                    
                )
            
            let aiMsg = Message(content: aiResponse, isUser: false)
            await MainActor.run {
                withAnimation {
                    messages.append(aiMsg)
                }
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation {
            proxy.scrollTo(messages.last?.id, anchor: .bottom)
        }
    }
}

struct ChatBubble: View {
    let message: Message
    
    var body: some View {
        HStack {
            if message.isUser { Spacer(minLength: 40) }
            
            Text(message.content)
                .font(.body)
                .padding(12)
                .background(message.isUser ? Color.blue : Color(.systemGray5))
                .foregroundColor(message.isUser ? .white : .primary)
                .cornerRadius(18)
                .fixedSize(horizontal: false, vertical: true)
            
            if !message.isUser { Spacer(minLength: 40) }
        }
    }
}
