import Foundation

extension Calculator {
    /// Recursive descent over the normalized bytes: expr → term → power → unary → primary.
    struct Parser {
        let c: [UInt8]
        var i = 0
        var isMath = false
        init(_ c: [UInt8]) { self.c = c }

        @inline(__always) var peek: UInt8? { i < c.count ? c[i] : nil }
        @inline(__always) func isLetter(_ x: UInt8?) -> Bool { guard let x else { return false }; return x >= 97 && x <= 122 }

        mutating func expr() -> Double? {
            guard var v = term() else { return nil }
            while let ch = peek, ch == 43 || ch == 45 {   // + -
                i += 1; isMath = true
                guard let r = term() else { return nil }
                v = ch == 43 ? v + r : v - r
            }
            return v
        }

        mutating func term() -> Double? {
            guard var v = power() else { return nil }
            while let ch = peek {
                if ch == 42 || ch == 47 || ch == 37 || (ch == 120 && !isLetter(i + 1 < c.count ? c[i + 1] : nil)) {
                    i += 1; isMath = true
                    guard let r = power() else { return nil }
                    switch ch {
                    case 47: v /= r
                    case 37: v = v.truncatingRemainder(dividingBy: r)
                    default: v *= r
                    }
                } else if ch == 40 || isLetter(ch) {   // implicit multiplication: 2(3), 2pi
                    guard let r = power() else { return nil }
                    v *= r; isMath = true
                } else { break }
            }
            return v
        }

        mutating func power() -> Double? {
            guard let b = unary() else { return nil }
            if peek == 94 {   // ^
                i += 1; isMath = true
                guard let e = power() else { return nil }
                return pow(b, e)
            }
            return b
        }

        mutating func unary() -> Double? {
            if peek == 45 { i += 1; return unary().map { -$0 } }
            if peek == 43 { i += 1; return unary() }
            guard var v = primary() else { return nil }
            if peek == 33 {   // factorial
                i += 1; isMath = true
                guard v >= 0, v <= 170, v == v.rounded() else { return nil }
                v = (1...max(1, Int(v))).reduce(1.0) { $0 * Double($1) }
            }
            return v
        }

        private func parseNumber(_ start: Int, _ end: Int) -> Double? {
            let len = end - start
            if len == 0 { return nil }
            // Fast path for integers and simple decimals up to 15 digits (no String allocation).
            if len <= 15 {
                var intVal: UInt64 = 0
                var fracDiv: Double = 1
                var seenDot = false
                var digits = 0
                for idx in start..<end {
                    let b = c[idx]
                    if b == 46 {
                        if seenDot { return nil }
                        seenDot = true
                    } else {
                        intVal = intVal &* 10 &+ UInt64(b &- 48)
                        digits += 1
                        if seenDot { fracDiv *= 10 }
                    }
                }
                if digits == 0 { return nil }
                return seenDot ? Double(intVal) / fracDiv : Double(intVal)
            }
            return Double(String(decoding: c[start..<end], as: UTF8.self))
        }

        private func matchFunction(_ start: Int, _ end: Int) -> ((Double) -> Double)? {
            let len = end - start
            switch len {
            case 2:
                if c[start] == 0x6C && c[start + 1] == 0x6E { return log }                        // ln
            case 3:
                let b0 = c[start], b1 = c[start + 1], b2 = c[start + 2]
                if b0 == 0x61 && b1 == 0x62 && b2 == 0x73 { return { abs($0) } }                  // abs
                if b0 == 0x73 && b1 == 0x69 && b2 == 0x6E { return sin }                          // sin
                if b0 == 0x73 && b1 == 0x65 && b2 == 0x6E { return sin }                          // sen
                if b0 == 0x63 && b1 == 0x6F && b2 == 0x73 { return cos }                          // cos
                if b0 == 0x74 && b1 == 0x61 && b2 == 0x6E { return tan }                          // tan
                if b0 == 0x6C && b1 == 0x6F && b2 == 0x67 { return log10 }                        // log
                if b0 == 0x65 && b1 == 0x78 && b2 == 0x70 { return exp }                          // exp
            case 4:
                let b0 = c[start], b1 = c[start + 1], b2 = c[start + 2], b3 = c[start + 3]
                if b0 == 0x73 && b1 == 0x71 && b2 == 0x72 && b3 == 0x74 { return { $0.squareRoot() } } // sqrt
                if b0 == 0x72 && b1 == 0x61 && b2 == 0x69 && b3 == 0x7A { return { $0.squareRoot() } } // raiz
                if b0 == 0x63 && b1 == 0x65 && b2 == 0x69 && b3 == 0x6C { return ceil }           // ceil
            case 5:
                let b0 = c[start], b1 = c[start + 1], b2 = c[start + 2], b3 = c[start + 3], b4 = c[start + 4]
                if b0 == 0x72 && b1 == 0x6F && b2 == 0x75 && b3 == 0x6E && b4 == 0x64 { return { $0.rounded() } } // round
                if b0 == 0x66 && b1 == 0x6C && b2 == 0x6F && b3 == 0x6F && b4 == 0x72 { return floor } // floor
            default:
                break
            }
            return nil
        }

        mutating func primary() -> Double? {
            guard let ch = peek else { return nil }
            if ch == 40 {
                i += 1
                guard let v = expr(), peek == 41 else { return nil }
                i += 1
                return v
            }
            if (ch >= 48 && ch <= 57) || ch == 46 {
                let start = i
                while let d = peek, (d >= 48 && d <= 57) || d == 46 { i += 1 }
                return parseNumber(start, i)
            }
            if isLetter(ch) {
                let start = i
                while isLetter(peek) { i += 1 }
                let len = i - start
                if len == 2 && c[start] == 0x70 && c[start + 1] == 0x69 { return .pi }            // pi
                if len == 1 && c[start] == 0x65 { return M_E }                                    // e
                guard let f = matchFunction(start, i), peek == 40 else { return nil }
                i += 1
                guard let a = expr(), peek == 41 else { return nil }
                i += 1; isMath = true
                return f(a)
            }
            return nil
        }
    }
}
