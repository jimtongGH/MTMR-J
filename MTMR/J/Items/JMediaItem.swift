// MTMR-J widgets "j.media.play" (⏯) and "j.media.title" (song – artist, or video time).
// Data comes from mediad's cache (.media-now), read only when mediad rewrites it — mediad writes on change,
// and flips ⏯ itself right after a tap, so the button reacts as soon as the file does.
// mediad is started by this process, so it controls Music / Safari under MTMR's permissions.
// Hidden when nothing is playing or paused. Gestures: play — tap toggle; title — tap next, long press prev
// (mediad turns these into the right thing for music or video).
import AppKit

@MainActor final class JMediaItem: JButtonItem {
    enum Part { case play, title }
    private let part: Part
    private var watch: JFileWatch?
    private var daemonCheck: Timer?
    private static let queue = DispatchQueue(label: "mtmr-j.media", qos: .userInitiated)

    init(identifier: NSTouchBarItem.Identifier, part: Part) {
        self.part = part
        super.init(identifier: identifier)
        switch part {
        case .play:  setDefaultGestures(tap: { JMediaItem.send("toggle") })
        case .title: setDefaultGestures(tap: { JMediaItem.send("next") }, longTap: { JMediaItem.send("prev") })
        }
        watch = JFileWatch(Media.cache, delay: 0.01) { [weak self] in self?.render() }
        activityChanged(true)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { daemonCheck?.invalidate() }

    /// Commands may wait for mediad to start: never on the main thread.
    static func send(_ cmd: String) { queue.async { Media.command(cmd) } }

    override func activityChanged(_ active: Bool) {
        daemonCheck?.invalidate(); daemonCheck = nil
        guard active else { return }
        render()
        JMediaItem.queue.async { Media.ensureDaemon() }
        // mediad could exit (crash, rebuild): look every 30 s and start it again
        let t = Timer(timeInterval: 30, repeats: true) { _ in JMediaItem.queue.async { Media.ensureDaemon() } }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        daemonCheck = t
    }

    private func render() {
        let now = Media.Now(try? String(contentsOfFile: Media.cache, encoding: .utf8))
        switch part {
        case .play:  show(JText.plain(now.map { $0.playing ? "\u{23F8}\u{FE0E}" : "\u{25B6}\u{FE0E}" } ?? "", fixedWidth: 12))
        case .title: show(JText.plain(now?.text ?? "", monospaced: true))
        }
    }
}
