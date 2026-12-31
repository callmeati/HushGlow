import Foundation

enum L10n {
    /// Defaults to `Bundle.main`, which macOS automatically resolves to `en.lproj` or `zh-Hans.lproj`.
    /// Tests can point this at a specific `.lproj` bundle to verify both languages offline.
    static var bundle: Bundle = .main

    static func tr(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    static func fmt(_ key: String, _ args: CVarArg...) -> String {
        String(format: tr(key), locale: Locale.current, arguments: args)
    }
}
