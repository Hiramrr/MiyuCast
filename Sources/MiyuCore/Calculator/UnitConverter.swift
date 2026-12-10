import Foundation

/// Instant unit conversions typed straight into the launcher, in Spanish or English:
/// "100 km a mi", "72 f to c", "180 cm en ft", "16 gb a mb", "2.5 h -> min".
public enum UnitConverter {
    public struct Result: Equatable {
        public let value: Double
        public let formattedValue: String
        public let targetSymbol: String
        public let sourceLabel: String

        /// Display string, e.g. "62.14 mi" or "22.22 °C".
        public var display: String { "\(formattedValue) \(targetSymbol)" }
    }

    private enum Dimension {
        case length, mass, temperature, data, time, volume, speed
    }

    private struct Unit {
        let dimension: Dimension
        let symbol: String
        /// Multiplier to the dimension's base unit (ignored for temperature).
        let factor: Double
        let tempKind: TempKind?

        enum TempKind { case celsius, fahrenheit, kelvin }

        init(_ dimension: Dimension, _ symbol: String, _ factor: Double) {
            self.dimension = dimension
            self.symbol = symbol
            self.factor = factor
            self.tempKind = nil
        }

        init(temp: TempKind, _ symbol: String) {
            self.dimension = .temperature
            self.symbol = symbol
            self.factor = 1
            self.tempKind = temp
        }
    }

    private static let units: [String: Unit] = {
        var map: [String: Unit] = [:]
        func add(_ names: [String], _ u: Unit) {
            for n in names { map[n] = u }
        }

        // Length (base: meter)
        add(["mm", "milimetro", "milimetros", "millimeter", "millimeters"], Unit(.length, "mm", 0.001))
        add(["cm", "centimetro", "centimetros", "centimeter", "centimeters"], Unit(.length, "cm", 0.01))
        add(["m", "metro", "metros", "meter", "meters"], Unit(.length, "m", 1))
        add(["km", "kilometro", "kilometros", "kilometer", "kilometers"], Unit(.length, "km", 1000))
        add(["in", "inch", "inches", "pulg", "pulgada", "pulgadas"], Unit(.length, "in", 0.0254))
        add(["ft", "foot", "feet", "pie", "pies"], Unit(.length, "ft", 0.3048))
        add(["yd", "yard", "yards", "yarda", "yardas"], Unit(.length, "yd", 0.9144))
        add(["mi", "mile", "miles", "milla", "millas"], Unit(.length, "mi", 1609.344))

        // Mass (base: kilogram)
        add(["mg", "miligramo", "miligramos", "milligram", "milligrams"], Unit(.mass, "mg", 1e-6))
        add(["g", "gr", "gramo", "gramos", "gram", "grams"], Unit(.mass, "g", 0.001))
        add(["kg", "kilo", "kilos", "kilogramo", "kilogramos", "kilogram", "kilograms"], Unit(.mass, "kg", 1))
        add(["oz", "onza", "onzas", "ounce", "ounces"], Unit(.mass, "oz", 0.028349523125))
        add(["lb", "lbs", "libra", "libras", "pound", "pounds"], Unit(.mass, "lb", 0.45359237))
        add(["t", "ton", "tons", "tonelada", "toneladas"], Unit(.mass, "t", 1000))

        // Temperature
        add(["c", "°c", "celsius", "centigrado", "centigrados"], Unit(temp: .celsius, "°C"))
        add(["f", "°f", "fahrenheit"], Unit(temp: .fahrenheit, "°F"))
        add(["k", "kelvin"], Unit(temp: .kelvin, "K"))

        // Data (base: byte, binary 1024 steps as used in OS/RAM/files)
        add(["bit", "bits"], Unit(.data, "bit", 0.125))
        add(["b", "byte", "bytes"], Unit(.data, "B", 1))
        add(["kb", "kib", "kilobyte", "kilobytes"], Unit(.data, "KB", 1024))
        add(["mb", "mib", "megabyte", "megabytes"], Unit(.data, "MB", 1_048_576))
        add(["gb", "gib", "gigabyte", "gigabytes"], Unit(.data, "GB", 1_073_741_824))
        add(["tb", "tib", "terabyte", "terabytes"], Unit(.data, "TB", 1_099_511_627_776))
        add(["pb", "pib", "petabyte", "petabytes"], Unit(.data, "PB", 1_125_899_906_842_624))

        // Time (base: second)
        add(["ms", "milisegundo", "milisegundos", "millisecond", "milliseconds"], Unit(.time, "ms", 0.001))
        add(["s", "sec", "secs", "seg", "segundo", "segundos", "second", "seconds"], Unit(.time, "s", 1))
        add(["min", "mins", "minuto", "minutos", "minute", "minutes"], Unit(.time, "min", 60))
        add(["h", "hr", "hrs", "hora", "horas", "hour", "hours"], Unit(.time, "h", 3600))
        add(["d", "dia", "dias", "day", "days"], Unit(.time, "d", 86400))
        add(["wk", "wks", "sem", "semana", "semanas", "week", "weeks"], Unit(.time, "sem", 604800))

        // Volume (base: liter)
        add(["ml", "mililitro", "mililitros", "milliliter", "milliliters"], Unit(.volume, "mL", 0.001))
        add(["l", "lt", "lts", "litro", "litros", "liter", "liters"], Unit(.volume, "L", 1))
        add(["gal", "galon", "galones", "gallon", "gallons"], Unit(.volume, "gal", 3.785411784))
        add(["floz", "ozfl"], Unit(.volume, "fl oz", 0.0295735295625))
        add(["cup", "cups", "taza", "tazas"], Unit(.volume, "tazas", 0.2365882365))

        // Speed (base: m/s)
        add(["m/s", "mps"], Unit(.speed, "m/s", 1))
        add(["km/h", "kmh", "kph"], Unit(.speed, "km/h", 1.0 / 3.6))
        add(["mph"], Unit(.speed, "mph", 0.44704))
        add(["kn", "kt", "kts", "nudo", "nudos", "knot", "knots"], Unit(.speed, "kn", 0.5144444444))

        return map
    }()

