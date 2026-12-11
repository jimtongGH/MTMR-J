// MTMR-J: calls back when a file changes. Survives atomic saves (write to temp + rename) by re-opening
// the path after a rename or delete; changes within `delay` are merged into one call.
import Foundation

@MainActor final class JFileWatch {
    private let path: String
    private let delay: TimeInterval
    private let onChange: () -> Void
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var retry: Timer?

    init(_ path: String, delay: TimeInterval = 0.05, onChange: @escaping () -> Void) {
        self.path = path; self.delay = delay; self.onChange = onChange
        arm()
    }

    deinit { source?.cancel(); retry?.invalidate(); pending?.cancel() }

    private func arm() {
        source?.cancel(); source = nil
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else {   // not there yet: look again in a while (cheap, rare)
            let t = Timer(timeInterval: 5, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.arm() } }
            t.tolerance = 2; RunLoop.main.add(t, forMode: .common); retry = t
            return
        }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename, .extend],
                                                            queue: .main)
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let s = self.source else { return }
                if !s.data.isDisjoint(with: [.delete, .rename]) { self.arm() }   // the file was replaced: watch the new one
                self.changed()
            }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    private func changed() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.onChange() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }
}
