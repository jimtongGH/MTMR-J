// 常驻 App 管理页的一排：每格一个 App 图标，右边两个键：⏻ 退出（只在运行中时有）、取消常驻；按住拖动换顺序（见 CellRow）
import Cocoa

final class PinRow: CellRow {
    static let cell: CGFloat = 104
    static func width(for n: Int) -> CGFloat { width(for: n, cell: cell) }
    private var icons: [String: NSImage] = [:]       // 只缓存这一页显示的几个，页面关掉就释放

    init() { super.init(cell: Self.cell, closeWidth: 30, slots: 2) }
    required init?(coder: NSCoder) { fatalError() }

    static let quit = "power", unpin = "pin.slash"
    override func actions(for id: String) -> [String] {
        [NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty ? "" : Self.quit, Self.unpin]
    }

    private func icon(_ b: String) -> NSImage? {
        if let i = icons[b] { return i }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: b) else { return nil }
        let i = NSWorkspace.shared.icon(forFile: url.path); icons[b] = i
        return i
    }
    override func drawContent(_ id: String, in r: NSRect) {
        // 裁掉 macOS 图标四周约 12% 的透明边，看起来更大
        let s: CGFloat = 26, m = s * 0.12
        icon(id)?.draw(in: NSRect(x: r.midX - s / 2 - m, y: (r.height - s) / 2 - m, width: s + 2 * m, height: s + 2 * m))
    }
}
