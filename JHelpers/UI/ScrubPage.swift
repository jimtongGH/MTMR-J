// Safari 视频进度条：整条宽的滑块、播放 / 暂停、倍速
import Cocoa

extension App {
    static let rates: [Double] = [0.75, 1, 1.25, 1.5, 2]
    /// 整条 Touch Bar 宽，拖起来更准
    var scrubSpec: PageSpec {
        PageSpec(ids: ["close", "vplay", "vcur", "vslider", "vtotal", "vrate"], idleAfter: 6, every: 0.5, refreshNow: true,
                 refresh: { [weak self] in self?.refreshScrub() })
    }

    func scrubItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        switch (mode, key) {
        case (.scrub, "vplay"):
            let b = TapButton(symbol: "pause.fill", width: 56)
            b.onTap = { [weak self] in SafariVideo.toggle(); self?.resetIdle(); self?.refreshScrub() }
            scrubPlay = b
            item.view = b
        case (.scrub, "vcur"), (.scrub, "vtotal"):
            let l = key == "vcur" ? scrubCur : scrubTotal
            l.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
            l.textColor = key == "vcur" ? accent : .secondaryLabelColor
            l.alignment = key == "vcur" ? .right : .left
            l.widthAnchor.constraint(equalToConstant: 66).isActive = true
            item.view = l
        case (.scrub, "vslider"):
            let s = NSSliderTouchBarItem(identifier: id)
            s.slider.minValue = 0; s.slider.maxValue = 1
            s.minimumSliderWidth = 480; s.maximumSliderWidth = 560   // 剩下的宽度都给它
            s.target = self; s.action = #selector(scrubbed(_:))
            scrubSlider = s
            return s

        case (.scrub, "vrate"):    // 播放速度
            let seg = NSSegmentedControl(labels: App.rates.map { $0 == 1 ? "1×" : String(format: "%g×", $0) },
                                         trackingMode: .selectOne, target: self, action: #selector(rated(_:)))
            seg.selectedSegment = 1
            scrubRate = seg
            item.view = seg
        default:
            return nil
        }
        return item
    }
    @objc func scrubbed(_ s: NSSliderTouchBarItem) {
        resetIdle(); scrubTouched = Date()
        guard scrubDuration > 0 else { return }
        let dur = scrubDuration
        let t = s.slider.doubleValue * dur
        scrubCur.stringValue = fmtVideo(t)
        // 拖动中每 0.1 秒跳一次，松手后再跳到最终位置
        if Date().timeIntervalSince(lastSeek) > 0.1 { lastSeek = Date(); SafariVideo.seek(t) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, Date().timeIntervalSince(self.scrubTouched) >= 0.14 else { return }
            guard let sl = self.scrubSlider else { return }
            SafariVideo.seek(sl.slider.doubleValue * dur)
        }
    }
    @objc func rated(_ seg: NSSegmentedControl) {
        resetIdle(); Haptic.shared.tap(3)
        SafariVideo.setRate(App.rates[seg.selectedSegment])
    }
    func refreshScrub() {
        guard Date().timeIntervalSince(scrubTouched) > 0.8 else { return }   // 手指在拖：不查不改
        guard let st = SafariVideo.state() else {
            if !SafariVideo.locate() { finish() }    // 视频没了（关了标签页）就收起
            return
        }
        scrubDuration = st.duration.isFinite && st.duration > 0 ? st.duration : 0
        scrubTotal.setIfChanged(fmtVideo(scrubDuration))
        let seg = App.rates.firstIndex(where: { abs($0 - st.rate) < 0.01 }) ?? -1   // 网页自己设了别的倍速：都不选
        if scrubRate?.selectedSegment != seg { scrubRate?.selectedSegment = seg }
        if scrubPaused != st.paused {
            scrubPaused = st.paused
            scrubPlay?.image = NSImage(systemSymbolName: st.paused ? "play.fill" : "pause.fill", accessibilityDescription: nil)
        }
        scrubCur.setIfChanged(fmtVideo(min(max(st.current, 0), scrubDuration)))
        let pos = scrubDuration > 0 ? min(max(st.current / scrubDuration, 0), 1) : 0
        if let sl = scrubSlider?.slider, abs(sl.doubleValue - pos) > 0.0005 { sl.doubleValue = pos }
    }
}
