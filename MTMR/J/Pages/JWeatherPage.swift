// MTMR-J: the weather page (tap the weather): the next 24 hours, 10 days (both swipe sideways),
// then the current feels-like temperature and the next sunset or sunrise. Built from the snapshot the
// weather widget keeps; it never goes online itself.
import AppKit

@MainActor final class JWeatherPage: JPage {
    let parts: [NSView]
    let idleAfter: TimeInterval = 15

    init(_ w: Weather.Snapshot, now: Date = Date()) {
        var parts: [NSView] = []
        parts.append(scrollRow(w.hours.map { ForecastCell(top: Weather.hourLabel($0.time, tzOffset: w.tzOffset),
                                                          icon: $0.icon, text: Weather.degrees($0.temp)) }, maxWidth: 400))
        parts.append(scrollRow(w.days.map { ForecastCell(top: Weather.dayLabel($0.date, tzOffset: w.tzOffset), icon: $0.icon,
                                                         text: Weather.degrees($0.high) + " " + Weather.degrees($0.low),
                                                         dimFrom: Weather.degrees($0.high).count + 1) }, maxWidth: 360))
        if let f = w.feels {
            parts.append(ForecastCell(top: Weather.label("feels"), icon: "thermometer.medium", text: Weather.degrees(f)))
        }
        if let e = Weather.nextSunEvent(w.days, now: now) {
            parts.append(ForecastCell(top: Weather.label(e.sunset ? "sunset" : "sunrise"), icon: e.sunset ? "sunset.fill" : "sunrise.fill",
                                      text: Weather.clockLabel(e.time, tzOffset: w.tzOffset)))
        }
        self.parts = parts
    }
}
