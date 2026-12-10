import Foundation

/// What choosing a result does.
public enum Action {
    case openApp(URL)
    case open(URL)
    case run(() -> Void)
    case copy(String)
}
