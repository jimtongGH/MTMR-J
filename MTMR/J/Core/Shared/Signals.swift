// 进程之间的通知（DistributedNotificationCenter）。名字只在这里定义一次
import Foundation

enum Signal {
    static let dockApply = Notification.Name("local.mtmr.tbdock.apply")      // 常驻改了：Dock 马上重排
    static let mediaPoke = Notification.Name("local.mtmr.media.poke")        // 播放状态可能变了：mediad 马上重查
    static let mediaCmd = Notification.Name("local.mtmr.media.cmd")          // 主界面点按：object = toggle / next / prev
    static let timerAlert = Notification.Name("mtmr.timer.alert")            // 有计时器到点：已开着的提醒页接手
    static let timerAction = Notification.Name("mtmr.timer.action")          // 通知上点了按钮：转给提醒页处理
    static let openPage = Notification.Name("mtmr-j.page.open")            // 让 MTMR 打开一个页面：object = weather …
    static let batteryPopover = Notification.Name("com.smartbattery.togglePopover")
    // 系统发的
    static let screenLocked = Notification.Name("com.apple.screenIsLocked")
    static let screenUnlocked = Notification.Name("com.apple.screenIsUnlocked")
    static let musicPlayer = Notification.Name("com.apple.Music.playerInfo")
    static let spotifyPlayer = Notification.Name("com.spotify.client.PlaybackStateChanged")

    static func post(_ name: Notification.Name, object: String? = nil, userInfo: [AnyHashable: Any]? = nil) {
        DistributedNotificationCenter.default().postNotificationName(name, object: object, userInfo: userInfo, deliverImmediately: true)
    }
    /// 观察（主线程回调）。返回的令牌一般跟进程同寿命，不用移除
    @discardableResult
    static func observe(_ name: Notification.Name, _ body: @escaping (Notification) -> Void) -> NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main, using: body)
    }
}
