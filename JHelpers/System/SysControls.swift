// 控制中心用的系统控制：全部直接调系统接口（不走 AppleScript、不模拟按键），几毫秒完成，也不需要额外授权
//   深色模式 / 夜览 / 锁屏 / 屏幕亮度 / 键盘背光 / 音量
import Foundation
import CoreAudio
import AudioToolbox
import CoreGraphics

private func sym<T>(_ lib: String, _ name: String, as _: T.Type) -> T? {
    guard let h = dlopen(lib, RTLD_LAZY), let p = dlsym(h, name) else { return nil }
    return unsafeBitCast(p, to: T.self)
}
private let msgSend = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "objc_msgSend")!   // RTLD_DEFAULT

enum Sys {
    // MARK: 深色模式（SkyLight）
    static let SKY = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    static var dark: Bool {
        get { sym(SKY, "SLSGetAppearanceThemeLegacy", as: (@convention(c) () -> Bool).self)?() ?? false }
        set { sym(SKY, "SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self)?(newValue) }
    }

    // MARK: 夜览（CoreBrightness 的 CBBlueLightClient）
    static let CB = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
    private static let blue: NSObject? = {
        _ = dlopen(CB, RTLD_LAZY)
        return (NSClassFromString("CBBlueLightClient") as? NSObject.Type)?.init()
    }()
    static var night: Bool {
        get {
            guard let c = blue else { return false }
            typealias F = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
            let buf = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 8); defer { buf.deallocate() }
            memset(buf, 0, 64)
            guard unsafeBitCast(msgSend, to: F.self)(c, NSSelectorFromString("getBlueLightStatus:"), buf) else { return false }
            return buf.load(fromByteOffset: 1, as: Bool.self)       // 结构体第 2 个字节 = enabled
        }
        set {
            guard let c = blue else { return }
            typealias F = @convention(c) (AnyObject, Selector, Bool) -> Bool
            _ = unsafeBitCast(msgSend, to: F.self)(c, NSSelectorFromString("setEnabled:"), newValue)
        }
    }

    // MARK: 锁屏（login.framework）
    static func lock() {
        _ = sym("/System/Library/PrivateFrameworks/login.framework/login", "SACLockScreenImmediate",
                as: (@convention(c) () -> Int32).self)?()
    }

    // MARK: 屏幕亮度（DisplayServices），0...1
    static let DS = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    static var brightness: Float {
        get {
            var v: Float = 0
            _ = sym(DS, "DisplayServicesGetBrightness", as: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)?(CGMainDisplayID(), &v)
            return v
        }
        set { _ = sym(DS, "DisplayServicesSetBrightness", as: (@convention(c) (UInt32, Float) -> Int32).self)?(CGMainDisplayID(), newValue) }
    }

    // MARK: 键盘背光（CoreBrightness 的 KeyboardBrightnessClient），0...1
    private static let kbd: NSObject? = {
        _ = dlopen(CB, RTLD_LAZY)
        return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
    }()
    private static var kbdID: UInt64 {
        guard let c = kbd else { return 1 }
        typealias F = @convention(c) (AnyObject, Selector) -> NSArray?
        return (unsafeBitCast(msgSend, to: F.self)(c, NSSelectorFromString("copyKeyboardBacklightIDs"))?.firstObject as? NSNumber)?.uint64Value ?? 1
    }
    static var keyboard: Float {
        get {
            guard let c = kbd else { return 0 }
            typealias F = @convention(c) (AnyObject, Selector, UInt64) -> Float
            return unsafeBitCast(msgSend, to: F.self)(c, NSSelectorFromString("brightnessForKeyboard:"), kbdID)
        }
        set {
            guard let c = kbd else { return }
            typealias F = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
            _ = unsafeBitCast(msgSend, to: F.self)(c, NSSelectorFromString("setBrightness:forKeyboard:"), newValue, kbdID)
        }
    }

    // MARK: 系统提示框（和按亮度键、音量键时屏幕中间弹出的一样；直接改数值系统不会自己弹）
    enum OSD: Int64 { case brightness = 1, volume = 3, muted = 4, keyboard = 25 }
    private static let osdManager: NSObject? = {
        _ = dlopen("/System/Library/PrivateFrameworks/OSD.framework/OSD", RTLD_LAZY)
        guard let cls = NSClassFromString("OSDManager") as? NSObject.Type else { return nil }
        return cls.perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue() as? NSObject
    }()
    static func showOSD(_ kind: OSD, _ value: Float) {
        guard let m = osdManager else { return }
        typealias F = @convention(c) (AnyObject, Selector, Int64, UInt32, UInt32, UInt32, UInt32, UInt32, Bool) -> Void
        let v = UInt32((min(max(value, 0), 1) * 100).rounded())
        unsafeBitCast(msgSend, to: F.self)(m, NSSelectorFromString("showImage:onDisplayID:priority:msecUntilFade:filledChiclets:totalChiclets:locked:"),
                                           kind.rawValue, CGMainDisplayID(), 0x1F4, 1000, v, 100, false)
    }

    // MARK: 音量（CoreAudio，默认输出设备），0...1；拖到 0 = 静音
    private static func outDevice() -> AudioDeviceID {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id)
        return id
    }
    private static var volAddr = AudioObjectPropertyAddress(mSelector: 0x766D7663 /* 'vmvc' 虚拟主音量 */,
                                                            mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    static var volume: Float {
        get {
            var v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
            AudioHardwareServiceGetPropertyData(outDevice(), &volAddr, 0, nil, &size, &v)
            return muted ? 0 : v
        }
        set {
            let dev = outDevice()
            var v = Float32(min(max(newValue, 0), 1))
            AudioHardwareServiceSetPropertyData(dev, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
            setMuted(v < 0.001)
        }
    }
    private static var muteAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                                             mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    static var muted: Bool {
        var m = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(outDevice(), &muteAddr, 0, nil, &size, &m)
        return m != 0
    }
    private static func setMuted(_ on: Bool) {
        var m = UInt32(on ? 1 : 0)
        AudioObjectSetPropertyData(outDevice(), &muteAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }
}