    private static let connectors: Set<String> = ["a", "en", "to", "in", "->"]

    /// Parses and converts inputs like "100 km a mi", "72°F to C", "-10 c a f", "1,5kg en lb".
    public static func convert(_ input: String) -> Result? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 4, trimmed.count <= 80 else { return nil }
        guard let first = trimmed.first, first.isNumber || first == "-" || first == "+" || first == "." else { return nil }

        let folded = trimmed.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let tokens = folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard tokens.count == 3 || tokens.count == 4 else { return nil }

        let numberToken: String
        let fromToken: String
        let connector: String
        let toToken: String

        if tokens.count == 4 {
            numberToken = tokens[0]
            fromToken = tokens[1]
            connector = tokens[2]
            toToken = tokens[3]
        } else {
            // Compact form like "100km a mi" or "72°f to c"
            guard let split = splitNumberAndUnit(tokens[0]) else { return nil }
            numberToken = split.number
            fromToken = split.unit
            connector = tokens[1]
            toToken = tokens[2]
        }

        guard connectors.contains(connector) else { return nil }
        guard let value = parseNumber(numberToken), value.isFinite else { return nil }
        guard let from = units[fromToken], let to = units[toToken] else { return nil }
        guard from.dimension == to.dimension, from.symbol != to.symbol else { return nil }

        let converted: Double
        if let fTemp = from.tempKind, let tTemp = to.tempKind {
            converted = convertTemperature(value, from: fTemp, to: tTemp)
        } else {
            converted = value * from.factor / to.factor
        }
        guard converted.isFinite else { return nil }

        let formatted = format(converted)
        return Result(
            value: converted,
            formattedValue: formatted,
            targetSymbol: to.symbol,
            sourceLabel: "\(Calculator.format(value)) \(from.symbol) → \(to.symbol)"
        )
    }

    private static func splitNumberAndUnit(_ token: String) -> (number: String, unit: String)? {
        var idx = token.startIndex
        if idx < token.endIndex, token[idx] == "-" || token[idx] == "+" {
            idx = token.index(after: idx)
        }
        let numStart = idx
        while idx < token.endIndex {
            let ch = token[idx]
            if ch.isNumber || ch == "." || ch == "," {
                idx = token.index(after: idx)
            } else {
                break
            }
        }
        guard idx > numStart, idx < token.endIndex else { return nil }
        return (String(token[..<idx]), String(token[idx...]))
    }

    private static func parseNumber(_ s: String) -> Double? {
        var norm = s
        if norm.contains(",") {
            if norm.contains(".") { norm.removeAll { $0 == "," } }
            else { norm = norm.replacingOccurrences(of: ",", with: ".") }
        }
        return Double(norm)
    }

    private static func convertTemperature(_ v: Double, from: Unit.TempKind, to: Unit.TempKind) -> Double {
        let celsius: Double
        switch from {
        case .celsius: celsius = v
        case .fahrenheit: celsius = (v - 32) * 5 / 9
        case .kelvin: celsius = v - 273.15
        }
        switch to {
        case .celsius: return celsius
        case .fahrenheit: return celsius * 9 / 5 + 32
        case .kelvin: return celsius + 273.15
        }
    }

    private static func format(_ v: Double) -> String {
        let cleaned = abs(v) < 1e-12 ? 0 : v
        if abs(cleaned - cleaned.rounded()) < 1e-9, abs(cleaned) < 1e15 {
            return String(Int64(cleaned.rounded()))
        }
        let absV = abs(cleaned)
        let str: String
        if absV >= 1000 || absV < 0.001 {
            str = String(format: "%.6g", cleaned)
        } else {
            str = String(format: "%.4f", cleaned)
        }
        var out = str
        if out.contains("."), !out.contains("e") {
            while out.hasSuffix("0") { out.removeLast() }
            if out.hasSuffix(".") { out.removeLast() }
        }
        return out
    }
}
