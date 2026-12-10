import Foundation

/// Tiny recursive-descent calculator. Only answers when the input really is math
/// (has a binary operator or a function call), so typing "2048" does not hijack results.
/// Runs on every keystroke, so the input is normalized in one pass over bytes.
public enum Calculator {
    public static let maxLength = 200

    public static func evaluate(_ input: String) -> Double? {
        guard let s = normalize(input), !s.isEmpty, s.count < maxLength else { return nil }
        var p = Parser(s)
        guard let v = p.expr(), p.i == p.c.count, p.isMath, v.isFinite else { return nil }
        return v
    }

    public static func format(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        var str = String(format: "%.10g", v)
        if str.contains("."), !str.contains("e") {
            while str.hasSuffix("0") { str.removeLast() }
            if str.hasSuffix(".") { str.removeLast() }
        }
        return str
    }

    /// Lowercases, maps × ÷ to * /, "**" to "^", drops spaces and a leading "=", and reads a
    /// comma as the decimal point unless there is already a dot ("1,5" → 1.5, "1,000.5" → 1000.5).
    /// Returns nil for anything that is not ASCII after that: it can never be math.
    static func normalize(_ input: String) -> [UInt8]? {
        var copy = input
        return copy.withUTF8 { src -> [UInt8]? in
            let count = src.count
            if count == 0 { return [] }
            var out: [UInt8] = []
            out.reserveCapacity(count)
            var hasDot = false
            var hasComma = false
            var hasMathHint = false   // digit, operator, or '('
            var i = 0
            while i < count {
                var b = src[i]
                if b >= 0x80 {
                    // UTF-8 × (0xC3 0x97) → '*', ÷ (0xC3 0xB7) → '/'
                    if b == 0xC3, i + 1 < count {
                        let b2 = src[i + 1]
                        if b2 == 0x97 { b = 0x2A; i += 2 }
                        else if b2 == 0xB7 { b = 0x2F; i += 2 }
                        else { return nil }
                    } else {
                        return nil
                    }
                } else {
                    if b >= 65 && b <= 90 { b &+= 32 }
                    // "**" → "^" before spaces are dropped, so "* *" stays invalid.
                    if b == 0x2A, i + 1 < count, src[i + 1] == 0x2A {
                        b = 0x5E
                        i += 2
                    } else {
                        i += 1
                    }
                }
                if b == 0x20 { continue }
                if b == 0x2E { hasDot = true }
                else if b == 0x2C { hasComma = true }
                if (b >= 48 && b <= 57) || b == 40 || b == 42 || b == 43 || b == 45 || b == 47 || b == 37 || b == 94 || b == 33 {
                    hasMathHint = true
                }
                out.append(b)
            }
            if !hasMathHint { return nil }
            if out.first == 0x3D { out.removeFirst() }   // leading "="
            if hasComma {
                if hasDot { out.removeAll { $0 == 0x2C } }
                else { for j in out.indices where out[j] == 0x2C { out[j] = 0x2E } }
            }
            return out
        }
    }
}
