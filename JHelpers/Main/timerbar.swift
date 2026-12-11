// TimerBar.app：Touch Bar 页面（计时器、提醒、控制中心、视频进度条、常驻管理）和 mediad 后台的入口，这里只做命令分发。
// 打包成 .app 是因为系统通知要求正式 App。页面实现在 src/UI/，各模块在 src/ 下对应目录
import Cocoa
import UserNotifications

// 没有参数（或系统加的 -psn_ 参数）= 用户点了通知、系统把 App 唤起来
let cmd = CommandLine.arguments.count > 1 && !CommandLine.arguments[1].hasPrefix("-psn") ? CommandLine.arguments[1] : "idle"
switch cmd {
case "tap":
    let ts = readTimers()
    if ts.isEmpty { runUI(.menu) }        // 没有计时器：主界面显示的是 ⏱，点开常用时长
    if ts.count == 1 {
        if ts[0].fired { runUI(.alert, alertID: ts[0].id, ring: false) } else { toggleAll() }
    } else if ts.count > 1 { runUI(.manage) }
case "hold":                              // 长按：有计时器进管理页（新增、暂停、删除都在这里），没有就打开常用时长
    runUI(readTimers().isEmpty ? .menu : .manage)
case "haptic-test":   // 调试用：震三下，看看能不能直接驱动触控板
    print(Haptic.shared.available ? "actuator ok" : "actuator unavailable")
    for s: Int32 in [2, 4, 6] { Haptic.shared.tap(s); usleep(400_000) }
case "alert":
    guard CommandLine.arguments.count > 2 else { exit(1) }
    let id = CommandLine.arguments[2]
    // 已经有提醒页开着：把这个计时器交给它排队
    if let pid = alertPagePID(), pid != getpid() {
        Signal.post(Signal.timerAlert, object: id)
        exit(0)
    }
    runUI(.alert, alertID: id)
case "show-alert":   // 打开某个超时计时器的提醒页，不再响铃（点主界面红色的倒计时）
    guard CommandLine.arguments.count > 2 else { exit(1) }
    let id = CommandLine.arguments[2]
    if let pid = alertPagePID(), pid != getpid() { Signal.post(Signal.timerAlert, object: id); exit(0) }
    runUI(.alert, alertID: id, ring: false)
case "pick":
    runUI(.ruler)
case "scrub":     // Safari 视频整条进度条（主界面点歌名那一项打开）
    if SafariVideo.locate() { runUI(.scrub) }
case "vtoggle":   // Safari 视频 播放 / 暂停（长按歌名那一项）
    if SafariVideo.locate() { SafariVideo.toggle() }
case "mediad":    // 主界面"正在播放"的数据后台，由 tbcore 拉起，见 src/Media/MediaDaemon.swift
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let d = MediaDaemon(); d.start()
    withExtendedLifetime(d) { app.run() }
case "pins":      // 常驻 App 管理（长按已常驻的 Dock 图标）
    if Pins.read().isEmpty { exit(0) }
    runUI(.pins)
case "control":   // Touch Bar 控制中心
    runUI(.control)
case "manage":   // 计时器页面：没有计时器时显示常用时长和刻度尺，用来开新计时器（长按时间进来）
    runUI(.manage)
case "menu":
    runUI(.menu)
case "idle":
    runUI(.idle)
case "notify-status":   // 调试用：看通知权限
    let sem = DispatchSemaphore(value: 0)
    UNUserNotificationCenter.current().getNotificationSettings { st in
        print("auth", st.authorizationStatus.rawValue, "alert", st.alertSetting.rawValue, "style", st.alertStyle.rawValue); sem.signal() }
    _ = sem.wait(timeout: .now() + 3)
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { ok, err in print("request", ok, String(describing: err)); sem.signal() }
    _ = sem.wait(timeout: .now() + 10)
    UNUserNotificationCenter.current().getDeliveredNotifications { ns in
        for n in ns { print("delivered", n.request.identifier, n.request.content.title) }; sem.signal() }
    _ = sem.wait(timeout: .now() + 3)
case "status":   // 兼容：MTMR 还没重新加载配置时也只输出文字，绝不打开页面
    print(statusLine())
case "battery":
    toggleBatteryPopover()
default:
    exit(1)      // 不认识的命令什么都不做（之前默认打开页面，导致每秒弹一次）
}
