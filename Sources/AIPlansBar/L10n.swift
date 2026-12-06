import Foundation

/// Looks up a localized string inside the SwiftPM module resource bundle.
func L(_ key: String) -> String {
    NSLocalizedString(key, bundle: .module, comment: "")
}
