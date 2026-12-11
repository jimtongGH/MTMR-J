// 计时器的时长格式化和手动输入解析（纯函数）
import Foundation

// MARK: - 格式
func fmtPreset(_ m: Int) -> String {
    if m < 60 { return "\(m)m" }
    let h = m / 60, r = m % 60
    return r == 0 ? "\(h)h" : "\(h)h\(r)m"
}
func fmtMins(_ m: Double) -> String { m == m.rounded() ? fmtPreset(Int(m)) : String(format: "%.1fm", m) }
func fmtClock(_ m: Int) -> String { m >= 60 ? String(format: "%d:%02d:00", m / 60, m % 60) : String(format: "%d:00", m) }
func fmtLeft(_ secs: Double) -> String {
    let s = max(0, Int(secs.rounded(.up)))
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
}
func fmtOver(_ secs: Double) -> String { "−" + fmtLeft(-secs) }

/// 手动输入：接受 90、90m、1:30、1h30、1h30m、1.5h
func parseDuration(_ raw: String) -> Int? {
    var t = raw.trimmingCharacters(in: .whitespaces).lowercased()
    for q in ["'", "′", "’", "分钟", "分", "min", "m"] { t = t.replacingOccurrences(of: q, with: "") }
    t = t.replacingOccurrences(of: "小时", with: "h").replacingOccurrences(of: "时", with: "h")
    var mins: Int?
    if t.contains(":") {
        let p = t.split(separator: ":", omittingEmptySubsequences: false)
        if p.count == 2, let h = Int(p[0]), let m = Int(p[1]) { mins = h * 60 + m }
    } else if let r = t.range(of: "h") {
        let hs = String(t[..<r.lowerBound]), ms = String(t[r.upperBound...])
        if let h = Double(hs), let m = ms.isEmpty ? 0 : Int(ms) { mins = Int((h * 60).rounded()) + m }
    } else if let v = Double(t) {
        mins = Int(v.rounded())
    }
    guard let m = mins, m >= minMinutes, m <= maxMinutes else { return nil }
    return m
}
