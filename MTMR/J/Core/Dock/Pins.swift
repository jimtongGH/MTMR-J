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

    /// 长按 Dock 图标：没常驻的设为常驻（第一个放第 1 位，之后新加的放第 2 位）；已常驻的打开常驻管理页
    static func longPress(_ bundle: String) {
        var p = read()
        if p.contains(bundle) { spawnDetached(Bin.ui, ["pins"]); return }
        p.insert(bundle, at: p.isEmpty ? 0 : 1)
        write(p)
    }
}
