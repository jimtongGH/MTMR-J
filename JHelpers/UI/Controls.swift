// 通用控件：主题色、震动反馈、按钮、可横向滑动的一排
import Cocoa

extension NSTextField {
    /// 文字变了才改（每次刷新都赋值会触发重绘）
    func setIfChanged(_ v: String) { if stringValue != v { stringValue = v } }
}

let accent = NSColor(srgbRed: 0.33, green: 0.85, blue: 0.80, alpha: 1)   // 青绿色

// MARK: - Touch Bar 控件
/// 支持点按和长按的按钮
final class TapButton: NSButton {
    var onTap: (() -> Void)?
    var onLong: (() -> Void)? { didSet { if onLong != nil { addLongPress() } } }
    private var longFired = false

    convenience init(title: String? = nil, symbol: String? = nil, width: CGFloat? = nil) {
        if let symbol, let img = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            self.init(image: img, target: nil, action: nil)
        } else {
            self.init(title: title ?? "", target: nil, action: nil)
        }
        target = self
        action = #selector(fire)
        if let width { widthAnchor.constraint(equalToConstant: width).isActive = true }
    }
    private func addLongPress() {
        let g = NSPressGestureRecognizer(target: self, action: #selector(long(_:)))
        g.allowedTouchTypes = .direct
        g.minimumPressDuration = 0.45
        addGestureRecognizer(g)
    }
    @objc private func fire() {
        if longFired { longFired = false; return }
        Haptic.shared.tap(3)
        onTap?()
    }
    @objc private func long(_ g: NSPressGestureRecognizer) {
        if g.state == .began { longFired = true; Haptic.shared.tap(5); onLong?() }
    }
}

/// fill：内容比 maxWidth 窄时把每个按钮平均加宽、正好占满（后面的控件就贴在最右边，中间不留空白）
