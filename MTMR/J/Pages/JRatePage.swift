// MTMR-J: pick a playback speed. Every speed, slowest on the left; the current one in the accent colour.
// Tapping one sets it and closes the page.
import AppKit

@MainActor final class JRatePage: NSObject, JPage {
    private(set) var parts: [NSView] = []
    let idleAfter: TimeInterval = 8
    private let pick: (Int) -> Void

    init(current: Int, pick: @escaping (Int) -> Void) {
        self.pick = pick
        super.init()
        parts = JRateView.rates.indices.map { i in
            let b = NSButton(title: JRateView.text(JRateView.rates[i]), target: self, action: #selector(tapped(_:)))
            b.tag = i
            b.font = .monospacedDigitSystemFont(ofSize: 14, weight: i == current ? .semibold : .regular)
            if i == current {
                b.bezelColor = NSColor(white: 0.36, alpha: 1)
                b.attributedTitle = NSAttributedString(string: b.title, attributes: [.foregroundColor: accent, .font: b.font!])
            }
            b.widthAnchor.constraint(equalToConstant: 84).isActive = true
            return b
        }
    }

    @objc private func tapped(_ b: NSButton) {
        pick(b.tag)
        JPageHost.shared.close()
    }
}
