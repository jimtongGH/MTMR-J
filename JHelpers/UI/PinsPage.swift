// 常驻 App 管理页
import Cocoa

extension App {
    /// 拖动换顺序；每格右边：⏻ 退出这个 App（正常退出，像 ⌘Q）、取消常驻（长按已常驻的 Dock 图标进来）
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
            r.onAction = { [weak self, weak r] b, action in
                switch action {
                case PinRow.quit:
                    NSRunningApplication.runningApplications(withBundleIdentifier: b).forEach { $0.terminate() }
                    // 退出要一会儿：退完再刷新（⏻ 消失）
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { r?.needsDisplay = true }
                case PinRow.unpin:
                    let p = Pins.read().filter { $0 != b }
                    Pins.write(p)
                    p.isEmpty ? self?.finish() : self?.show(.pins)
                default: break
                }
            }
            item.view = r
        default:
            return nil
        }
        return item
    }

}
