// Weather, shared by the main-bar widget (fetches, writes the snapshot) and the weather page (only reads it).
// Data: Open-Meteo (free, no key): now, hour by hour, and 10 days in one request, like Apple Weather.
// Icons are stored as SF Symbol names. Everything here is pure except read/write.
import Foundation

/// The system's own language (the global setting, not one app's override: MTMR itself can be set to Chinese).
/// Month and weekday names follow it, like the system Dock.
func systemLocale() -> Locale {
    let first = (CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                        kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String])?.first
    return Locale(identifier: first ?? Locale.preferredLanguages.first ?? "en")
}

enum Weather {
    static let cachePath = DIR + "/.weather.json"

    struct Hour: Codable, Equatable { var time: Date; var temp: Double; var icon: String }
    struct Day: Codable, Equatable {
        var date: Date; var low: Double; var high: Double; var icon: String
        var sunrise: Date? = nil, sunset: Date? = nil        // optional: older snapshots have none
    }
    struct Snapshot: Codable, Equatable {
        var place: String
        var units: String          // "metric" / "imperial"
        var tzOffset: Int          // seconds from GMT at the place (hours and weekdays are shown in its time)
        var temp: Double
        var feels: Double? = nil      // optional: older snapshots have none
        var icon: String
        var hours: [Hour]
        var days: [Day]
    }

    static func read() -> Snapshot? { Store.readJSON(cachePath, as: Snapshot.self) }
    static func write(_ s: Snapshot) { if read() != s { Store.writeJSON(cachePath, s) } }   // unchanged: no disk write

    /// The request for one place
    static func url(lat: Double, lon: Double, units: String, days: Int = 10) -> URL? {
        URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)"
            + "&current=temperature_2m,apparent_temperature,weather_code,is_day&hourly=temperature_2m,weather_code,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset&timezone=auto&timeformat=unixtime"
            + "&forecast_days=\(days)" + (units == "imperial" ? "&temperature_unit=fahrenheit" : ""))
    }

    struct Reply { var tzOffset: Int; var temp: Double; var feels: Double?; var icon: String; var hours: [Hour]; var days: [Day] }

    /// The reply → now, the next `hourCount` hours (starting with the current one) and `dayCount` days.
    /// Hours with a missing value are skipped; a reply without the current weather is not accepted.
    static func parse(_ data: Data, now: Date, hourCount: Int = 24, dayCount: Int = 10) -> Reply? {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cur = j["current"] as? [String: Any],
              let t = (cur["temperature_2m"] as? NSNumber)?.doubleValue, t.isFinite,
              let code = (cur["weather_code"] as? NSNumber)?.intValue else { return nil }
        let tz = (j["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        func nums(_ o: [String: Any]?, _ k: String) -> [Double?] { (o?[k] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue } }
        let h = j["hourly"] as? [String: Any]
        let ht = nums(h, "time"), hv = nums(h, "temperature_2m"), hc = nums(h, "weather_code"), hd = nums(h, "is_day")
        var hours: [Hour] = []
        for i in ht.indices where i < hv.count && i < hc.count {
            guard let time = ht[i], time + 3600 > now.timeIntervalSince1970, let v = hv[i], v.isFinite, let c = hc[i] else { continue }
            hours.append(Hour(time: Date(timeIntervalSince1970: time), temp: v, icon: symbol(Int(c), day: (i < hd.count ? hd[i] : 1) != 0)))
            if hours.count == hourCount { break }
        }
        let d = j["daily"] as? [String: Any]
        let dt = nums(d, "time"), lo = nums(d, "temperature_2m_min"), hi = nums(d, "temperature_2m_max"), dc = nums(d, "weather_code")
        let up = nums(d, "sunrise"), down = nums(d, "sunset")
        func date(_ a: [Double?], _ i: Int) -> Date? { i < a.count ? a[i].map { Date(timeIntervalSince1970: $0) } : nil }
        var days: [Day] = []
        for i in dt.indices where i < lo.count && i < hi.count && i < dc.count {
            guard let time = dt[i], let l = lo[i], let u = hi[i], l.isFinite, u.isFinite, let c = dc[i] else { continue }
            days.append(Day(date: Date(timeIntervalSince1970: time), low: l, high: u, icon: symbol(Int(c), day: true),
                            sunrise: date(up, i), sunset: date(down, i)))
            if days.count == dayCount { break }
        }
        let feels = (cur["apparent_temperature"] as? NSNumber)?.doubleValue
        return Reply(tzOffset: tz, temp: t, feels: feels.flatMap { $0.isFinite ? $0 : nil }, icon: symbol(code, day: (cur["is_day"] as? NSNumber)?.intValue != 0), hours: hours, days: days)
    }

    /// WMO weather code (what Open-Meteo reports) → SF Symbol, with day / night variants
    static func symbol(_ code: Int, day: Bool) -> String {
        switch code {
        case 0:            return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2:         return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3:            return "cloud.fill"
        case 45, 48:       return "cloud.fog.fill"
        case 51...57:      return "cloud.drizzle.fill"
        case 61...67:      return "cloud.rain.fill"
        case 80...82:      return day ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99:      return "cloud.bolt.rain.fill"
        default:           return "cloud.fill"
        }
    }

    /// The next sunrise or sunset after `now`: while the sun is up, today's sunset; after it, the next sunrise.
    static func nextSunEvent(_ days: [Day], now: Date) -> (sunset: Bool, time: Date)? {
        days.flatMap { d in [d.sunrise.map { (false, $0) }, d.sunset.map { (true, $0) }].compactMap { $0 } }
            .filter { $0.1 > now }.min { $0.1 < $1.1 }
    }

    /// Short labels in the system language (Chinese or English)
    static func label(_ key: String) -> String {
        let zh = systemLocale().identifier.hasPrefix("zh")
        switch key {
        case "feels":   return zh ? "体感" : "Feels like"
        case "sunrise": return zh ? "日出" : "Sunrise"
        case "sunset":  return zh ? "日落" : "Sunset"
        default:        return key
        }
    }

    /// "3°" (rounded; "-0" shows as "0")
    static func degrees(_ t: Double) -> String { "\(Int(t.rounded()) == 0 ? 0 : Int(t.rounded()))°" }

    /// Time and weekday labels in the place's own time zone, in the system language.
    static func hourLabel(_ d: Date, tzOffset: Int) -> String { format(d, tzOffset, "j") }
    static func clockLabel(_ d: Date, tzOffset: Int) -> String { format(d, tzOffset, "jmm") }
    static func dayLabel(_ d: Date, tzOffset: Int) -> String { format(d, tzOffset, "EEE") }
    private static func format(_ d: Date, _ tz: Int, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = systemLocale()
        f.timeZone = TimeZone(secondsFromGMT: tz)
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }
}
