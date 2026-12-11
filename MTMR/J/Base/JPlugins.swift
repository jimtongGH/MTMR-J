// MTMR-J: the one place where MTMR meets MTMR-J widgets.
// MTMR asks here for "j.*" types (ItemsParsing.lookup) and to build their items (TouchBarController.createItem);
// see PATCHES.md. This file holds the parsing side, which the test target compiles too;
// building items lives in Items/JPluginItems.swift. Adding a widget = one line there; nothing in MTMR changes.
import AppKit

enum JPlugins {
    static let prefix = "j."

    /// The preset decoder for a "j.*" type, or nil for MTMR's own types.
    static func decoder(for type: String, actions: [Action]) -> ParametersDecoder? {
        JStartup.once()   // MTMR asks for every item while loading a preset; the first call is at startup
        guard type.hasPrefix(prefix) else { return nil }
        return { decoder in (
            item: .plugin(type: type, config: try JConfig(from: decoder)),
            actions: actions, legacyAction: .none, legacyLongAction: .none, parameters: [:]
        ) }
    }

    static func identifierBase(_ type: String) -> String { "mtmr-j.\(type)." }

}

/// One-time startup checks, logged to .touchbar.log so problems are visible without guessing.
enum JStartup {
    private static var done = false
    static func once() {
        guard !done else { return }
        done = true
        guard Bundle.main.bundleIdentifier == "Toxblh.MTMR" else { return }   // not from unit tests
        let log = Log.named("mtmr")
        let info = Bundle.main.infoDictionary
        log("MTMR-J \(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?")) started; accessibility trusted = \(AXIsProcessTrusted())")
    }
}
