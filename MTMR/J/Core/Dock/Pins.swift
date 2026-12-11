// 常驻的 App（Dock 里排最前面）。tbdock 和 Touch Bar 页面共用
import Foundation

enum Pins {
    static let path = DIR + "/dock/pins.json"
    static func read() -> [String] { Store.readJSON(path, as: [String].self) ?? [] }
    /// 写入并通知 Dock 后台马上重排
    static func write(_ p: [String]) {
        Store.writeJSON(path, p)
        Signal.post(Signal.dockApply)
    }

    static func isPinned(_ bundle: String) -> Bool { read().contains(bundle) }

    /// Double tap on a Dock icon: pin the app (first, or right after the first pin), or unpin it.
    static func toggle(_ bundle: String) {
        var p = read()
        if let i = p.firstIndex(of: bundle) { p.remove(at: i) } else { p.insert(bundle, at: p.isEmpty ? 0 : 1) }
        write(p)
    }

    /// The pins page: reorder, quit or unpin.
    static func manage() { spawnDetached(Bin.ui, ["pins"]) }
}
