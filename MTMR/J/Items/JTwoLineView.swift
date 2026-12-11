// MTMR-J: two lines of text that slide independently (song / artist, weather / place).
import AppKit

/// Two lines of text, clipped to the view. A sideways swipe moves a shared offset; each line moves by
/// min(offset, its own overflow), so only lines that don't fit slide, and each stops at its own end.
@MainActor final class JTwoLineView: NSView {
    private let top = NSTextField(labelWithString: "")
    private let bottom = NSTextField(labelWithString: "")
    private var offset: CGFloat = 0
    private var startOffset: CGFloat = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        for f in [top, bottom] {
            f.lineBreakMode = .byClipping
            f.maximumNumberOfLines = 1
            f.translatesAutoresizingMaskIntoConstraints = true
            addSubview(f)
        }
        bottom.textColor = .secondaryLabelColor
        let pan = NSPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.allowedTouchTypes = .direct
        addGestureRecognizer(pan)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(top t: String, bottom b: String) {
        top.font = b.isEmpty ? .monospacedDigitSystemFont(ofSize: 15, weight: .regular) : JTwoLineView.topFont
        top.stringValue = t
        setBottom(b)
    }

    /// Top line with its own attributes (e.g. an SF Symbol attachment); it keeps the top-line style.
    func set(top t: NSAttributedString, bottom b: String) {
        top.font = JTwoLineView.topFont
        top.attributedStringValue = t
        setBottom(b)
    }

    private func setBottom(_ b: String) {
        bottom.font = JTwoLineView.bottomFont
        bottom.stringValue = b
        bottom.isHidden = b.isEmpty
        offset = 0                                     // new text: start from the beginning
        needsLayout = true
    }

    static let topFont = NSFont.systemFont(ofSize: 13), bottomFont = NSFont.systemFont(ofSize: 10)

    /// Width the text needs (for boxes that size to their content).
    var naturalWidth: CGFloat { max(width(top), bottom.isHidden ? 0 : width(bottom)) }

    /// Drawn width of a line. Measured from the text itself: a field's intrinsic size undercounts inline images.
    private func width(_ f: NSTextField) -> CGFloat { ceil(f.attributedStringValue.size().width) + 4 }

    /// How far a line can slide; `endMargin` keeps its last letter fully inside the box at the end.
    private static let endMargin: CGFloat = 4
    private func overflow(_ f: NSTextField) -> CGFloat {
        let extra = width(f) - bounds.width
        return extra > 0 ? extra + JTwoLineView.endMargin : 0
    }
    private var maxOffset: CGFloat { max(overflow(top), bottom.isHidden ? 0 : overflow(bottom)) }

    override func layout() {
        super.layout()
        offset = min(max(offset, 0), maxOffset)
        let tw = NSSize(width: width(top), height: top.intrinsicContentSize.height)
        let bw = NSSize(width: width(bottom), height: bottom.intrinsicContentSize.height)
        if bottom.isHidden {
            top.frame = NSRect(x: -min(offset, overflow(top)), y: (bounds.height - tw.height) / 2, width: tw.width, height: tw.height)
        } else {
            top.frame = NSRect(x: -min(offset, overflow(top)), y: bounds.height - tw.height + 1, width: tw.width, height: tw.height)
            bottom.frame = NSRect(x: -min(offset, overflow(bottom)), y: -1, width: bw.width, height: bw.height)
        }
    }

    @objc private func panned(_ g: NSPanGestureRecognizer) {
        if g.state == .began { startOffset = offset }
        offset = startOffset - g.translation(in: self).x
        needsLayout = true
    }
}
