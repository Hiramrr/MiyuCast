import Testing
@testable import MiyuCore

@Suite struct CalculatorTests {
    func calc(_ s: String) -> String? { Calculator.evaluate(s).map(Calculator.format) }

    @Test(arguments: [
        ("12*(3+4)/2", "42"), ("2^10", "1024"), ("2**10", "1024"), ("5!", "120"), ("sqrt(2)", "1.414213562"),
        ("2pi", "6.283185307"), ("3x4", "12"), ("3 × 4", "12"), ("9 ÷ 3", "3"), ("1,5*2", "3"), ("1,000.5+1", "1001.5"),
        ("=2+2", "4"), ("10^20", "1e+20"), ("1/3", "0.3333333333"), ("-3--3", "0"), ("sin(pi/2)+cos(0)", "2"),
        ("raiz(16)+abs(-1)", "5"), ("7 % 4", "3"), ("((1+2)*(3+4))^2 % 7", "0"),
    ])
    func evaluates(_ input: String, _ expected: String) {
        #expect(calc(input) == expected)
    }

    @Test(arguments: ["2048", "hola", "1/0", "abc(2)", "1.2.3+1", "* *2", "2 * * 3", "Música+1", "", "=", "171!"])
    func refusesNonMath(_ input: String) {
        #expect(calc(input) == nil)
    }
}
