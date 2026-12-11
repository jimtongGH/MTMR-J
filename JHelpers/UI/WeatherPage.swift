// 天气页（点主界面的天气打开）：接下来 24 小时（每小时一格）、10 天（两段都能左右滑），最后是现在的体感温度和下一次日落 / 日出。
// 只读主界面天气部件存下的快照（Weather.read），自己不联网；快照每 10 分钟由部件更新，这里每分钟看一眼有没有变
import Cocoa

extension App {
    var weatherSpec: PageSpec {
        PageSpec(ids: ["close", "hours", "gap", "days", "gap", "feels", "sun"], idleAfter: 15, every: 60,
                 refresh: { [weak self] in self?.refreshWeather() },
                 onShow: { [weak self] in self?.weatherShown = Weather.read() })
    }

    func weatherItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        guard let w = weatherShown else {
            guard key == "hours" else { return nil }
            item.view = NSTextField(labelWithString: "还没有天气数据")
            return item
        }
        switch key {
        case "hours":
            let cells = w.hours.map { ForecastCell(top: Weather.hourLabel($0.time, tzOffset: w.tzOffset),
                                                   icon: $0.icon, text: Weather.degrees($0.temp)) }
            item.view = scrollRow(cells, maxWidth: 400)
        case "days":
            let cells = w.days.map { ForecastCell(top: Weather.dayLabel($0.date, tzOffset: w.tzOffset),
                                                  icon: $0.icon, text: Weather.degrees($0.high) + " " + Weather.degrees($0.low),
                                                  dimFrom: Weather.degrees($0.high).count + 1) }
            item.view = scrollRow(cells, maxWidth: 360)
        case "feels":
            guard let f = w.feels else { return nil }
            item.view = ForecastCell(top: Weather.label("feels"), icon: "thermometer.medium", text: Weather.degrees(f))
        case "sun":
            guard let e = Weather.nextSunEvent(w.days, now: Date()) else { return nil }
            item.view = ForecastCell(top: Weather.label(e.sunset ? "sunset" : "sunrise"), icon: e.sunset ? "sunset.fill" : "sunrise.fill",
                                     text: Weather.clockLabel(e.time, tzOffset: w.tzOffset))
        default:
            return nil
        }
        return item
    }

    /// 快照变了才重建页面
    func refreshWeather() {
        if let w = Weather.read(), w != weatherShown { show(.weather) }
    }
}

/// 预报的一格：上面小字（时间 / 星期），下面图标 + 温度。和主界面歌名、天气同一种上下两排的样子
final class ForecastCell: NSView {
    /// icon：SF Symbol 名
    init(top: String, icon: String, text: String, dimFrom: Int? = nil) {
        super.init(frame: .zero)
        let t = NSTextField(labelWithString: top)
        t.font = .systemFont(ofSize: 10); t.textColor = .secondaryLabelColor
        let img = NSImageView(image: NSImage(systemSymbolName: icon, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 12, weight: .regular).applying(.preferringMulticolor())) ?? NSImage())
        let v = NSTextField(labelWithString: "")
        let s = NSMutableAttributedString(string: text, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                                                                     .foregroundColor: NSColor.white])
        if let d = dimFrom, d < text.count {   // 最低温：灰一点
            s.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: NSRange(location: d, length: text.count - d))
        }
        v.attributedStringValue = s
        let line = NSStackView(views: [img, v]); line.spacing = 3
        let col = NSStackView(views: [t, line]); col.orientation = .vertical; col.spacing = -1; col.alignment = .centerX
        col.translatesAutoresizingMaskIntoConstraints = false
        addSubview(col)
        NSLayoutConstraint.activate([col.centerXAnchor.constraint(equalTo: centerXAnchor), col.centerYAnchor.constraint(equalTo: centerYAnchor),
                                     widthAnchor.constraint(greaterThanOrEqualTo: col.widthAnchor, constant: 8),
                                     heightAnchor.constraint(equalToConstant: 30)])
    }
    required init?(coder: NSCoder) { fatalError() }
}
