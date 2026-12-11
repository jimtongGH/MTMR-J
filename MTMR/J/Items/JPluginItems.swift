// MTMR-J: building the items for "j.*" types (the app side of JPlugins; see Base/JPlugins.swift).
import AppKit

extension JPlugins {
    typealias Factory = (_ identifier: NSTouchBarItem.Identifier, _ config: JConfig) -> NSTouchBarItem

    /// type name in the preset → item factory
    static let widgets: [String: Factory] = [:]

    /// Unknown "j.*" types show a visible placeholder instead of breaking the bar.
    static func makeItem(type: String, identifier: NSTouchBarItem.Identifier, config: JConfig) -> NSTouchBarItem {
        if let make = widgets[type] { return make(identifier, config) }
        Log.named("plugins")("unknown widget type \(type)")
        return CustomButtonTouchBarItem(identifier: identifier, title: "?\(type.dropFirst(prefix.count))")
    }
}
