// 触控板震动（TimerBar 的页面用；MTMR 里的部件用 MTMR 自己的 HapticFeedback，见 J/Items/JFeel.swift）
import Cocoa
import IOKit

// MARK: - 触控板震动
/// 直接驱动触控板的震动马达（MTMR、HapticKey 也是这么做的），手指不放在触控板上也能感觉到。
/// 系统的 NSHapticFeedbackManager 只在手指放在触控板上时才会震。
final class Haptic {
    static let shared = Haptic()
    private typealias CreateFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    private typealias OpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias ActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32
    private var actuator: UnsafeMutableRawPointer?
    private var actuate: ActuateFn?

    private init() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let c = dlsym(h, "MTActuatorCreateFromDeviceID"), let o = dlsym(h, "MTActuatorOpen"),
              let a = dlsym(h, "MTActuatorActuate") else { return }
        actuate = unsafeBitCast(a, to: ActuateFn.self)
        // 找内建触控板的 Multitouch ID
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleMultitouchDevice"), &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }
        var dev = IOIteratorNext(iter)
        while dev != 0 {
            defer { IOObjectRelease(dev); dev = IOIteratorNext(iter) }
            guard let idRef = IORegistryEntryCreateCFProperty(dev, "Multitouch ID" as CFString, kCFAllocatorDefault, 0),
                  let id = (idRef.takeRetainedValue() as? NSNumber)?.uint64Value,
                  let act = unsafeBitCast(c, to: CreateFn.self)(id) else { continue }
            if unsafeBitCast(o, to: OpenFn.self)(act) == 0 { actuator = act; break }
        }
    }

    var available: Bool { actuator != nil }

    /// strength: 1（最轻）… 6（最重）
    func tap(_ strength: Int32 = 3) {
        if let act = actuator, let f = actuate { _ = f(act, strength, 0, 0, 0) }
        else { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    }
}
