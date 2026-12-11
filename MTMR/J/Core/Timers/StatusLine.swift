// 主界面倒计时那一项的文字（MTMR 每秒取一次）
import Foundation

// MARK: - 主界面文字（MTMR 每秒取一次）
// MTMR 只用系统比例字体画文字，普通数字宽度各不相同，会左右晃；特殊细空格也会被画成普通空格，没法靠补空格对齐。
// 所以数字换成 Unicode "数学无衬线数字"（U+1D7E2 起）：字形和苹果系统字体几乎一样，但 10 个数字宽度完全相同（7.62pt），
// 也不用补任何空格。负号、+ 号和这组数字的中心只差约 0.45pt。
let ICON_RUN = "⏱", ICON_PAUSE = "⏸\u{2006}"
let RED = "\u{1B}[31m", RESET = "\u{1B}[0m"     // MTMR 认 ANSI 颜色码

func tabDigits(_ s: String) -> String {
    var o = String.UnicodeScalarView()
    for u in s.unicodeScalars {
        o.append(u.value >= 0x30 && u.value <= 0x39 ? UnicodeScalar(0x1D7E2 + u.value - 0x30)! : u)
    }
    return String(o)
}

func slot(icon: String, time: String) -> String { icon + " " + tabDigits(time) }

func statusLine() -> String { statusLine(readTimers()) }

/// 纯计算：给定计时器，主界面显示什么
func statusLine(_ timers: [TimerInfo]) -> String {
    // 没有计时器：整项隐藏（开新计时器改成长按时间）
    if timers.isEmpty { return "" }
    // 只显示排第一的那个；其余的用 +N 表示，里面有超时的 +N 变红
    var parts = timers.prefix(1).map { t in
        t.fired ? RED + slot(icon: ICON_RUN, time: fmtOver(t.left)) + RESET
                : slot(icon: t.paused ? ICON_PAUSE : ICON_RUN, time: fmtLeft(t.left))
    }
    let hidden = timers.dropFirst(1)
    if !hidden.isEmpty {
        let more = "+" + tabDigits(String(hidden.count))
        parts.append(hidden.contains { $0.fired } ? RED + more + RESET : more)
    }
    return parts.joined(separator: " ")   // 倒计时和 +N 之间只留一个空格
}
