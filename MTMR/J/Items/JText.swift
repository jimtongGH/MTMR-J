// MTMR-J: titles in MTMR's style (white, system 15 pt), with fixed-width digits and real colors
// instead of the old workarounds (mathematical digits, ANSI codes, padding spaces).
import AppKit

enum JText {
    static let font = NSFont.systemFont(ofSize: 15)
    static let digits = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .regular)

    private static let paragraph: NSParagraphStyle = {
        let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineBreakMode = .byTruncatingTail; return p
    }()

    /// Plain text; `monospaced` keeps digits a fixed width so a ticking value doesn't shift the bar.
    /// `fixedWidth` pads the glyphs to that many points (for symbols that swap, like ⏸ / ▶).
    static func plain(_ s: String, color: NSColor = .white, monospaced: Bool = false,
                      fixedWidth: CGFloat? = nil) -> NSAttributedString {
        let attrs: [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: monospaced ? digits : font,
                                                    .baselineOffset: 1, .paragraphStyle: paragraph]
        let out = NSMutableAttributedString(string: s, attributes: attrs)
        if let fixedWidth, !s.isEmpty {
            let extra = fixedWidth - out.size().width
            if extra > 0 { out.addAttribute(.kern, value: extra, range: NSRange(location: out.length - 1, length: 1)) }
        }
        return out
    }

    /// Text that may carry ANSI colors (e.g. Smart Battery's output), drawn with MTMR's own parser.
    static func ansi(_ raw: String) -> NSAttributedString {
        let helper = AMR_ANSIEscapeHelper()
        helper.defaultStringColor = .white
        helper.font = font
        let s = NSMutableAttributedString(attributedString: helper.attributedString(withANSIEscapedString: raw) ?? NSAttributedString())
        s.addAttributes([.baselineOffset: 1, .paragraphStyle: paragraph], range: NSRange(location: 0, length: s.length))
        return s
    }
}
