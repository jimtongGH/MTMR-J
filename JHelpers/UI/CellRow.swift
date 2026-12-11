// 一排可拖动排序的格子（自己画、自己处理触摸：系统按钮会吃掉触摸，没法拖）。计时器管理页和常驻管理页共用
//   轻点格子 = onTap；格子右边是一排操作键（默认一个 ×）：点 × = onCancel，点其他键 = onAction(id, 图标名)
//   按住 0.35 秒浮起来（震一下）后左右拖 = 换顺序，每换过一个位置轻震一下，松手 onMove
//   放不下时手指左右滑动查看，左右边缘按有没有被藏起来的内容渐暗；拖到边缘自动往那边滚
// 子类只管画格子里的内容（drawContent），要别的操作键就改 actions(for:)
import Cocoa

class CellRow: NSView {
    var ids: [String] = [] { didSet { clampOffset(); updateFade(); needsDisplay = true } }
    var onTap: ((String) -> Void)?
    var onCancel: ((String) -> Void)?
    var onAction: ((String, String) -> Void)?
    var onMove: (([String]) -> Void)?
    var onTouch: (() -> Void)?
    var highlightFirst = false            // 第一个格子带青绿色框
    var dragging: Bool { drag != nil }

    let cellW: CGFloat, gap: CGFloat = 6, xW: CGFloat    // xW：每个操作键的宽度
    let slots: Int                                       // 每格右边几个操作键（位置固定，空的不画也不响应）
    /// 这一格的操作键图标（SF Symbol 名，"" = 这个位置空着），从左到右，个数 = slots
    func actions(for id: String) -> [String] { ["xmark"] }
    private var trailing: CGFloat { xW * CGFloat(slots) }
    static func width(for n: Int, cell: CGFloat) -> CGFloat { CGFloat(n) * cell + CGFloat(max(n - 1, 0)) * 6 }
    var contentWidth: CGFloat { Self.width(for: ids.count, cell: cellW) }

    init(cell: CGFloat, closeWidth: CGFloat, slots: Int = 1) {
        cellW = cell; xW = closeWidth; self.slots = slots
        super.init(frame: .zero)
        allowedTouchTypes = [.direct]
        wantsRestingTouches = true
        wantsLayer = true
        fade.startPoint = CGPoint(x: 0, y: 0.5); fade.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.mask = fade
    }
    required init?(coder: NSCoder) { fatalError() }

    /// 子类画格子内容（不含底色、× 区）
    func drawContent(_ id: String, in r: NSRect) {}

    // MARK: 滑动和边缘渐暗
    private var offset: CGFloat = 0 { didSet { if offset != oldValue { updateFade() } } }
    private let fade = CAGradientLayer()
    private var maxOffset: CGFloat { max(0, contentWidth - bounds.width) }
    private func clampOffset() { offset = min(max(offset, 0), maxOffset) }
    private func updateFade() {
        let w = max(bounds.width, 1), f = min(22 / w, 0.25)
        let left = offset > 0.5, right = offset < maxOffset - 0.5
        CATransaction.begin(); CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.colors = [left ? NSColor.clear.cgColor : NSColor.black.cgColor, NSColor.black.cgColor,
                       NSColor.black.cgColor, right ? NSColor.clear.cgColor : NSColor.black.cgColor]
        fade.locations = [0, NSNumber(value: Double(f)), NSNumber(value: Double(1 - f)), 1]
        CATransaction.commit()
    }
    override func layout() { super.layout(); clampOffset(); updateFade() }

    // MARK: 画
    private func cellX(_ i: Int) -> CGFloat { CGFloat(i) * (cellW + gap) }
    private func index(at x: CGFloat) -> Int? {
        let i = Int(x / (cellW + gap))
        return i >= 0 && i < ids.count && x - cellX(i) <= cellW ? i : nil
    }
    private func shown() -> [String] { drag == nil ? ids : order.filter(ids.contains) }

