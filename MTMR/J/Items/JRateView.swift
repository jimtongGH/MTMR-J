// MTMR-J: the playback-speed button after the video scrubber. Swipe sideways to step through the speeds
// (one step per 24 points, a haptic tick at each); the video changes speed as you go. Tap: back to 1×.
import AppKit

@MainActor final class JRateView: NSView {
    nonisolated static let rates: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
    private static let stepWidth: CGFloat = 24
    private let label = NSTextField(labelWithString: "1×")
    private var index = 2, startIndex = 2
    /// Called with the new speed whenever it changes by the user's hand.
    var onChange: ((Double) -> Void)?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.backgroundColor = NSColor(white: 1, alpha: 0.12).cgColor
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([label.centerXAnchor.constraint(equalTo: centerXAnchor),
                                     label.centerYAnchor.constraint(equalTo: centerYAnchor),
                                     widthAnchor.constraint(equalToConstant: 46)])
        let pan = NSPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.allowedTouchTypes = .direct
        addGestureRecognizer(pan)
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Show the video's own speed (nearest step), without telling anyone.
    func show(rate: Double) { set(JRateView.nearest(rate), notify: false) }

    nonisolated static func nearest(_ r: Double) -> Int {
        guard r.isFinite, r > 0 else { return 2 }
        return rates.indices.min { abs(rates[$0] - r) < abs(rates[$1] - r) } ?? 2
    }

    private func set(_ i: Int, notify: Bool) {
        let i = min(max(i, 0), JRateView.rates.count - 1)
        guard i != index || !notify else { return }
        index = i
        let r = JRateView.rates[i]
        label.stringValue = (r == r.rounded() ? String(Int(r)) : String(r).replacingOccurrences(of: "0.", with: ".")) + "×"
        if notify { JFeel.tick(); onChange?(r) }
    }

    @objc private func panned(_ g: NSPanGestureRecognizer) {
        if g.state == .began { startIndex = index }
        set(startIndex + Int((g.translation(in: self).x / JRateView.stepWidth).rounded()), notify: true)
    }

    @objc private func tapped() { set(2, notify: true) }
}
