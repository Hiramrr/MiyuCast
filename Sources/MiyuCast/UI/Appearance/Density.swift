import CoreGraphics

/// Row height of the result list.
enum Density: String, CaseIterable {
    case comfortable, compact

    var name: String { self == .comfortable ? "Cómoda" : "Compacta" }
    var rowHeight: CGFloat { self == .comfortable ? 46 : 34 }
}
