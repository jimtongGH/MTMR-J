// 刻度尺：设新计时器的时长（往左拨变大），记住上次的值
import Cocoa

/// 刻度尺上限（分钟）。更长的时间用手动输入（最多 600 分钟）
let rulerMax = 240

/// 刻度尺记住上次用它开始的值（只记刻度尺；常用时长按钮、手动输入不影响）。第一次用停在 15。
let RULER_LAST = DIR + "/.ruler-last"

func readRulerLast() -> Int {
    guard let v = Store.readText(RULER_LAST).flatMap(Int.init) else { return 15 }
    return min(max(v, minMinutes), rulerMax)
}
func saveRulerLast(_ v: Int) { Store.writeText(RULER_LAST, String(v)) }

/// 刻度尺：手指左右拨动，往左拨数值变大
final class Ruler: NSView {
    let px: CGFloat = 11
    var pos: Double = 15 { didSet { needsDisplay = true; emitIfChanged() } }
    var value: Int { min(max(Int(pos.rounded()), minMinutes), rulerMax) }
    var onChange: ((Int) -> Void)?
    var onTouch: (() -> Void)?
    private var atEdge = false
    private var lastValue = -1, lastX: CGFloat?, velocity: CGFloat = 0, lastTime: TimeInterval = 0
    private var inertia: Timer?

    override init(frame: NSRect) {
        super.init(frame: frame)
        allowedTouchTypes = [.direct]
        wantsRestingTouches = true
    }
    required init?(coder: NSCoder) { fatalError() }

    private func emitIfChanged() {
        guard value != lastValue else { return }
        if lastValue != -1 { Haptic.shared.tap(value % 5 == 0 ? 4 : 2) }   // 整 5 分钟震得重一点
        lastValue = value
        onChange?(value)
    }
    /// 限制在 1…240；拨到头时重震一下提示（停在头上不重复震）
    private func clamp() {
        let c = min(max(pos, Double(minMinutes)), Double(rulerMax))
        let hit = c != pos
        if hit && !atEdge { Haptic.shared.tap(6) }
        atEdge = hit
        if hit { pos = c }
    }
    private func snap() { pos = Double(value) }

    override func draw(_ dirty: NSRect) {
        let w = bounds.width, h = bounds.height, mid = w / 2
        let span = Int(w / px / 2) + 2
        for m in max(0, Int(pos) - span)...min(rulerMax, Int(pos) + span) {
            let x = mid + CGFloat(Double(m) - pos) * px
            let fade = max(0, 1 - pow(abs(x - mid) / (w / 2), 2.2))
            let c = accent.withAlphaComponent(0.15 + 0.85 * fade)   // 以指针为中心，两侧对称渐暗
            c.setFill()
            let tall: CGFloat = m % 5 == 0 ? 13 : 10
            NSBezierPath(roundedRect: NSRect(x: x - 1.25, y: 7, width: 2.5, height: tall), xRadius: 1.25, yRadius: 1.25).fill()
            if m % 5 == 0 && m > 0 {
                let s = NSAttributedString(string: "\(m)", attributes: [
                    .font: NSFont.systemFont(ofSize: 9.5, weight: .semibold), .foregroundColor: c])
                s.draw(at: NSPoint(x: x - s.size().width / 2, y: h - s.size().height + 1))
            }
        }
        accent.setFill()
        let tri = NSBezierPath()
        tri.move(to: NSPoint(x: mid - 4, y: 0)); tri.line(to: NSPoint(x: mid + 4, y: 0)); tri.line(to: NSPoint(x: mid, y: 5.5))
        tri.close(); tri.fill()
    }

    override func touchesBegan(with e: NSEvent) {
        inertia?.invalidate(); velocity = 0
        if let t = e.touches(matching: .began, in: self).first { lastX = t.location(in: self).x; lastTime = e.timestamp }
        onTouch?()
    }
    override func touchesMoved(with e: NSEvent) {
        guard let t = e.touches(matching: .moved, in: self).first, let lx = lastX else { return }
        let x = t.location(in: self).x
        velocity = (x - lx) / CGFloat(max(e.timestamp - lastTime, 0.001))
        pos -= Double((x - lx) / px); clamp()
        lastX = x; lastTime = e.timestamp
        onTouch?()
    }
    override func touchesEnded(with e: NSEvent) { lastX = nil; abs(velocity) > 150 ? startInertia() : snap() }
    override func touchesCancelled(with e: NSEvent) { lastX = nil; snap() }

    private func startInertia() {
        var v = velocity
        inertia = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] tm in
            guard let self else { tm.invalidate(); return }
            self.pos -= Double(v / 60 / self.px); self.clamp()
            v *= 0.92
            if abs(v) < 40 || self.pos <= Double(minMinutes) || self.pos >= Double(rulerMax) { tm.invalidate(); self.snap() }
        }
    }
}