    override func draw(_ dirty: NSRect) {
        let xf = NSAffineTransform(); xf.translateX(by: -offset, yBy: 0); xf.concat()   // 按滑动距离平移
        let list = shown()
        for (i, id) in list.enumerated() where id != drag?.id { cell(id, x: cellX(i), first: i == 0, lifted: false) }
        if let d = drag, list.contains(d.id) {
            cell(d.id, x: min(max(d.x - d.offset, 0), contentWidth - cellW), first: order.first == d.id, lifted: true)
        }
    }
    private static var symbols: [String: NSImage] = [:]
    private static func symbol(_ name: String) -> NSImage? {
        if let i = symbols[name] { return i }
        let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold).applying(.init(paletteColors: [.secondaryLabelColor])))
        symbols[name] = i
        return i
    }

    private func cell(_ id: String, x: CGFloat, first: Bool, lifted: Bool) {
        let r = NSRect(x: x, y: 0, width: cellW, height: bounds.height)
        let path = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        NSColor(white: lifted ? 0.40 : 0.21, alpha: 1).setFill(); path.fill()
        if first && highlightFirst { accent.setStroke(); path.lineWidth = 2; path.stroke() }
        for (k, name) in actions(for: id).prefix(slots).enumerated() {
            let x0 = r.maxX - trailing + CGFloat(k) * xW
            NSColor(white: 1, alpha: 0.12).setFill()                      // 操作键分隔线
            NSRect(x: x0, y: 8, width: 1, height: r.height - 16).fill()
            guard !name.isEmpty, let img = Self.symbol(name) else { continue }
            let sz = img.size
            img.draw(in: NSRect(x: x0 + xW / 2 - sz.width / 2, y: (r.height - sz.height) / 2, width: sz.width, height: sz.height))
        }
        drawContent(id, in: NSRect(x: r.minX, y: 0, width: r.width - trailing, height: r.height))
    }

    // MARK: 触摸
    private var downX: CGFloat = 0, downIndex: Int?, moved = false
    private var downViewX: CGFloat = 0, lastViewX: CGFloat = 0
    private var hold: Timer?
    private var drag: (id: String, offset: CGFloat, x: CGFloat)?
    private var order: [String] = []

    override func touchesBegan(with e: NSEvent) {
        guard let t = e.touches(matching: .began, in: self).first else { return }
        onTouch?()
        downViewX = t.location(in: self).x; lastViewX = downViewX
        downX = downViewX + offset; downIndex = index(at: downX); moved = false
        hold?.invalidate()
        guard let i = downIndex, ids.count > 1 else { return }
        hold = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
            guard let self, i < self.ids.count else { return }
            self.order = self.ids
            self.drag = (self.ids[i], self.downX - self.cellX(i), self.downX)
            Haptic.shared.tap(4)
            self.needsDisplay = true
        }
    }

    override func touchesMoved(with e: NSEvent) {
        guard let t = e.touches(matching: .moved, in: self).first else { return }
        let vx = t.location(in: self).x
        onTouch?()
        guard var d = drag else {
            // 还没浮起来就动了：当成左右滑动查看
            if abs(vx - downViewX) > 8 { moved = true; hold?.invalidate() }
            if moved { offset -= vx - lastViewX; clampOffset(); needsDisplay = true }
            lastViewX = vx
            return
        }
        if vx < 28 { offset -= 6 } else if vx > bounds.width - 28 { offset += 6 }   // 拖到边缘：自动往那边滚
        clampOffset()
        lastViewX = vx
        let x = vx + offset
        d.x = x; drag = d
        let target = min(max(Int((x - d.offset + cellW / 2) / (cellW + gap)), 0), order.count - 1)
        if let cur = order.firstIndex(of: d.id), cur != target {
            order.remove(at: cur); order.insert(d.id, at: target)
            Haptic.shared.tap(2)
        }
        needsDisplay = true
    }

    override func touchesEnded(with e: NSEvent) {
        hold?.invalidate()
        let x = (e.touches(matching: .ended, in: self).first?.location(in: self).x).map { $0 + offset } ?? downX
        if drag != nil {
            drag = nil
            if order != ids { ids = order; onMove?(order) }
            needsDisplay = true
            return
        }
        guard !moved, let i = downIndex, i < ids.count else { return }
        let id = ids[i]
        let k = Int((x - (cellX(i) + cellW - trailing)) / xW)
        guard k >= 0 else { Haptic.shared.tap(3); onTap?(id); return }
        let list = actions(for: id)
        guard k < list.count, !list[k].isEmpty else { return }                 // 空着的位置：不响应
        Haptic.shared.tap(3)
        list[k] == "xmark" ? onCancel?(id) : onAction?(id, list[k])
    }

    override func touchesCancelled(with e: NSEvent) { hold?.invalidate(); drag = nil; needsDisplay = true }
}
