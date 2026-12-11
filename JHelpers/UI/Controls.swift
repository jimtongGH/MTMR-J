// 通用控件：主题色、震动反馈、按钮、可横向滑动的一排
import Cocoa
import IOKit

extension NSTextField {
    /// 文字变了才改（每次刷新都赋值会触发重绘）
    func setIfChanged(_ v: String) { if stringValue != v { stringValue = v } }
}

let accent = NSColor(srgbRed: 0.33, green: 0.85, blue: 0.80, alpha: 1)   // 青绿色

// MARK: - 触控板震动
/// 直接驱动触控板的震动马达（MTMR、HapticKey 也是这么做的），手指不放在触控板上也能感觉到。
/// 系统的 NSHapticFeedbackManager 只在手指放在触控板上时才会震。
final class Haptic {
    static let shared = Haptic()
    private typealias CreateFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias OpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias ActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32
    private var actuator: UnsafeMutableRawPointer?
    private var actuate: ActuateFn?

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let c = dlsym(h, "MTActuatorCreateFromDeviceID"), let o = dlsym(h, "MTActuatorOpen"),
              let a = dlsym(h, "MTActuatorActuate") else { return }
        actuate = unsafeBitCast(a, to: ActuateFn.self)
        // 找内建触控板的 Multitouch ID
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"), &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }
        var dev = IOIteratorNext(iter)
        while dev != 0 {
            defer { IOObjectRelease(dev); dev = IOIteratorNext(iter) }
            guard let idRef = IORegistryEntryCreateCFProperty(dev, "Multitouch ID" as CFString, kCFAllocatorDefault, 0),
                  let id = (idRef.takeRetainedValue() as? NSNumber)?.uint64Value,
                  let act = unsafeBitCast(c, to: CreateFn.self)(id) else { continue }
            if unsafeBitCast(o, to: OpenFn.self)(act) == 0 { actuator = act; break }
        }
    }

    var available: Bool { actuator != nil }

    /// strength: 1（最轻）… 6（最重）
    func tap(_ strength: Int32 = 3) {
        if let act = actuator, let f = actuate { _ = f(act, strength, 0, 0, 0) }
        else { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }
}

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

/// 一排可以左右滑动的控件
let minFillWidth: CGFloat = 72   // 常用时长按钮的最小宽度
/// fill：内容比 maxWidth 窄时把每个按钮平均加宽、正好占满（后面的控件就贴在最右边，中间不留空白）
func scrollRow(_ views: [NSView], maxWidth: CGFloat, fill: Bool = false) -> NSScrollView {
    let stack = NSStackView(views: views)
    stack.orientation = .horizontal
    stack.spacing = 8
    stack.edgeInsets = NSEdgeInsetsZero
    if fill, !views.isEmpty {
        // 每个按钮在自己的宽度上平均多分一点，加上间距正好等于 maxWidth；本来就放不下就不撑（改成滑动）
        let own = views.map { max($0.fittingSize.width, minFillWidth) }
        let spare = maxWidth - stack.spacing * CGFloat(views.count - 1) - own.reduce(0, +)
        if spare > 0 {
            let extra = (spare / CGFloat(views.count)).rounded(.down)
            for (v, w) in zip(views, own) { v.widthAnchor.constraint(equalToConstant: w + extra).isActive = true }
        }
    }
    stack.frame = NSRect(origin: .zero, size: NSSize(width: max(stack.fittingSize.width, 1), height: 30))
    // 内容不多时只占内容的宽度（fill 时正好是 maxWidth），多了才固定最大宽度并可以滑动
    let width = min(stack.frame.width, maxWidth)
    let sv = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: 30))
    sv.documentView = stack
    sv.hasHorizontalScroller = false
    sv.hasVerticalScroller = false
    sv.drawsBackground = false
    sv.horizontalScrollElasticity = .allowed
    sv.verticalScrollElasticity = .none
    sv.widthAnchor.constraint(equalToConstant: width).isActive = true
    // 打开时从最左边开始（宽度约束生效后再滚回去一次）
    sv.contentView.scroll(to: .zero)
    DispatchQueue.main.async { sv.contentView.scroll(to: .zero); sv.reflectScrolledClipView(sv.contentView) }
    return sv
}
