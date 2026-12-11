// A row of views that scrolls sideways when it doesn't fit (Touch Bar pages in MTMR and in TimerBar).
import AppKit

/// 一排可以左右滑动的控件
let minFillWidth: CGFloat = 72   // 常用时长按钮的最小宽度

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
