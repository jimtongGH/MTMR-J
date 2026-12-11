// MTMR-J: the playback-speed button after the video scrubber:  ‹ 1.5× ›
//   Speeds sit on a strip, slow on the left, fast on the right; a swipe moves the strip with the finger (like
//   switching timers): swipe left brings in faster speeds, right slower (one step per 24 points, a tick at each).
//   Tap the ‹ / › side: one step slower / faster (an arrow hides at the slowest / fastest speed).
//   Tap the speed: a page with every speed to pick from (JRatePage).
import AppKit

@MainActor final class JRateView: NSView {
    nonisolated static let rates: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
    private static let stepWidth: CGFloat = 24
    private let label = NSTextField(labelWithString: "1×")
    private let slower = JRateView.arrow("‹"), faster = JRateView.arrow("›")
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
        let row = NSStackView(views: [slower, label, faster])
        row.spacing = 3
        row.edgeInsets = NSEdgeInsets(top: 0, left: 5, bottom: 0, right: 5)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
                                     row.centerYAnchor.constraint(equalTo: centerYAnchor),
                                     label.widthAnchor.constraint(equalToConstant: 38)])
        let pan = NSPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.allowedTouchTypes = .direct
        addGestureRecognizer(pan)
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
        paintArrows()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func arrow(_ s: String) -> NSTextField {
        let f = NSTextField(labelWithString: s)
        f.font = .systemFont(ofSize: 15, weight: .semibold)
        f.textColor = NSColor(white: 1, alpha: 0.45)
        return f
    }

    /// Show the video's own speed (nearest step), without telling anyone.
    func show(rate: Double) { set(JRateView.nearest(rate), notify: false) }

    nonisolated static func nearest(_ r: Double) -> Int {
        guard r.isFinite, r > 0 else { return 2 }
        return rates.indices.min { abs(rates[$0] - r) < abs(rates[$1] - r) } ?? 2
    }

    nonisolated static func text(_ r: Double) -> String {
        (r == r.rounded() ? String(Int(r)) : String(r).replacingOccurrences(of: "0.", with: ".")) + "×"
    }

    func set(_ i: Int, notify: Bool) {
        let i = min(max(i, 0), JRateView.rates.count - 1)
        guard i != index || !notify else { return }
        index = i
        label.stringValue = JRateView.text(JRateView.rates[i])
        paintArrows()
        if notify { JFeel.tick(); onChange?(JRateView.rates[i]) }
    }

    /// Arrows only where there is a step to go (keeps their place, so the speed does not jump sideways).
    private func paintArrows() {
        slower.alphaValue = index > 0 ? 1 : 0
        faster.alphaValue = index < JRateView.rates.count - 1 ? 1 : 0
    }

    @objc private func panned(_ g: NSPanGestureRecognizer) {
        if g.state == .began { startIndex = index }
        set(startIndex - Int((g.translation(in: self).x / JRateView.stepWidth).rounded()), notify: true)
    }

    @objc private func tapped(_ g: NSClickGestureRecognizer) {
        let x = g.location(in: self).x
        if x < label.frame.minX - 1 { set(index - 1, notify: true); return }
        if x > label.frame.maxX + 1 { set(index + 1, notify: true); return }
        JFeel.tap()
        JPageHost.shared.open(JRatePage(current: index) { [weak self] i in self?.set(i, notify: true) }, from: self)
    }
}
