// 图标：缓存成 PNG（常驻没运行的画暗），日历图标画上当天日期
import Cocoa

// MARK: - 图标缓存
/// 图标文件名带上 App 的版本标记（Info.plist 的修改时间）：App 更新、图标换了，文件名就变，自动重新生成
func iconPath(_ app: DockApp) -> String {
    let plist = app.url.appendingPathComponent("Contents/Info.plist").path
    let mtime = (try? FileManager.default.attributesOfItem(atPath: plist)[.modificationDate] as? Date)?.timeIntervalSince1970
        ?? (try? FileManager.default.attributesOfItem(atPath: app.url.path)[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    let safe = app.bundle.replacingOccurrences(of: "/", with: "_")
    // 日历的图标每天不一样：文件名带上日期，过了午夜文件名变了就重新生成
    let day = app.bundle == CALENDAR ? "-d" + todayKey() : ""
    return ICON_DIR + "/\(safe)-\(Int(mtime))\(day)\(app.dim ? "-off" : "")-\(ICON_PT)c.png"   // 尺寸也写进文件名，改尺寸会自动重新生成
}

func ensureIcon(_ app: DockApp) -> String {
    let path = iconPath(app)
    if FileManager.default.fileExists(atPath: path) { return path }
    // 旧版本的图标删掉
    let prefix = app.bundle.replacingOccurrences(of: "/", with: "_") + "-"
    for f in (try? FileManager.default.contentsOfDirectory(atPath: ICON_DIR)) ?? [] where f.hasPrefix(prefix) {
        try? FileManager.default.removeItem(atPath: ICON_DIR + "/" + f)
    }
    if let rep = renderIcon(app, date: Date()) {
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    return path
}

/// 有界：图标缓存里不属于当前任何候选 App 的删掉（App 卸载、换图标后留下的旧文件）
func pruneIcons(keep: Set<String>) {
    let files = (try? FileManager.default.contentsOfDirectory(atPath: ICON_DIR)) ?? []
    var n = 0
    for f in files where !keep.contains(where: { f.hasPrefix($0.replacingOccurrences(of: "/", with: "_") + "-") }) {
        try? FileManager.default.removeItem(atPath: ICON_DIR + "/" + f); n += 1
    }
    if n > 0 { Log.named("dock")("清理图标缓存 \(n) 个") }
}

func renderIcon(_ app: DockApp, date: Date) -> NSBitmapImageRep? {
    // 2 倍像素（Retina 清晰）
    let icon = NSWorkspace.shared.icon(forFile: app.url.path)
    let px = ICON_PT * 2
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    // macOS 图标四周留了约 10% 透明边（824/1024），裁掉它让图案更大
    let m = CGFloat(px) * 0.1
    icon.draw(in: NSRect(x: -m, y: -m, width: CGFloat(px) + 2 * m, height: CGFloat(px) + 2 * m),
              from: .zero, operation: .sourceOver, fraction: app.dim ? 0.4 : 1)   // 没在运行的常驻 App：变暗
    if app.bundle == CALENDAR { paintDate(rep, px: CGFloat(px), date: date) }
    NSGraphicsContext.restoreGraphicsState()
    rep.size = NSSize(width: ICON_PT, height: ICON_PT)
    return rep
}

// MARK: - 日历图标显示当天日期（和系统 Dock 里的日历一样）
let CALENDAR = "com.apple.iCal"
func todayKey(_ d: Date = Date()) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d%02d%02d", c.year!, c.month!, c.day!)
}
/// 在已经画好的日历图标上：用图标自己的颜色盖掉原来写死的"JUL 17"，再写上当天的月份和日期
func paintDate(_ rep: NSBitmapImageRep, px: CGFloat, date: Date) {
    // 取图标自己的颜色：红条、白底的上下两端（取在左侧没有文字的地方）
    func color(_ fx: CGFloat, _ fyTop: CGFloat) -> NSColor {
        rep.colorAt(x: Int(px * fx), y: Int(px * fyTop)) ?? .white       // colorAt 的 y 从上往下数
    }
    let red = color(0.12, 0.17), bodyTop = color(0.12, 0.36), bodyBottom = color(0.12, 0.88)
    let top = { (f: CGFloat) in px * (1 - f) }                            // 从上往下的比例 → 绘图坐标
    // 盖掉原来的月份（红条里）和日期（白底上）
    red.setFill()
    NSRect(x: px * 0.2, y: top(0.27), width: px * 0.6, height: px * 0.17).fill()
    NSGradient(starting: bodyBottom, ending: bodyTop)?.draw(in: NSRect(x: px * 0.12, y: top(0.92), width: px * 0.76, height: px * 0.58), angle: 90)
    // 月份：跟系统语言走（中文 "12月"，英文 "DEC"）
    let lang = Locale(identifier: Locale.preferredLanguages.first ?? "en")
    let f = DateFormatter(); f.locale = lang; f.setLocalizedDateFormatFromTemplate("MMM")
    let month = f.string(from: date).uppercased()
    let day = String(Calendar.current.component(.day, from: date))
    func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, centerFromTop: CGFloat) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let a = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let w = a.size().width
        let baseline = top(centerFromTop) - font.capHeight / 2
        a.draw(at: NSPoint(x: (px - w) / 2, y: baseline + font.descender))
    }
    draw(month, size: px * 0.175, weight: .semibold, color: .white, centerFromTop: 0.19)
    draw(day, size: px * 0.60, weight: .light, color: NSColor(white: 0.18, alpha: 1), centerFromTop: 0.625)
}
