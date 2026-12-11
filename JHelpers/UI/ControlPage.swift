// 控制中心：睡眠 / 息屏 / 锁屏、深色 / 夜览开关、键盘背光 / 亮度 / 音量滑块
import Cocoa

extension App {
    /// 按离手指的远近排：打开时手指在右边（电量旁），最常用的调节放最右边；
    /// 睡眠 / 息屏 / 锁屏 不常用、误触代价大，放最左边离手指最远
    var controlSpec: PageSpec {
        PageSpec(ids: ["close", "sleep", "displayOff", "lock", "gap", "dark", "night", "gap", "kbd", "bright", "volume"],
                 idleAfter: 12, every: 1, refresh: { [weak self] in self?.refreshToggles() })
    }

    func controlItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        switch (mode, key) {
        case (.control, "sleep"), (.control, "displayOff"), (.control, "lock"):
            let (sym, run): (String, () -> Void) = key == "sleep" ? ("zzz", { spawnDetached("/usr/bin/pmset", ["sleepnow"]) })
                : key == "displayOff" ? ("display", { spawnDetached("/usr/bin/pmset", ["displaysleepnow"]) })
                : ("lock.fill", { Sys.lock() })
            let b = TapButton(symbol: sym, width: 56)
            b.onTap = { [weak self] in run(); self?.finish() }
            item.view = b
        case (.control, "dark"), (.control, "night"):
            let sym = key == "dark" ? "circle.righthalf.filled" : "sun.horizon.fill"
            let b = TapButton(symbol: sym, width: 56)
            b.onTap = { [weak self] in
                guard let self else { return }
                if key == "dark" { Sys.dark.toggle() } else { Sys.night.toggle() }
                self.resetIdle(); self.refreshToggles()
            }
            b.identifier = NSUserInterfaceItemIdentifier(sym)   // 记下符号名，上色时重画图标
            toggles[String(key)] = b
            let on = toggleState(String(key)); toggleShown[String(key)] = on
            paint(b, on: on)
            item.view = b
        case (.control, "kbd"), (.control, "bright"), (.control, "volume"):
            let s = NSSliderTouchBarItem(identifier: id)
            let (lo, hi): (String, String) = key == "kbd" ? ("light.min", "light.max")
                : key == "bright" ? ("sun.min", "sun.max") : ("speaker.fill", "speaker.wave.3.fill")
            s.minimumValueAccessory = NSSliderAccessory(image: NSImage(systemSymbolName: lo, accessibilityDescription: nil)!)
            s.maximumValueAccessory = NSSliderAccessory(image: NSImage(systemSymbolName: hi, accessibilityDescription: nil)!)
            s.valueAccessoryWidth = .default
            s.slider.minValue = 0; s.slider.maxValue = 1
            s.slider.doubleValue = Double(key == "kbd" ? Sys.keyboard : key == "bright" ? Sys.brightness : Sys.volume)
            s.minimumSliderWidth = 100; s.maximumSliderWidth = 170   // 尽量占满剩下的宽度
            let k = String(key)
            s.target = self; s.action = #selector(slid(_:))
            s.slider.identifier = NSUserInterfaceItemIdentifier(k)
            return s
        default:
            return nil
        }
        return item
    }
    @objc func slid(_ s: NSSliderTouchBarItem) {
        resetIdle()
        let v = Float(s.slider.doubleValue)
        // 改数值的同时弹出系统提示框
        switch s.slider.identifier?.rawValue {
        case "kbd": Sys.keyboard = v; Sys.showOSD(.keyboard, v)
        case "bright": Sys.brightness = max(v, 0.02); Sys.showOSD(.brightness, max(v, 0.02))     // 不让屏幕全黑
        default: Sys.volume = v; Sys.showOSD(v < 0.001 ? .muted : .volume, v)
        }
    }
    func toggleState(_ k: String) -> Bool {
        k == "dark" ? Sys.dark : Sys.night
    }
    /// 打开的开关：图标变青绿色、底色微亮
    func paint(_ b: TapButton, on: Bool) {
        // Touch Bar 上的按钮不认 contentTintColor，直接换成带颜色的图标
        if let sym = b.identifier?.rawValue, let img = NSImage(systemSymbolName: sym, accessibilityDescription: nil) {
            b.image = on ? img.withSymbolConfiguration(.init(paletteColors: [accent])) : img
        }
        b.bezelColor = on ? NSColor(white: 0.36, alpha: 1) : nil
    }
    func refreshToggles() {
        for (k, b) in toggles {
            let on = toggleState(k)
            if toggleShown[k] != on { toggleShown[k] = on; paint(b, on: on) }
        }
    }
}
