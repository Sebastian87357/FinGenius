//
//  AIHintView.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 17/06/2025.
//

import SwiftUI

struct AIHintView: View {
    let hint: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb.fill")
                .symbolEffect(.pulse, options: .repeating)
                .foregroundColor(.yellow)
                .font(.system(size: 18))

            Text(hint)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .lineLimit(5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.secondarySystemBackground))
                .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
        }
        .padding(.horizontal)
    }
}
