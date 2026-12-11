// 主界面"正在播放"两项的数据：读 mediad 写的缓存，mediad 没在跑就拉起它
//   mediad 由 tbcore 拉起，是 MTMR 的子进程，控制 Safari / 音乐用 MTMR 已有的授权
//   （由 launchd 开机拉起的话授权记在 TimerBar 名下，而它每次重新编译签名都会变，授权就丢了）
import Foundation

enum Media {
    static let cache = DIR + "/.media-now"          // 来源<tab>P/S<tab>文字
    static let lock = DIR + "/.mediad.lock"        // mediad 拿着这把锁 = 正在运行（保证只有一个）

    /// 缓存里的一条：来源（video / music）、在放没有、显示的文字
    struct Now: Equatable {
        var source: String; var playing: Bool; var text: String
        /// 解析 "来源<tab>P/S<tab>文字"；坏数据返回 nil
        init?(_ raw: String?) {
            guard let raw else { return nil }
            let p = raw.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard p.count == 3, !p[2].isEmpty else { return nil }
            source = String(p[0]); playing = p[1] == "P"; text = String(p[2]).trimmingCharacters(in: .newlines)
        }
        var raw: String { source + "\t" + (playing ? "P" : "S") + "\t" + text }
    }

    /// 读缓存（顺手确认 mediad 在跑）
    static func now() -> Now? {
        ensureDaemon()
        return Now(try? String(contentsOfFile: cache, encoding: .utf8))
    }

    /// mediad 没在跑就拉起（两项同时发现也没关系：多拉起的那个拿不到锁，马上自己退出）
    static func ensureDaemon() {
        if !FileLock.isHeld(lock) { spawnDetached(Bin.ui, ["mediad"]) }
    }

    /// 点按：交给 mediad 用预编译的脚本执行。它没在跑就先拉起，等它就绪（最多 1.5 秒）
    static func command(_ cmd: String) {
        if !FileLock.isHeld(lock) {
            spawnDetached(Bin.ui, ["mediad"])
            var up = false
            for _ in 0..<15 { usleep(100_000); if FileLock.isHeld(lock) { up = true; break } }
            guard up else { return }
            usleep(300_000)        // 拿到锁后还要编译脚本、挂上监听
        }
        Signal.post(Signal.mediaCmd, object: cmd)
    }

    static func poke() { Signal.post(Signal.mediaPoke) }

    /// ⏯ 按钮文字。⏸ 比 ▶ 窄约 2.3 点，MTMR 的按钮宽度跟着文字变，来回切换会抖：
    /// ⏸ 后面补一个六分之一字宽的空格（约 2.26 点），两种状态一样宽
    static func playGlyph(_ n: Now?) -> String {
        guard let n else { return "" }
        return n.playing ? "\u{23F8}\u{FE0E}\u{2006}" : "\u{25B6}\u{FE0E}"
    }
}
