// MTMR-J widget "j.media.title": what is playing, in a fixed-width box.
// Music: song on top, artist below (smaller, grey). Video: a scrubber you drag right here (JVideoScrubber),
// wider so it is precise; the Dock gives up the room. Music text is never cut off:
// swipe sideways anywhere on the box and each line that is too long slides by its own extra length,
// while a line that fits stays still. Hidden when nothing is playing or paused.
// Tap: next, long press: previous (mediad does the right thing for music or video).
// Settings: "musicWidth" (points, default 150), "videoWidth" (points, default 380, speed button included). Not MTMR's "width":
// that one is fixed by MTMR and would stop the box from changing size between music and video.
import AppKit

@MainActor final class JMediaTitleItem: NSCustomTouchBarItem {
    private let box = JTwoLineView()
    private let scrubber = JVideoScrubber()
    private let container = NSView()
    private let boxWidth: CGFloat, videoWidth: CGFloat
    private var widthConstraint: NSLayoutConstraint!
    private var watch: JFileWatch?
    private var shown = ""
    private var activityToken: JToken?

    init(identifier: NSTouchBarItem.Identifier, config: JConfig) {
        boxWidth = CGFloat(config.number("musicWidth", 150, in: 60...400))
        videoWidth = CGFloat(config.number("videoWidth", 380, in: 160...700))
        super.init(identifier: identifier)
        for v in [box, scrubber] as [NSView] {
            v.isHidden = true
            v.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(v)
            NSLayoutConstraint.activate([v.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                                         v.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                                         v.topAnchor.constraint(equalTo: container.topAnchor),
                                         v.bottomAnchor.constraint(equalTo: container.bottomAnchor)])
        }
        container.translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = container.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.isActive = true
        container.heightAnchor.constraint(equalToConstant: 30).isActive = true
        view = container

        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.allowedTouchTypes = .direct
        hold.minimumPressDuration = 0.5
        container.addGestureRecognizer(tap)
        container.addGestureRecognizer(hold)

        watch = JFileWatch(Media.cache, delay: 0.01) { [weak self] in self?.render() }
        activityToken = JActivity.shared.observe { [weak self] active in if active { self?.render() } }
        render()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped() { JFeel.tap(); JMediaItem.send("next") }
    @objc private func held(_ g: NSPressGestureRecognizer) { if g.state == .began { JFeel.hold(); JMediaItem.send("prev") } }

    private func render() {
        let now = Media.Now(try? String(contentsOfFile: Media.cache, encoding: .utf8))
        let raw = now.map { $0.source + "\t" + $0.text } ?? ""
        guard raw != shown else { return }            // same text: keep where the user swiped to
        shown = raw
        guard let now else { show(nil, width: 0); return }   // nothing playing: slide shut
        if now.source == "video", let p = parseVideoProgress(now.text) {
            scrubber.update(current: p.current, duration: p.duration)
            show(scrubber, width: videoWidth)
            return
        }
        let (song, artist) = JMediaTitleItem.split(now.text, music: now.source == "music")
        box.set(top: song, bottom: artist)
        scrubber.leave()
        show(box, width: boxWidth)
    }

    /// Switch to `view` (or to nothing) and change width, through the shared Motion: the Dock slides along,
    /// the new content fades in, the old one fades out.
    private func show(_ view: NSView?, width: CGFloat) {
        for v in [box, scrubber] as [NSView] where v !== view && !v.isHidden {
            Motion.fade(v, in: false) { [weak v] in MainActor.assumeIsolated { if v?.alphaValue == 0 { v?.isHidden = true } } }
        }
        if let view, view.isHidden || view.alphaValue < 1 {
            view.alphaValue = 0
            view.isHidden = false
            Motion.fade(view, in: true)
        }
        Motion.resize(widthConstraint, to: width, in: container)
    }

    /// "Song – Artist" → (song, artist). Splits at the last " – " (song names may contain one); video text stays one line.
    static func split(_ text: String, music: Bool) -> (String, String) {
        guard music, let r = text.range(of: " – ", options: .backwards) else { return (text, "") }
        return (String(text[..<r.lowerBound]), String(text[r.upperBound...]))
    }
}
