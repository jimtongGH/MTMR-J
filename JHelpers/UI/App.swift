// Touch Bar 页面程序的骨架：状态、启动、页面切换、空闲自动收起、按页面分发按钮。
// 每个页面的布局、按钮和刷新在各自的 *Page.swift 里（extension App）
import Cocoa
import UserNotifications

enum Mode: String { case menu, ruler, manage, alert, idle, control, scrub, pins, weather }   // idle：被点通知唤起，处理完就退出

/// 一个页面的配置：有哪些按钮、多久没人碰自动收起、多久刷新一次
struct PageSpec {
    var ids: [String]                       // "gap" = 固定大间隔
    var idleAfter: TimeInterval
    var every: TimeInterval = 0             // 0 = 不定时刷新
    var refreshNow = false                  // 显示时先刷新一次
    var refresh: (() -> Void)? = nil
    var principal: String? = nil            // 放在 Touch Bar 正中间的按钮
    var onIdle: (() -> Void)? = nil         // 自动收起前要做的事
    var onShow: (() -> Void)? = nil         // 建按钮之前要准备的状态
}

final class App: NSObject, NSApplicationDelegate, NSTouchBarDelegate, NSWindowDelegate, NSTextFieldDelegate, UNUserNotificationCenterDelegate {
    var mode: Mode
    let startMode: Mode
    var bar: NSTouchBar?
    var idle: Timer?
    var tick: Timer?
    var current: PageSpec?

    // 刻度尺
    let ruler = Ruler(frame: NSRect(x: 0, y: 0, width: 700, height: 30))
    let valueLabel = NSTextField(labelWithString: "")
    var manualPanel: NSPanel?
    let field = NSTextField()
    let preview = NSTextField(labelWithString: "")

    // 管理页
    var shownIDs: [String] = []
    var row: ReorderRow?
    var timersWidth: CGFloat = 0

    // 视频进度条
    var scrubSlider: NSSliderTouchBarItem?
    let scrubCur = NSTextField(labelWithString: ""), scrubTotal = NSTextField(labelWithString: "")
    var scrubPlay: TapButton?
    var scrubRate: NSSegmentedControl?
    var scrubTouched = Date.distantPast
    var scrubDuration: Double = 0        // 最近一次读到的视频总时长（拖动时用，不再现查）
    var scrubPaused: Bool?
    var toggleShown: [String: Bool] = [:]
    var lastSeek = Date.distantPast

    // 天气页
    var weatherShown: Weather.Snapshot?

    // 控制中心
    var toggles: [String: TapButton] = [:]

    // 提醒页
    var alertQueue: [String] = []
    var alertID: String?
    let alertLabel = NSTextField(labelWithString: "")
    var ringing: Timer?
    var ringUntil = Date()
    var returnTo: Mode?          // 从管理页点进提醒页时，处理完回管理页
    var ringOnStart = true
    var idleExit: Timer?

    init(mode: Mode, alertID: String? = nil) {
        self.mode = mode; self.startMode = mode
        if let alertID { alertQueue = [alertID] }
    }

    /// 通知的代理要在启动完成前设好，被点通知唤起时才收得到回应
    func applicationWillFinishLaunching(_ n: Notification) { Notify.setup(delegate: self) }

