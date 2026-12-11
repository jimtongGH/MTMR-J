// One forecast cell, two lines like the main bar: small label on top, icon + value below.
import AppKit

/// 预报的一格：上面小字（时间 / 星期），下面图标 + 温度。和主界面歌名、天气同一种上下两排的样子
final class ForecastCell: NSView {
    /// icon：SF Symbol 名
    init(top: String, icon: String, text: String, dimFrom: Int? = nil) {
        super.init(frame: .zero)
        let t = NSTextField(labelWithString: top)
        t.font = .systemFont(ofSize: 10); t.textColor = .secondaryLabelColor
        let img = NSImageView(image: NSImage(systemSymbolName: icon, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular).applying(.preferringMulticolor())) ?? NSImage())
        let v = NSTextField(labelWithString: "")
        let s = NSMutableAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                                                                     .foregroundColor: NSColor.white])
        if let d = dimFrom, d < text.count {   // 最低温：灰一点
            s.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: NSRange(location: d, length: text.count - d))
        }
        v.attributedStringValue = s
        let line = NSStackView(views: [img, v]); line.spacing = 3
        let col = NSStackView(views: [t, line]); col.orientation = .vertical; col.spacing = -1; col.alignment = .centerX
        col.translatesAutoresizingMaskIntoConstraints = false
        addSubview(col)
        NSLayoutConstraint.activate([col.centerXAnchor.constraint(equalTo: centerXAnchor), col.centerYAnchor.constraint(equalTo: centerYAnchor),
                                     widthAnchor.constraint(greaterThanOrEqualTo: col.widthAnchor, constant: 8),
                                     heightAnchor.constraint(equalToConstant: 30)])
    }
    required init?(coder: NSCoder) { fatalError() }
}
