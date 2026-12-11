// MTMR-J widget "j.media.title": what is playing, in a fixed-width box.
// Music: song on top, artist below (smaller, grey). Video: its time, one line. Nothing is cut off:
// swipe sideways anywhere on the box and each line that is too long slides by its own extra length,
// while a line that fits stays still. Hidden when nothing is playing or paused.
// Tap: next, long press: previous (mediad does the right thing for music or video).
// Settings: "width" (points, default 150).
import AppKit

@MainActor final class JMediaTitleItem: NSCustomTouchBarItem {
    private let box = JTwoLineView()
    private let boxWidth: CGFloat
    private var widthConstraint: NSLayoutConstraint!
    private var watch: JFileWatch?
    private var shown = ""
    private var activityToken: JToken?

    init(identifier: NSTouchBarItem.Identifier, config: JConfig) {
        boxWidth = CGFloat(config.number("width", 150, in: 60...400))
        super.init(identifier: identifier)
        box.translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = box.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.isActive = true
        box.heightAnchor.constraint(equalToConstant: 30).isActive = true
        view = box

        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.allowedTouchTypes = .direct
        hold.minimumPressDuration = 0.5
        box.addGestureRecognizer(tap)
        box.addGestureRecognizer(hold)

        watch = JFileWatch(Media.cache, delay: 0.01) { [weak self] in self?.render() }
        activityToken = JActivity.shared.observe { [weak self] active in if active { self?.render() } }
        render()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped() { JMediaItem.send("next") }
    @objc private func held(_ g: NSPressGestureRecognizer) { if g.state == .began { JMediaItem.send("prev") } }

    private func render() {
        let now = Media.Now(try? String(contentsOfFile: Media.cache, encoding: .utf8))
        let raw = now.map { $0.source + "\t" + $0.text } ?? ""
        guard raw != shown else { return }            // same text: keep where the user swiped to
        shown = raw
        guard let now else { widthConstraint.constant = 0; box.isHidden = true; return }
        let (song, artist) = JMediaTitleItem.split(now.text, music: now.source == "music")
        box.set(top: song, bottom: artist)
        box.isHidden = false
        widthConstraint.constant = boxWidth
    }

    /// "Song – Artist" → (song, artist). Splits at the last " – " (song names may contain one); video text stays one line.
    static func split(_ text: String, music: Bool) -> (String, String) {
        guard music, let r = text.range(of: " – ", options: .backwards) else { return (text, "") }
        return (String(text[..<r.lowerBound]), String(text[r.upperBound...]))
    }
}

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
        top.stringValue = t
        bottom.stringValue = b
        bottom.isHidden = b.isEmpty
        top.font = b.isEmpty ? .monospacedDigitSystemFont(ofSize: 15, weight: .regular) : .systemFont(ofSize: 13)
        bottom.font = .systemFont(ofSize: 10)
        offset = 0                                     // new song: start from the beginning
        needsLayout = true
    }

    private func overflow(_ f: NSTextField) -> CGFloat { max(0, f.intrinsicContentSize.width - bounds.width) }
    private var maxOffset: CGFloat { max(overflow(top), bottom.isHidden ? 0 : overflow(bottom)) }

    override func layout() {
        super.layout()
        offset = min(max(offset, 0), maxOffset)
        let tw = top.intrinsicContentSize, bw = bottom.intrinsicContentSize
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
