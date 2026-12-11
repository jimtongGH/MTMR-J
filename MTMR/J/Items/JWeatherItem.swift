// MTMR-J widget "j.weather": weather icon + temperature on top, the place name below, in the language of
// the place itself (Göteborg in Sweden, 東京 in Japan), in the same two-line style as the song title.
// Data: Open-Meteo (no key needed; see Core/Status/Weather.swift) and Core Location.
// Updates every "interval" seconds (default 600) and when the Mac moves; nothing while the Touch Bar is idle.
// The place name is looked up only when the location changes. `tbcore open weather` opens the page too. Each update also fetches the forecast and saves
// one snapshot (Weather.write) for the weather page. Tap: the weather page. Long press: the Weather app.
// Settings: "units" ("metric" or "imperial", default metric), "interval", "maxWidth" (default 120).
import AppKit
import CoreLocation

@MainActor final class JWeatherItem: NSCustomTouchBarItem, CLLocationManagerDelegate {
    private let box = JTwoLineView()
    private var widthConstraint: NSLayoutConstraint!
    private let units: String, interval: TimeInterval, maxWidth: CGFloat
    private let manager = CLLocationManager()
    private var location: CLLocation?
    private var placedAt: CLLocation?               // where the place name was last looked up
    private var place = ""
    private var top = NSAttributedString()
    private var timer: Timer?
    private var activityToken: JToken?
    private var pageToken: NSObjectProtocol?
    private static let log = Log.named("weather")

    init(identifier: NSTouchBarItem.Identifier, config: JConfig) {
        units = config.string("units", "metric") == "imperial" ? "imperial" : "metric"
        interval = config.number("interval", 600, in: 120...7200)
        maxWidth = CGFloat(config.number("maxWidth", 120, in: 50...300))
        super.init(identifier: identifier)
        box.translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = box.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.isActive = true
        box.heightAnchor.constraint(equalToConstant: 30).isActive = true
        view = box
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.allowedTouchTypes = .direct
        hold.minimumPressDuration = 0.5
        box.addGestureRecognizer(hold)
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        box.addGestureRecognizer(tap)

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 1000
        pageToken = Signal.observe(Signal.openPage) { [weak self] n in
            MainActor.assumeIsolated { if n.object as? String == "weather" { self?.tapped() } }
        }
        activityToken = JActivity.shared.observe { [weak self] active in self?.activityChanged(active) }
        activityChanged(true)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        timer?.invalidate()
        if let pageToken { DistributedNotificationCenter.default().removeObserver(pageToken) }
    }

    @objc private func tapped() {
        JFeel.tap()
        guard let w = Weather.read() else { return }
        JPageHost.shared.open(JWeatherPage(w), from: box)
    }

    @objc private func held(_ g: NSPressGestureRecognizer) {
        guard g.state == .began, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.weather") else { return }
        JFeel.hold()
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func activityChanged(_ active: Bool) {
        timer?.invalidate(); timer = nil
        guard active else { manager.stopUpdatingLocation(); return }
        manager.startUpdatingLocation()
        fetch()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.fetch() } }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    nonisolated func locationManager(_: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let l = locs.last else { return }
        MainActor.assumeIsolated {
            let first = location == nil
            location = l
            if first { fetch() }
            if placedAt.map({ $0.distance(from: l) > 2000 }) ?? true { lookUpPlace(l) }
        }
    }

    nonisolated func locationManager(_: CLLocationManager, didFailWithError error: Error) {
        Log.named("weather")("location failed: \(error.localizedDescription)")
    }

    // MARK: weather

    private func fetch() {
        guard JActivity.shared.isActive, let l = location,
              let url = Weather.url(lat: l.coordinate.latitude, lon: l.coordinate.longitude, units: units) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            let reply = data.flatMap { Weather.parse($0, now: Date()) }
            DispatchQueue.main.async {
                guard let self else { return }
                guard let reply else {                     // keep the last good value
                    JWeatherItem.log("weather fetch failed: \(error?.localizedDescription ?? "unreadable reply")"); return
                }
                self.reply = reply
                self.top = JWeatherItem.title(icon: reply.icon, temp: reply.temp, units: self.units)
                self.render()
                self.save()
            }
        }.resume()
    }

    private var reply: Weather.Reply?

    /// One snapshot for the weather page (written only when something changed)
    private func save() {
        guard let r = reply else { return }
        Weather.write(Weather.Snapshot(place: place, units: units, tzOffset: r.tzOffset, temp: r.temp, feels: r.feels,
                                       icon: r.icon, hours: r.hours, days: r.days))
    }

    private static func title(icon: String, temp: Double, units: String) -> NSAttributedString {
        let s = NSMutableAttributedString()
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular).applying(.preferringMulticolor())
        if let img = NSImage(systemSymbolName: icon, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let a = NSTextAttachment(); a.image = img
            s.append(NSAttributedString(attachment: a))
            s.append(NSAttributedString(string: " "))
        }
        s.append(NSAttributedString(string: Weather.degrees(temp) + (units == "imperial" ? "F" : "C")))
        s.addAttributes([.font: JTwoLineView.topFont, .foregroundColor: NSColor.white], range: NSRange(location: 0, length: s.length))
        return s
    }

    // MARK: place name in the local language

    private func lookUpPlace(_ l: CLLocation) {
        placedAt = l
        // 1st: which country is this; 2nd: the name in that country's main language
        CLGeocoder().reverseGeocodeLocation(l) { [weak self] marks, _ in
            let cc = marks?.first?.isoCountryCode
            let local = cc.flatMap { JWeatherItem.localLocale(country: $0) }
            CLGeocoder().reverseGeocodeLocation(l, preferredLocale: local) { marks2, _ in
                let m = marks2?.first ?? marks?.first
                let name = m?.locality ?? m?.subAdministrativeArea ?? m?.administrativeArea ?? ""
                DispatchQueue.main.async {
                    guard let self, !name.isEmpty else { return }
                    self.place = name
                    self.render()
                    self.save()
                }
            }
        }
    }

    /// The main language of a country ("SE" → sv_SE), from the system's likely-language data (macOS 13+).
    nonisolated static func localLocale(country cc: String) -> Locale? {
        guard #available(macOS 13, *) else { return nil }
        return Locale(identifier: Locale.Language(identifier: "und-\(cc)").maximalIdentifier.replacingOccurrences(of: "-", with: "_"))
    }

    private func render() {
        guard top.length > 0 else { Motion.resize(widthConstraint, to: 0, in: box); return }
        box.set(top: top, bottom: place)
        box.layoutSubtreeIfNeeded()
        Motion.resize(widthConstraint, to: min(ceil(box.naturalWidth) + 2, maxWidth), in: box)
    }
}
