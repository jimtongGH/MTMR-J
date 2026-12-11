// 计时器页面：刻度尺、管理页（正在运行的计时器 + 常用时长 + 刻度尺）、手动输入
import Cocoa

/// 管理页的常用时长是否收起（记住上次的选择）
let presetsHidden = Flag(".presets-hidden")

extension App {
    /// 刻度尺页 / 管理页 = 左边正在运行的计时器 + 右边常用时长 + 最右刻度尺；
    /// 收起常用时长时计时器占满，只留展开按钮和刻度尺。轮盘紧跟在最后一个常用时长后面，间距和其他按钮一样
    var rulerSpec: PageSpec { PageSpec(ids: ["back", "ruler", "value", "manual", "start"], idleAfter: 90) }
    var manageSpec: PageSpec {
        let ids = readTimers().isEmpty ? ["close", "presets", "dial"]
                : presetsHidden.isOn ? ["close", "timers", "fold", "dial"]
                                     : ["close", "timers", "fold", "presets", "dial"]
        return PageSpec(ids: ids, idleAfter: 45, every: 0.5, refresh: { [weak self] in self?.refreshManage() },
                        onShow: { [weak self] in
                            guard let self else { return }
                            self.timersWidth = 0     // 没有计时器时常用时长占满
                            self.shownIDs = readTimers().map(\.id); self.row = nil   // 记下这次显示的，删光后就不会每秒重建（闪烁）
                        })
    }

