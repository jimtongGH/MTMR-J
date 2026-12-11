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
