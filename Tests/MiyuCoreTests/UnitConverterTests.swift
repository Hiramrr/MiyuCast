import Testing
@testable import MiyuCore

@Suite struct UnitConverterTests {
    @Test(arguments: [
        ("100 km a mi", "62.1371", "mi"),
        ("100km a mi", "62.1371", "mi"),
        ("72 f a c", "22.2222", "°C"),
        ("0 c to f", "32", "°F"),
        ("-40 c a f", "-40", "°F"),
        ("100 °C en K", "373.15", "K"),
        ("16 gb a mb", "16384", "MB"),
        ("2.5 h a min", "150", "min"),
        ("1,5 kg to lb", "3.3069", "lb"),
        ("180 cm -> ft", "5.9055", "ft"),
        ("100 km/h a mph", "62.1371", "mph"),
        ("1 gal a l", "3.7854", "L"),
    ])
    func convertsCommonUnits(_ input: String, _ expectedValue: String, _ expectedSymbol: String) {
        let r = UnitConverter.convert(input)
        #expect(r != nil, "expected conversion for \(input)")
        #expect(r?.formattedValue == expectedValue)
        #expect(r?.targetSymbol == expectedSymbol)
    }

    @Test(arguments: [
        "100 km a kg",      // incompatible dimensions
        "10 km a km",       // same unit
        "hola a mundo",     // not a number
        "2048",             // plain number
        "100 km",           // missing target
        "12*45",            // math, not conversion
    ])
    func refusesInvalidConversions(_ input: String) {
        #expect(UnitConverter.convert(input) == nil)
    }
}
