import Foundation

/// Tiny recursive-descent calculator. Only answers when the input really is math
/// (has a binary operator or a function call), so typing "2048" does not hijack results.
enum Calculator {
    static func evaluate(_ input: String) -> Double? {
        var s = input.lowercased()
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "**", with: "^")
            .replacingOccurrences(of: " ", with: "")
        if s.hasPrefix("=") { s.removeFirst() }
        if !s.contains(".") { s = s.replacingOccurrences(of: ",", with: ".") } else { s = s.replacingOccurrences(of: ",", with: "") }
        guard !s.isEmpty, s.count < 200 else { return nil }
        var p = Parser(Array(s.utf8))
        guard let v = p.expr(), p.i == p.c.count, p.isMath, v.isFinite else { return nil }
        return v
    }

    static func format(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        var str = String(format: "%.10g", v)
        if str.contains("."), !str.contains("e") {
            while str.hasSuffix("0") { str.removeLast() }
            if str.hasSuffix(".") { str.removeLast() }
        }
        return str
    }

    private struct Parser {
        let c: [UInt8]
        var i = 0
        var isMath = false
        init(_ c: [UInt8]) { self.c = c }

        var peek: UInt8? { i < c.count ? c[i] : nil }
        func isLetter(_ x: UInt8?) -> Bool { guard let x else { return false }; return x >= 97 && x <= 122 }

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
                return Double(String(decoding: c[start..<i], as: UTF8.self))
            }
            if isLetter(ch) {
                let start = i
                while isLetter(peek) { i += 1 }
                let name = String(decoding: c[start..<i], as: UTF8.self)
                switch name {
                case "pi": return .pi
                case "e": return M_E
                default: break
                }
                let fns: [String: (Double) -> Double] = [
                    "sqrt": { $0.squareRoot() }, "raiz": { $0.squareRoot() }, "abs": { abs($0) },
                    "sin": sin, "cos": cos, "tan": tan, "sen": sin, "ln": log, "log": log10,
                    "exp": exp, "round": { $0.rounded() }, "floor": floor, "ceil": ceil,
                ]
                guard let f = fns[name], peek == 40 else { return nil }
                i += 1
                guard let a = expr(), peek == 41 else { return nil }
                i += 1; isMath = true
                return f(a)
            }
            return nil
        }
    }
}
