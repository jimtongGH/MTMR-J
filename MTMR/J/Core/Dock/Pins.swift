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
}
