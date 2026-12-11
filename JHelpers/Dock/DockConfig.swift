// 写 MTMR 配置：把 Dock 那一排图片按钮写进 items.json（只动自己的那几项），对得上就不写
import Cocoa

// MARK: - 写 MTMR 配置
func isOurs(_ it: [String: Any]) -> Bool {
    if (it["type"] as? String) == "dock" { return true }                       // MTMR 自带的 dock 由我们替换
    if let img = it["image"] as? [String: Any], let p = img["filePath"] as? String, p.hasPrefix(ICON_DIR) { return true }
    return false
}

func dockItem(_ app: DockApp, icon: String) -> [String: Any] {
    [
        "type": "staticButton",
        "title": "",                // 不写标题 MTMR 会显示一个占位字
        "align": "center",
        "bordered": false,
        "width": SLOT_W,
        "image": ["filePath": icon],
        "actions": [["trigger": "singleTap", "action": "shellScript",
                     "executablePath": "/usr/bin/open", "shellArguments": ["-b", app.bundle]],
                    ["trigger": "longTap", "action": "shellScript",          // 长按：常驻 / 取消常驻
                     "executablePath": DIR + "/tbdock", "shellArguments": ["pin", app.bundle]]],
    ]
}

/// 按 bundles 的顺序重写 MTMR 配置里 Dock 这一段；内容没变就不写（不让 MTMR 白白刷新）
@discardableResult
func writeDock(_ bundles: [String], apps: [DockApp]) -> Bool {
    guard let data = FileManager.default.contents(atPath: MTMR_ITEMS),
          var items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return false }
    let byID = Dictionary(apps.map { ($0.bundle, $0) }, uniquingKeysWith: { a, _ in a })
    // 插入位置：原来 Dock 所在的位置；没有就放在计时器后面；再没有就放在右侧区域前面
    var at = items.firstIndex(where: isOurs)
    items.removeAll(where: isOurs)
    if at == nil {
        if let i = items.firstIndex(where: { (try? JSONSerialization.data(withJSONObject: $0)).flatMap { String(data: $0, encoding: .utf8) }?.contains("tbcore") == true }) {
            at = i + 1
        } else {
            at = items.firstIndex(where: { ($0["align"] as? String) == "right" }) ?? items.count
        }
    }
    let new = bundles.compactMap { b in byID[b].map { dockItem($0, icon: ensureIcon($0)) } }
    items.insert(contentsOf: new, at: min(at!, items.count))
    guard let out = try? JSONSerialization.data(withJSONObject: items, options: [.prettyPrinted, .withoutEscapingSlashes]) else { return false }
    if out == data { return false }
    // 原地写（不换文件），MTMR 才会发现并重新加载
    guard let fh = FileHandle(forWritingAtPath: MTMR_ITEMS) else { return false }
    fh.truncateFile(atOffset: 0); fh.write(out); fh.closeFile()
    try? out.write(to: URL(fileURLWithPath: ITEMS_BACKUP), options: .atomic)
    return true
}

func apply(force: Bool = false) {
    let running = runningApps()
    let pins = Pins.read()
    // 常驻的：在运行的用运行中的那个，没运行的找到 App 位置、图标变暗；卸载了的跳过
    let pinApps: [DockApp] = pins.compactMap { b in
        if let a = running.first(where: { $0.bundle == b }) { return a }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: b).map { DockApp(bundle: b, url: $0, dim: true) }
    }
    let rest = running.filter { !pins.contains($0.bundle) }
    let smart = desiredOrder(rest)                      // 非常驻的照常按热度排
    let full = pinApps.map(\.bundle) + smart
    let all = pinApps + rest
    let iconsChanged = all.contains { !FileManager.default.fileExists(atPath: iconPath($0)) }
    // 不只看内存里记的顺序：配置文件里实际的 Dock（顺序 + 图标）和该有的对不上也要重写
    //   （被别的程序写回了旧配置、常驻的 App 退出 / 打开了要换亮暗图标）
    let byID = Dictionary(all.map { ($0.bundle, $0) }, uniquingKeysWith: { a, _ in a })
    let expected = full.compactMap { b in byID[b].map { [b, iconPath($0)] } }
    let onDisk = configDockEntries()
    guard force || smart != order || iconsChanged || !configHasDock() || (onDisk != nil && onDisk! != expected) else { return }
    order = smart
    Store.writeJSON(ORDER_FILE, order)
    writeDock(full, apps: all)
}

/// 配置文件里实际的 Dock：每个按钮的 [bundle id, 图标路径]；读不了返回 nil（这时不动配置）
func configDockEntries() -> [[String]]? {
    guard let data = FileManager.default.contents(atPath: MTMR_ITEMS),
          let items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
    return items.filter(isOurs).compactMap { it in
        guard let b = ((it["actions"] as? [[String: Any]])?.first?["shellArguments"] as? [String])?.last,
              let icon = (it["image"] as? [String: Any])?["filePath"] as? String else { return nil }
        return [b, icon]
    }
}

func configHasDock() -> Bool {
    guard let data = FileManager.default.contents(atPath: MTMR_ITEMS),
          let items = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return true }
    let ours = items.filter(isOurs)
    return !ours.isEmpty && !ours.contains { ($0["type"] as? String) == "dock" }
}