    func applicationDidFinishLaunching(_ n: Notification) {
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 21, weight: .regular)
        valueLabel.textColor = accent
        valueLabel.alignment = .right
        valueLabel.widthAnchor.constraint(equalToConstant: 118).isActive = true
        ruler.widthAnchor.constraint(equalToConstant: 700).isActive = true
        ruler.onChange = { [weak self] m in self?.valueLabel.stringValue = fmtClock(m) }
        ruler.onTouch = { [weak self] in self?.resetIdle() }
        ruler.pos = Double(readRulerLast())   // 停在上次用刻度尺开始的值
        alertLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        alertLabel.textColor = .systemRed
        Notify.prune()   // 已经处理掉的计时器，把它的通知也收走
        if mode == .idle {
            // 被点通知唤起：等通知的回应（通常几十毫秒就到），没等到就退出
            idleExit = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { _ in exit(0) }
            return
        }
        if mode == .alert {
            listenAsAlertPage()
            if ringOnStart, let id = alertQueue.first { Notify.post(id) }
            nextAlert(ring: ringOnStart)
            return
        }
        show(mode)
    }

    /// 提醒页开着时：别的计时器到点、或者在通知上点了按钮，都交给这里处理
    var listening = false
    func listenAsAlertPage() {
        guard !listening else { return }
        listening = true
        Signal.observe(Signal.timerAlert) { [weak self] n in
            guard let self, let id = n.object as? String else { return }
            Notify.post(id)
            if self.mode == .alert { if !self.alertQueue.contains(id) { self.alertQueue.append(id) } }
            else { self.alertQueue = [id]; self.nextAlert() }
        }
        Signal.observe(Signal.timerAction) { [weak self] n in
            guard let self, let s = n.object as? String, let bar = s.firstIndex(of: "|") else { return }
            self.handle(action: String(s[..<bar]), id: String(s[s.index(after: bar)...]))
        }
    }

    func show(_ m: Mode) {
        idleExit?.invalidate(); idleExit = nil
        if m == .alert {
            // 记下自己是提醒页，别的进程（到点、点通知）会把事情交过来
            Store.writeText(ALERT_PID, "\(getpid())")
            listenAsAlertPage()
        }
        // 先盖上新页面再关旧页面，中间不会露出别的 App 的 Touch Bar（比如输入法选字栏）
        let old = bar
        defer { if let old { dismissModal(old) } }
        mode = m
        guard let spec = spec(for: m) else { return }
        current = spec
        spec.onShow?()
        let tb = NSTouchBar()
        tb.delegate = self
        let uid = UUID().uuidString
        tb.defaultItemIdentifiers = spec.ids.map { $0 == "gap" ? .fixedSpaceLarge : NSTouchBarItem.Identifier("\(m.rawValue).\($0).\(uid)") }
        if let p = spec.principal { tb.principalItemIdentifier = NSTouchBarItem.Identifier("\(m.rawValue).\(p).\(uid)") }
        bar = tb
        presentModal(tb)
        tick?.invalidate(); tick = nil
        if let r = spec.refresh, spec.every > 0 {
            if spec.refreshNow { r() }
            tick = Timer.scheduledTimer(withTimeInterval: spec.every, repeats: true) { _ in r() }
            tick?.tolerance = 0.1
        }
        resetIdle()
    }

    private func spec(for m: Mode) -> PageSpec? {
        switch m {
        case .menu:    show(.manage); return nil         // 添加页已经并进管理页
        case .ruler:   return rulerSpec
        case .manage:  return manageSpec
        case .alert:   return alertSpec
        case .control: return controlSpec
        case .scrub:   return scrubSpec
        case .pins:    return pinsSpec
        case .weather: return weatherSpec
        case .idle:    return nil
        }
    }

    /// 一段时间没人碰就收起，回到主界面
    func resetIdle() {
        idle?.invalidate()
        guard let spec = current else { return }
        idle = Timer.scheduledTimer(withTimeInterval: spec.idleAfter, repeats: false) { [weak self] _ in
            spec.onIdle?()
            self?.finish()
        }
        idle?.tolerance = 0.5
    }

    func finish() {
        if let b = bar { dismissModal(b) }
        exit(0)
    }

    /// 按当前页面分发；✕ 每页都有
    func touchBar(_ tb: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let key = id.rawValue.split(separator: ".")[1]
        let item = NSCustomTouchBarItem(identifier: id)
        if key == "close" {
            let b = TapButton(symbol: "xmark", width: 56); b.onTap = { [weak self] in self?.finish() }
            item.view = b
            return item
        }
        switch mode {
        case .menu, .ruler, .manage: return timersItem(key, id, item)
        case .alert:   return alertItem(key, id, item)
        case .control: return controlItem(key, id, item)
        case .scrub:   return scrubItem(key, id, item)
        case .pins:    return pinsItem(key, id, item)
        case .weather: return weatherItem(key, id, item)
        case .idle:    return nil
        }
    }
}

// MARK: - 入口
func runUI(_ m: Mode, alertID: String? = nil, ring: Bool = true) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = App(mode: m, alertID: alertID)
    delegate.ringOnStart = ring
    app.delegate = delegate
    app.run()
    exit(0)
}
