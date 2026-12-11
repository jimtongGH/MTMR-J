// MTMR-J: building the items for "j.*" types (the app side of JPlugins; see Base/JPlugins.swift).
import AppKit

extension JPlugins {
    typealias Factory = @MainActor (_ identifier: NSTouchBarItem.Identifier, _ config: JConfig) -> NSTouchBarItem

    /// type name in the preset → item factory
    @MainActor static let widgets: [String: Factory] = [
        "j.clock":   { JClockItem(identifier: $0, config: $1) },
        "j.battery": { JBatteryItem(identifier: $0, config: $1) },
        "j.countdown": { JCountdownItem(identifier: $0, config: $1) },
        "j.media.play": { id, _ in JMediaItem(identifier: id, part: .play) },
        "j.media.title": { JMediaTitleItem(identifier: $0, config: $1) },
        "j.dock": { JDockItem(identifier: $0, config: $1) },
        "j.symbol": { JSymbolItem(identifier: $0, config: $1) },
        "j.weather": { JWeatherItem(identifier: $0, config: $1) },
    ]

    /// Unknown "j.*" types show a visible placeholder instead of breaking the bar.
    /// MTMR builds items on the main thread (not marked as such), so this asserts it.
    static func makeItem(type: String, identifier: NSTouchBarItem.Identifier, config: JConfig) -> NSTouchBarItem {
        if let make = MainActor.assumeIsolated({ widgets[type] }) {
            return MainActor.assumeIsolated { make(identifier, config) }
        }
        Log.named("plugins")("unknown widget type \(type)")
        return CustomButtonTouchBarItem(identifier: identifier, title: "?\(type.dropFirst(prefix.count))")
    }
}
