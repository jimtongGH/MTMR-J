// MTMR-J: the Safari video scrubber shown in place of the song title while a video is the media source.
// [ 0:39 ━━━━━━●──────── 6:34 ]  Drag anywhere on it: the video follows your finger (seeks at most every
// 0.15 s), with a haptic tick at each step (10 s, 30 s or 60 s by length) like a ratchet. Lifting the finger
// seeks to the exact spot. Progress comes from mediad's cache, so this view never polls Safari itself.
// After it: the speed button (JRateView); its starting value is read from the video once, when it appears.
import AppKit

@MainActor final class JVideoScrubber: NSView {
    private let cur = NSTextField(labelWithString: "0:00")
    private let total = NSTextField(labelWithString: "0:00")
    private let track = JTrackView()
    private let rate = JRateView()
    private var rateRead = false
    private var current: Double = 0, duration: Double = 0
    private var dragging = false, dragStart: Double = 0
    private var held: (value: Double, until: Date)?        // after a seek, show the target until Safari catches up
    private var lastTick = 0, lastSeek = Date.distantPast
    static let queue = DispatchQueue(label: "mtmr-j.video", qos: .userInitiated)   // SafariVideo is not thread-safe

    init() {
        super.init(frame: .zero)
        for (f, c) in [(cur, NSColor.white), (total, NSColor.secondaryLabelColor)] {
            f.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            f.textColor = c
            f.translatesAutoresizingMaskIntoConstraints = false
            f.setContentCompressionResistancePriority(.required, for: .horizontal)
            addSubview(f)
        }
        track.translatesAutoresizingMaskIntoConstraints = false
        addSubview(track)
        rate.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rate)
        rate.onChange = { r in JVideoScrubber.queue.async { SafariVideo.locate(); SafariVideo.setRate(r) } }
        NSLayoutConstraint.activate([
            cur.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4), cur.centerYAnchor.constraint(equalTo: centerYAnchor),
            rate.trailingAnchor.constraint(equalTo: trailingAnchor), rate.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            rate.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            total.trailingAnchor.constraint(equalTo: rate.leadingAnchor, constant: -8), total.centerYAnchor.constraint(equalTo: centerYAnchor),
            track.leadingAnchor.constraint(equalTo: cur.trailingAnchor, constant: 8),
            track.trailingAnchor.constraint(equalTo: total.leadingAnchor, constant: -8),
            track.topAnchor.constraint(equalTo: topAnchor), track.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        let pan = NSPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.allowedTouchTypes = .direct
        addGestureRecognizer(pan)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// New progress from mediad. Ignored while dragging or until a seek has landed.
    func update(current c: Double, duration d: Double) {
        duration = d
        if !rateRead {
            rateRead = true
            JVideoScrubber.queue.async {
                let r = SafariVideo.locate() ? SafariVideo.state()?.rate : nil
                DispatchQueue.main.async { [weak self] in self?.rate.show(rate: r ?? 1) }
            }
        }
        if dragging { return }
        if let h = held { if abs(c - h.value) > 2, Date() < h.until { return }; held = nil }
        current = c
        show()
    }

    /// The video is no longer shown: read its speed again next time.
    func leave() { rateRead = false }

    private func show() {
        cur.stringValue = fmtVideo(current)
        total.stringValue = fmtVideo(duration)
        track.fraction = duration > 0 ? current / duration : 0
    }

    /// Ratchet step: 10 s up to 10 min, 30 s up to an hour, then 60 s
    private var step: Double { duration <= 600 ? 10 : duration <= 3600 ? 30 : 60 }

    @objc private func panned(_ g: NSPanGestureRecognizer) {
        guard duration > 0 else { return }
        switch g.state {
        case .began:
            dragging = true; dragStart = current; lastTick = Int(current / step)
            JVideoScrubber.queue.async { SafariVideo.locate() }
        case .changed:
            let w = max(track.bounds.width, 1)
            current = min(max(dragStart + Double(g.translation(in: self).x / w) * duration, 0), duration)
            show()
            let tick = Int(current / step)
            if tick != lastTick { lastTick = tick; JFeel.tick() }
            if Date().timeIntervalSince(lastSeek) > 0.15 { lastSeek = Date(); seek(current) }
        default:
            dragging = false
            seek(current)
            held = (current, Date().addingTimeInterval(2.5))
        }
    }

    private func seek(_ t: Double) { JVideoScrubber.queue.async { SafariVideo.seek(t) } }
}

/// The bar: grey track, white progress, round knob.
@MainActor final class JTrackView: NSView {
    var fraction: Double = 0 { didSet { if oldValue != fraction { needsDisplay = true } } }

    override func draw(_: NSRect) {
        let h: CGFloat = 4, y = (bounds.height - h) / 2
        let bar = NSRect(x: 0, y: y, width: bounds.width, height: h)
        NSColor(white: 1, alpha: 0.25).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 2, yRadius: 2).fill()
        let x = bounds.width * CGFloat(min(max(fraction, 0), 1))
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: y, width: x, height: h), xRadius: 2, yRadius: 2).fill()
        let r: CGFloat = 7
        NSBezierPath(ovalIn: NSRect(x: min(max(x - r, 0), bounds.width - 2 * r), y: bounds.midY - r, width: 2 * r, height: 2 * r)).fill()
    }
}
