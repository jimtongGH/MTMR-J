// 后台常驻：监听 App 切换 / 打开 / 退出、配置文件被改、常驻变化，在合适的时机重写 Dock
import Cocoa

// MARK: - 后台常驻
final class Daemon {
    var pending: Timer?          // 等用户停手的检查
    var needIdle: Double = 3
    var deadline: Date?          // 最晚什么时候必须改（nil = 不强制，一直等到停手）

    /// 需要改 Touch Bar 了：等用户停手 secs 秒再改；给了 maxWait 的话，最多等这么久也要改
    func schedule(idle secs: Double, maxWait: Double? = nil) {
        let dl = maxWait.map { Date().addingTimeInterval($0) }
        if pending == nil { needIdle = secs; deadline = dl }
        else {
            needIdle = min(needIdle, secs)
            if let dl { deadline = min(deadline ?? dl, dl) }
        }
        guard pending == nil else { return }
        pending = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { return }
            let due = self.deadline.map { Date() >= $0 } ?? false
            guard due || idleSeconds() >= self.needIdle else { return }
            t.invalidate(); self.pending = nil; self.deadline = nil
            apply()
        }
        pending?.tolerance = 0.2
    }

    var soonItem: DispatchWorkItem?
    func soon() {
        soonItem?.cancel()
        let w = DispatchWorkItem { apply() }
        soonItem = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: w)
    }

    func start() {
        try? FileManager.default.createDirectory(atPath: ICON_DIR, withIntermediateDirectories: true)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            openSession(n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            // 打开 / 退出 App：和系统 Dock 一样马上改（攒 0.2 秒，一次打开好几个 App 时只刷新一次）
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.soon() }
        }
        // 睡眠、锁屏、关屏期间不计时
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { _ in closeSession(); saveUsage() }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { _ in openSession(NSWorkspace.shared.frontmostApplication) }
        }
        Signal.observe(Signal.screenLocked) { _ in
            closeSession(); saveUsage()
        }
        Signal.observe(Signal.screenUnlocked) { _ in
            openSession(NSWorkspace.shared.frontmostApplication)
        }
        openSession(NSWorkspace.shared.frontmostApplication)
        // 每分钟存一次使用记录（有变化才写）；每 10 分钟看看排名或图标有没有变
        let save = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in saveUsage() }
        save.tolerance = 10
        let check = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            let pins = Pins.read()
            let apps = runningApps().filter { !pins.contains($0.bundle) }   // 常驻的不参与热度排序
            if desiredOrder(apps) != order || apps.contains(where: { !FileManager.default.fileExists(atPath: iconPath($0)) }) {
                self?.schedule(idle: 20)
            }
        }
        check.tolerance = 60
        // 日历图标：每天午夜过 1 秒换成新日期；合盖跨过午夜的，唤醒时发现日期变了也马上换
        var shownDay = todayKey()
        let daily = {   // 每天一次：清理用不上的使用记录和图标缓存（有界资源）
            pruneUsage(); saveUsage()
            pruneIcons(keep: Set(runningApps().map(\.bundle) + Pins.read()))
        }
        let dayCheck: () -> Void = { [weak self] in
            let k = todayKey()
            if k != shownDay { shownDay = k; daily(); self?.soon() }
        }
        daily()
        func armMidnight() {
            let next = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0, minute: 0, second: 1), matchingPolicy: .nextTime)!
            let t = Timer(fire: next, interval: 0, repeats: false) { _ in dayCheck(); armMidnight() }
            RunLoop.main.add(t, forMode: .common)
        }
        armMidnight()
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in dayCheck() }
        signal(SIGTERM, SIG_IGN)
        let term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term.setEventHandler { closeSession(); saveUsage(); exit(0) }
        term.resume()
        termSource = term
        watchConfig()
        // 长按图标改了常驻：马上重排
        Signal.observe(Signal.dockApply) { [weak self] _ in self?.soon() }
        schedule(idle: 0)   // 启动时先对齐一次
    }
    var termSource: DispatchSourceSignal?
    var configWatch: DispatchSourceFileSystemObject?

    /// 监听 MTMR 配置文件：谁改了它（我们自己写也会触发），0.2 秒后对一次 Dock，对不上才重写，对得上什么都不做
    func watchConfig() {
        configWatch?.cancel()
        let fd = open(MTMR_ITEMS, O_EVTONLY)
        guard fd >= 0 else {      // 文件暂时不在（被别的程序整个替换中）：稍后再试
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.watchConfig() }
            return
        }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename], queue: .main)
        src.setEventHandler { [weak self] in
            guard let self else { return }
            if !src.data.intersection([.delete, .rename]).isEmpty {
                // 文件被替换成了新文件：换到新文件上继续监听
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.watchConfig() }
            }
            self.soon()
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        configWatch = src
    }
}
