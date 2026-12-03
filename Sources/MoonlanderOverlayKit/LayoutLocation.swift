import Foundation

/// Where the overlay finds its keymap at runtime, and where an imported layout is kept.
///
/// Resolution order:
/// 1. `MOONLANDER_KEYMAP` environment variable (useful for development and scripts)
/// 2. a file chosen from the menu (persisted in `UserDefaults`)
/// 3. the layout imported from Oryx in Application Support
/// 4. the layout bundled with the app
///
/// The Application Support file is what makes an Oryx import survive relaunches
/// without rebuilding the app.
nonisolated public enum LayoutLocation {
    /// UserDefaults key holding the absolute path of a user-chosen keymap file.
    public static let overrideDefaultsKey = "LayoutFileOverride"

    /// `~/Library/Application Support/MoonlanderOverlay/keymap.json`.
    public static var importedKeymapURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("MoonlanderOverlay", isDirectory: true)
            .appendingPathComponent("keymap.json")
    }

    /// Writes an imported layout where the next launch will find it.
    @discardableResult
    public static func saveImported(_ keymap: Keymap) throws -> URL {
        let url = importedKeymapURL
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(keymap).write(to: url, options: .atomic)
        return url
    }

    /// Removes the app-managed import; the bundled layout becomes active again.
    public static func removeImported() throws {
        let url = importedKeymapURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    /// True when the user pointed the overlay at a specific file (environment or menu),
    /// in which case an automatic Oryx import must not replace it.
    public static var hasExplicitOverride: Bool {
        explicitOverrideURL(environment: ProcessInfo.processInfo.environment) != nil
    }

    /// True when a layout imported from Oryx is stored in Application Support.
    public static var hasImportedKeymap: Bool {
        FileManager.default.fileExists(atPath: importedKeymapURL.path)
    }

    public static func resolveKeymapURL(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        if let url = explicitOverrideURL(environment: environment) {
            return url
        }
        let imported = importedKeymapURL
        if FileManager.default.fileExists(atPath: imported.path) {
            return imported
        }
        if let url = Bundle.main.url(forResource: "keymap", withExtension: "json") {
            return url
        }
        return Bundle.module.url(forResource: "keymap", withExtension: "json")
    }

    private static func explicitOverrideURL(environment: [String: String]) -> URL? {
        if let path = environment["MOONLANDER_KEYMAP"], !path.isEmpty {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        if let path = UserDefaults.standard.string(forKey: overrideDefaultsKey), !path.isEmpty {
            let url = URL(fileURLWithPath: path)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}
