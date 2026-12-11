// 主界面时间那一项
import Foundation

// MARK: - 主界面时间：单击在 HH:mm 和英文缩写的星期 + 日期（Thu, Dec 10, 2026）之间切换，记住当前显示的是哪个
let clockShowsDate = Flag(".clock-date")
func clockTitle() -> String { clockTitle(Date(), showDate: clockShowsDate.isOn) }

/// 纯计算：时间，或英文缩写的星期 + 日期（固定 en_US_POSIX，不受系统语言影响）
func clockTitle(_ d: Date, showDate: Bool, zone: TimeZone = .current) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone
    f.dateFormat = showDate ? "EEE, MMM d, yyyy" : "HH:mm"
    return f.string(from: d)
}
