// mediad：主界面"正在播放"两项（⏯ 和 时间 / 歌名）的数据来源，也负责执行这两项的点按。
//   由 tbcore 发现它没在跑时拉起（见 MediaCache.swift），文件锁保证只有一个，MTMR 退出后它也退出。
//
// 为什么要它：MTMR 每次重新加载配置时，AppleScript 按钮在第一次出结果前显示占位字 "scheduled"；内联 AppleScript
//   每次都要现编译，几百毫秒。现在查询和动作的脚本都在这里预编译一次，主界面两项只读缓存（约 10 毫秒）。
//
// 省电：结果没变不写盘；锁屏、睡眠、关屏时停止；定时器带容差。
//   节奏随情况变：有东西在放、或前台是 Safari / 音乐 App 时每秒查（进度要走），否则 4 秒查一次；
//   Music / Spotify 状态通知、切换前台 App、点按都会马上重查（之后几次补查，见 poke）。
import AppKit

final class MediaDaemon: NSObject {
    private let log = Log.named("mediad")
    private var lockFD: Int32?
    private var query: Script?
    private var actions: [String: Script] = [:]

    private var timer: Timer?
    private var interval: TimeInterval = 0
    private var awake = true
    private var busy = false                 // 防重入：上一次还没跑完（比如在等授权弹窗）就不叠加
    private var last: String?                // 最近一次写进缓存的原文
    private var lastErr: String?
    private var burst: [DispatchWorkItem] = []
    private var pokedAt: Date?
    private static let players: Set<String> = ["com.apple.Safari", "com.apple.Music", "com.spotify.client"]

    func start() {
        guard let fd = FileLock.hold(Media.lock) else { exit(0) }   // 已经有一个在跑
        lockFD = fd
        guard let q = Script(file: DIR + "/media-state.applescript", log: log) else { exit(1) }
        query = q
        for n in ["toggle", "next", "prev"] { actions[n] = Script(file: DIR + "/media-\(n).applescript", log: log) }
        checkAutomation()
        last = try? String(contentsOfFile: Media.cache, encoding: .utf8)
        observe()
        resume()
    }

    private func observe() {
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.pause() }
        }
        for n in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.resume() }
        }
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.poke() }
        ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == "com.toxblh.mtmr" { self?.log("MTMR 退出，跟着退出"); exit(0) }
            self?.poke()
        }
        Signal.observe(Signal.screenLocked) { [weak self] _ in self?.pause() }
        Signal.observe(Signal.screenUnlocked) { [weak self] _ in self?.resume() }
        for n in [Signal.mediaPoke, Signal.musicPlayer, Signal.spotifyPlayer] { Signal.observe(n) { [weak self] _ in self?.poke() } }
        Signal.observe(Signal.mediaCmd) { [weak self] n in if let cmd = n.object as? String { self?.perform(cmd) } }
    }

    /// 脚本里的 try 会把"没授权"吞成空结果，看不出原因：启动时主动查一次授权（没问过会弹系统窗口），记日志
    private func checkAutomation() {
        for b in Self.players where !NSRunningApplication.runningApplications(withBundleIdentifier: b).isEmpty {
            var target = AEAddressDesc()
            guard AECreateDesc(typeApplicationBundleID, b, b.utf8.count, &target) == noErr else { continue }
            let r = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, true)
            AEDisposeDesc(&target)
            log("控制 \(b) 的权限 = \(r)")
        }
    }

    // MARK: 点按
    /// ⏯ 先把显示翻过来（乐观更新，跟手），再真正去播放 / 暂停，之后补查纠正
    private func perform(_ cmd: String) {
        if cmd == "toggle", var n = Media.Now(last) {
            n.playing.toggle()
            write(n.raw)
        }
        if case .failure(let e)? = actions[cmd]?.run() { log("动作 \(cmd) 出错 \(e.text)") }
        pokedAt = Date()
        poke(expectChangeFrom: nil)
    }

    // MARK: 查询节奏
    /// 事件来了：0.1 秒后查；App 的状态常常晚一点才变（音乐暂停有淡出，淡出期间还报"在放"），
    /// 所以接着在 0.4 / 0.8 / 1.3 / 2.1 秒各补查一次，一旦变了就不再补
    private func poke() { pokedAt = Date(); poke(expectChangeFrom: last) }
    /// before = nil：不管变没变都把几次补查做完（乐观更新后要确认真实状态）
    private func poke(expectChangeFrom before: String?) {
        guard awake else { return }
        burst.forEach { $0.cancel() }
        burst = [0.1, 0.4, 0.8, 1.3, 2.1].map { delay in
            let w = DispatchWorkItem { [weak self] in
                guard let self, before == nil || self.last == before else { return }
                self.tick()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
            return w
        }
    }

    private func resume() {
        awake = true
        guard timer == nil else { return }
        tick()
        retime()
    }
    private func pause() {
        awake = false
        timer?.invalidate(); timer = nil; interval = 0
        burst.forEach { $0.cancel() }; burst = []
    }

    /// 按当前情况定节奏；节奏没变就不动定时器
    private func retime() {
        guard awake else { return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let want: TimeInterval = Media.Now(last)?.playing == true || Self.players.contains(front) ? 1 : 4
        guard want != interval || timer == nil else { return }
        timer?.invalidate()
        interval = want
        let t = Timer(timeInterval: want, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = want * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard !busy, let query else { return }
        busy = true; defer { busy = false; retime() }
        switch query.run() {
        case .failure(let e):                 // 出错（App 正在退出等）：保留上一次的结果，下次再试；同样的错只记一次
            if e.text != lastErr { lastErr = e.text; log("查询出错 " + e.text) }
        case .success(let r):
            lastErr = nil
            guard r != last else { return }   // 没变化不写盘
            let was = Media.Now(last)?.playing == true, now = Media.Now(r)?.playing == true
            write(r)
            if was != now, let t = pokedAt, Date().timeIntervalSince(t) < 3 {   // 记一下点按到状态变化用了多久
                log((now ? "开始播放" : "暂停") + String(format: "：点按后 %.2f 秒检测到", Date().timeIntervalSince(t)))
            }
        }
    }

    private func write(_ r: String) {
        last = r
        Store.writeText(Media.cache, r)
    }
}
