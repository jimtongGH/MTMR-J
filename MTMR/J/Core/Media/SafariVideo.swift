// Safari 网页视频的进度读写（进度条页面、⏯ 用）
//   前提：Safari「开发」菜单里勾选了「允许来自 Apple 事件的 JavaScript」；第一次用时系统会问能不能控制 Safari
//   找视频的规则和主界面那一项一样：先找正在放的，没有就找放过一段、暂停中的
//   所有操作走同一个预编译脚本的处理器，不再每次现编译；Safari 卡住时最多等 3 秒（页面在主线程上，不能被拖死）
import Foundation

enum SafariVideo {
    struct State { var paused: Bool; var current: Double; var duration: Double; var rate: Double }

    /// 在页面里找到"那个视频"的 JS 片段（v = 找到的视频，找不到是 undefined）
    static let pick = "const vs=[...document.querySelectorAll('video')].filter(v=>v.duration>0&&isFinite(v.duration));"
        + "const v=vs.find(v=>!v.paused&&!v.ended)||vs.find(v=>v.currentTime>1&&!v.ended);"

    private static let script = Script(name: "SafariVideo", source: """
        on locate(js)
            with timeout of 3 seconds
            tell application "Safari"
                set best to ""
                repeat with w in windows
                    try
                        set t to current tab of w
                        set r to do JavaScript js in t
                        set spec to (index of t as text) & "|" & (id of w as text)
                        if r is "P" then return spec
                        if r is "S" and best is "" then set best to spec
                    end try
                end repeat
                return best
            end tell
            end timeout
        end locate
        on runin(tabIndex, winID, js)
            with timeout of 3 seconds
                tell application "Safari" to return do JavaScript js in tab (tabIndex as integer) of window id (winID as integer)
            end timeout
        end runin
        """)

    /// 视频所在的标签页（之后的读写都对它）
    private static var target: (tab: String, win: String)?

    /// 在所有窗口的当前标签页里找视频：优先正在放的
    @discardableResult static func locate() -> Bool {
        guard case .success(let spec)? = script?.call("locate", ["(()=>{\(pick)return v?(v.paused?'S':'P'):''})()"]),
              case let p = spec.split(separator: "|"), p.count == 2 else { target = nil; return false }
        target = (String(p[0]), String(p[1]))
        return true
    }

    private static func inTab(_ js: String) -> String? {
        guard let t = target, case .success(let r)? = script?.call("runin", [t.tab, t.win, js]) else { return nil }
        return r
    }

    static func state() -> State? {
        guard let r = inTab("(()=>{\(pick)return v?[v.paused?1:0,v.currentTime,v.duration,v.playbackRate].join('|'):''})()"),
              case let p = r.split(separator: "|"), p.count == 4,
              let c = Double(p[1]), let d = Double(p[2]), let rt = Double(p[3]) else { return nil }
        return State(paused: p[0] == "1", current: c, duration: d, rate: rt)
    }
    static func seek(_ t: Double) { guard t.isFinite else { return }; _ = inTab("(()=>{\(pick)if(v)v.currentTime=\(t)})()") }
    static func setRate(_ r: Double) { guard r.isFinite, r > 0 else { return }; _ = inTab("(()=>{\(pick)if(v)v.playbackRate=\(r)})()") }
    static func toggle() { _ = inTab("(()=>{\(pick)if(v){v.paused?v.play():v.pause()}})()") }
}

/// 视频时间：1:02:03 或 12:03
func fmtVideo(_ s: Double) -> String {
    let t = Int(s.isFinite ? max(s, 0) : 0), h = t / 3600, m = t % 3600 / 60, x = t % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, x) : String(format: "%d:%02d", m, x)
}

/// fmtVideo 的反过来："1:02:05" / "12:03" → 秒；格式不对返回 nil
func parseVideoTime(_ s: Substring) -> Double? {
    let p = s.trimmingCharacters(in: .whitespaces).split(separator: ":").map { Int($0) }
    guard (2...3).contains(p.count), !p.contains(where: { $0 == nil || $0! < 0 }) else { return nil }
    return Double(p.reduce(0) { $0 * 60 + $1! })
}

/// 主界面视频那一行 "0:39 / 6:34" → (当前, 总长)
func parseVideoProgress(_ text: String) -> (current: Double, duration: Double)? {
    let parts = text.components(separatedBy: " / ")
    guard parts.count == 2, let c = parseVideoTime(Substring(parts[0])), let d = parseVideoTime(Substring(parts[1])), d > 0 else { return nil }
    return (min(c, d), d)
}
