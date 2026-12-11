// 计时器管理页的一排：每格显示一个计时器；第一个带青绿色框（它显示在主界面）
//   轻点 = 暂停 / 继续（超时的打开提醒页）；× = 删除；按住拖动换顺序（见 CellRow）
import Cocoa

final class ReorderRow: CellRow {
    static let cell: CGFloat = 170
    static func width(for n: Int) -> CGFloat { width(for: n, cell: cell) }

    var timers: [TimerInfo] = [] {
        didSet {
            byID = Dictionary(timers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            if !dragging { ids = timers.map(\.id) } else { needsDisplay = true }   // 拖动中只刷新文字，不打乱顺序
        }
    }
    var titleFor: ((TimerInfo) -> NSAttributedString)?
    private var byID: [String: TimerInfo] = [:]

    init() { super.init(cell: Self.cell, closeWidth: 34); highlightFirst = true }
    required init?(coder: NSCoder) { fatalError() }

    override func drawContent(_ id: String, in r: NSRect) {
        guard let t = byID[id], let s = titleFor?(t) else { return }
        let sz = s.size()
        s.draw(at: NSPoint(x: r.minX + max(4, (r.width - sz.width) / 2), y: (r.height - sz.height) / 2))
    }
}