    func timersItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        switch (mode, key) {
        case (.manage, "presets"), (.menu, "presets"):
            let buttons: [NSView] = readPresets().map { m in
                let b = TapButton(title: fmtPreset(m))
                b.widthAnchor.constraint(greaterThanOrEqualToConstant: 72).isActive = true
                b.onTap = { [weak self] in startTimer(Double(m)); self?.finish() }
                b.onLong = { [weak self] in
                    writePresets(readPresets().filter { $0 != m })
                    self?.show(.manage)
                }
                return b
            }
            // 剩下的宽度：整条 1085 点，减去 ✕(56)、轮盘(64)、计时器一排、收起按钮(36)，以及每两个按钮之间约 9 点的间距
            let hasTimers = timersWidth > 0
            let used = 56 + 64 + (hasTimers ? timersWidth + 36 + 9 * 4 : 9 * 2)
            item.view = scrollRow(buttons, maxWidth: 1085 - used - 4, fill: true)   // 轮盘固定在最右边
        case (.manage, "fold"):    // 收起 / 展开常用时长
            let b = TapButton(symbol: presetsHidden.isOn ? "chevron.left.2" : "chevron.right.2", width: 36)
            b.onTap = { [weak self] in presetsHidden.toggle(); self?.resetIdle(); self?.show(.manage) }
            item.view = b
        case (.manage, "dial"), (.menu, "dial"):
            let b = TapButton(symbol: "dial.medium", width: 64); b.onTap = { [weak self] in self?.show(.ruler) }
            item.view = b
        // ---- 刻度尺 ----
        case (.ruler, "back"):
            let b = TapButton(symbol: startMode == .ruler ? "xmark" : "chevron.left", width: 56)
            b.onTap = { [weak self] in
                guard let self else { return }
                self.manualPanel?.orderOut(nil)
                self.startMode == .ruler ? self.finish() : self.show(.manage)
            }
            item.view = b
        case (.ruler, "ruler"): item.view = ruler
        case (.ruler, "value"): item.view = valueLabel
        case (.ruler, "manual"):
            let b = TapButton(symbol: "keyboard", width: 64); b.onTap = { [weak self] in self?.openManual() }
            item.view = b
        case (.ruler, "start"):
            let b = TapButton(symbol: "play.fill", width: 92)
            b.bezelColor = accent.withAlphaComponent(0.85)
            b.contentTintColor = .black
            b.onTap = { [weak self] in guard let self else { return }; saveRulerLast(self.ruler.value); self.startCustom(self.ruler.value) }
            item.view = b

        // ---- 管理页 ----
        case (.manage, "timers"):
            let timers = readTimers()
            shownIDs = timers.map(\.id)
            let r = ReorderRow()
            // 计时器最多占一半左右，多了就在里面左右滑；常用时长那排至少留 3 个按钮的宽度
            let presetsMin = min(CGFloat(readPresets().count), 3) * 80
            // 收起时：整条 1085 减 ✕(56)、«(36)、轮盘(64) 和 3 个约 9 点的间距
            let full = ReorderRow.width(for: timers.count)
            let roomHidden: CGFloat = 1085 - 56 - 36 - 64 - 27 - 4
            // 收起时计时器一排占满剩下的宽度，« 和轮盘固定在最右边
            timersWidth = presetsHidden.isOn ? roomHidden : min(full, 870 - presetsMin - 70, 440)
            r.widthAnchor.constraint(equalToConstant: timersWidth).isActive = true
            r.heightAnchor.constraint(equalToConstant: 30).isActive = true
            r.titleFor = { [weak self] t in self?.title(for: t) ?? NSAttributedString() }
            r.timers = timers
            r.onTouch = { [weak self] in self?.resetIdle() }
            r.onTap = { [weak self] id in
                guard let self else { return }
                if readTimers().first(where: { $0.id == id })?.fired == true {
                    self.returnTo = .manage; self.alertQueue = [id]; self.nextAlert(ring: false)
                } else {
                    self.act { toggleTimer(id) }
                }
            }
            r.onCancel = { [weak self] id in self?.act { cancelTimer(id) } }
            r.onMove = { [weak self] ids in self?.act { reorderTimers(ids) } }
            row = r
            item.view = r
        default:
            return nil
        }
        return item
    }
    func startCustom(_ m: Int) {
        var p = readPresets()
        if !p.contains(m) { p.append(m); writePresets(p) }
        startTimer(Double(m))
        finish()
    }

    @objc func openManual() {
        resetIdle()
        if let p = manualPanel { NSApp.activate(ignoringOtherApps: true); p.makeKeyAndOrderFront(nil); return }
        let W: CGFloat = 320, H: CGFloat = 170
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: W, height: H), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        p.title = "输入计时时长"; p.level = .floating; p.delegate = self
        let v = p.contentView!
        preview.font = .monospacedDigitSystemFont(ofSize: 26, weight: .regular)
        preview.textColor = accent; preview.alignment = .center
        preview.frame = NSRect(x: 0, y: 112, width: W, height: 34)
        preview.stringValue = fmtClock(ruler.value)
        v.addSubview(preview)
        field.frame = NSRect(x: 40, y: 74, width: W - 80, height: 28)
        field.font = .systemFont(ofSize: 16); field.alignment = .center
        field.placeholderString = "90、90m、1:30、1h30m、1.5h"
        field.delegate = self; field.target = self; field.action = #selector(confirmManual)
        v.addSubview(field)
        let c = NSButton(title: "取消", target: self, action: #selector(closeManual))
        c.bezelStyle = .rounded; c.keyEquivalent = "\u{1b}"; c.frame = NSRect(x: W - 206, y: 18, width: 90, height: 32); v.addSubview(c)
        let ok = NSButton(title: "开始", target: self, action: #selector(confirmManual))
        ok.bezelStyle = .rounded; ok.keyEquivalent = "\r"; ok.frame = NSRect(x: W - 110, y: 18, width: 94, height: 32); v.addSubview(ok)
        manualPanel = p
        p.center()
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(field)
    }
    func controlTextDidChange(_ n: Notification) {
        resetIdle()
        if let m = parseDuration(field.stringValue) { preview.stringValue = fmtClock(m); preview.textColor = accent; ruler.pos = Double(m) }
        else { preview.textColor = accent.withAlphaComponent(0.35) }
    }
    @objc func confirmManual() {
        guard let m = parseDuration(field.stringValue) else { NSSound.beep(); return }
        startCustom(m)
    }
    @objc func closeManual() { manualPanel?.orderOut(nil) }
    func windowShouldClose(_ w: NSWindow) -> Bool { w.orderOut(nil); return false }

    func title(for t: TimerInfo) -> NSAttributedString {
        let s = NSMutableAttributedString(string: t.label + "  ", attributes: [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
        let text = (t.paused ? "⏸ " : "⏱ ") + (t.fired ? fmtOver(t.left) : fmtLeft(t.left))
        let color: NSColor = t.fired ? .systemRed : (t.paused ? .secondaryLabelColor : accent)
        s.append(NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 16, weight: .regular), .foregroundColor: color]))
        return s
    }

    func act(_ op: () -> Void) {
        resetIdle()
        op()                 // 直接改状态文件，几毫秒
        refreshManage()
    }

    func refreshManage() {
        guard mode == .manage else { return }
        let timers = readTimers()
        if row?.dragging == true { row?.timers = timers; return }          // 拖动中不重建
        if timers.map(\.id).sorted() != shownIDs.sorted() { show(.manage); return }
        shownIDs = timers.map(\.id)
        row?.timers = timers
    }
}
