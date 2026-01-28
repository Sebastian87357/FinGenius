//
//  Color+Category.swift
//  FinGenius
//
//  Created by Sebastian Kowalczyk on 19/06/2025.
//

import SwiftUI

private struct StringHasher: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        var x = state
        x ^= x << 13; x ^= x >> 7; x ^= x << 17
        state = x
        return x
    }
}

public extension Color {
    static func forCategory(_ category: String) -> Color {
        var hash: UInt64 = 0
        for u in category.unicodeScalars {
            hash = hash &* 31 &+ UInt64(u.value)
        }
        var rng = StringHasher(seed: hash)
        let hue = Double.random(in: 0..<1, using: &rng)
        return Color(hue: hue, saturation: 0.7, brightness: 0.8)
    }
}
