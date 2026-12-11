// 常驻 App 管理页
import Cocoa

extension App {
    /// 拖动换顺序、点 × 取消常驻（长按已常驻的 Dock 图标进来）
    var pinsSpec: PageSpec { PageSpec(ids: ["close", "pinrow"], idleAfter: 15) }

    func pinsItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        switch (mode, key) {
        case (.pins, "pinrow"):
            let r = PinRow()
            r.ids = Pins.read()
            r.widthAnchor.constraint(equalToConstant: min(PinRow.width(for: r.ids.count), 1000)).isActive = true
            r.heightAnchor.constraint(equalToConstant: 30).isActive = true
            r.onTouch = { [weak self] in self?.resetIdle() }
            r.onMove = { Pins.write($0) }
            r.onCancel = { [weak self] b in
                let p = Pins.read().filter { $0 != b }
                Pins.write(p)
                p.isEmpty ? self?.finish() : self?.show(.pins)
            }
            item.view = r
        default:
            return nil
        }
        return item
    }

}
