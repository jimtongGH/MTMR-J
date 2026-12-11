// tbtest：回归测试。build.sh 每次编译都先跑它，不过就不安装新版本。
// 只测纯计算、边界条件、数据格式兼容和关键契约；只用临时目录，不碰真实数据
import Foundation

var failed = 0, passed = 0
func check(_ ok: @autoclosure () -> Bool, _ name: String, line: Int = #line) {
    if ok() { passed += 1 } else { failed += 1; print("✗ \(name)（第 \(line) 行）") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ name: String, line: Int = #line) {
    if a == b { passed += 1 } else { failed += 1; print("✗ \(name)：得到 \(a)，应为 \(b)（第 \(line) 行）") }
}
let tmp = NSTemporaryDirectory() + "tbtest-\(getpid())"
try? FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(atPath: tmp) }
Store.log = Log(path: tmp + "/test.log", tag: "test")      // 日志也写临时目录

// MARK: 时长输入解析
eq(parseDuration("90"), 90, "90")
eq(parseDuration("1:30"), 90, "1:30")
eq(parseDuration("1h30"), 90, "1h30")
eq(parseDuration("1.5h"), 90, "1.5h")
eq(parseDuration("25分钟"), 25, "中文单位")
eq(parseDuration("0"), nil, "0 不行")
eq(parseDuration("601"), nil, "超过上限")
eq(parseDuration("abc"), nil, "乱输")
eq(parseDuration(""), nil, "空")

// MARK: 格式
eq(fmtLeft(59.2), "01:00", "不足一秒向上取")
eq(fmtLeft(3600), "1:00:00", "一小时")
eq(fmtLeft(-3), "00:00", "负数当 0")
eq(fmtOver(-5), "−00:05", "超时")
eq(fmtPreset(90), "1h30m", "预设 90")
eq(fmtVideo(.nan), "0:00", "视频时间 NaN")
eq(fmtVideo(3725), "1:02:05", "视频时间带小时")
eq(tabDigits("1:0").unicodeScalars.map(\.value), [0x1D7E3, 0x3A, 0x1D7E2], "等宽数字")

// MARK: 计时器换算和主界面文字（时钟、进程存活都注入）
let T0 = 1_000_000.0
let es = [Entry(id: "a", mins: 10, extra: 0, end: T0 + 65, pid: 1),
          Entry(id: "dead", mins: 5, extra: 0, end: T0 + 10, pid: 2),
          Entry(id: "p", mins: 20, extra: nil, end: 0, pid: nil, paused: true, left: 30),
          Entry(id: "f", mins: 1, extra: 0, end: T0 - 7, pid: nil, fired: true)]
let infos = timerInfos(es, now: T0, isAlive: { $0 == 1 })
eq(infos.map(\.id), ["a", "p", "f"], "等待进程不在的去掉，暂停 / 超时的保留，顺序不变")
eq(infos.first?.left, 65, "剩余秒数")
eq(infos.last?.left, -7, "超时为负")
eq(statusLine([]), "", "没有计时器整项隐藏")
check(statusLine(infos).hasPrefix(ICON_RUN + " "), "第一个在走显示 ⏱")
check(statusLine(infos).contains("+" + tabDigits("2")), "其余显示 +N")
check(statusLine(infos).contains(RED), "藏着超时的，+N 变红")
check(statusLine([infos[1]]).hasPrefix(ICON_PAUSE), "暂停显示 ⏸")

// MARK: 数据契约：逐条校验，坏的只丢那一条；整份坏了隔离、不覆盖
check(Entry(id: "x", mins: .nan, end: 0).validated() == nil, "时长 NaN 丢掉")
check(Entry(id: "", mins: 5, end: 0).validated() == nil, "空 id 丢掉")
eq(Entry(id: "x", mins: 99999, end: 0).validated()?.mins, Double(maxMinutes), "时长超上限压到上限")
let list = tmp + "/timers.json"
try! #"[{"id":"ok","mins":5,"end":1},{"id":"bad"},{"id":"neg","mins":-1,"end":1},{"id":"ok2","mins":3,"end":2,"left":-4}]"#
    .write(toFile: list, atomically: true, encoding: .utf8)
let got = Store.readList(list, of: Entry.self)
eq(got?.map(\.id), ["ok", "ok2"], "缺字段、负时长的丢掉，好的保留")
eq(got?.last?.left, 1, "负的剩余时间修正")
let broken = tmp + "/broken.json"
try! "{not json".write(toFile: broken, atomically: true, encoding: .utf8)
check(Store.readJSON(broken, as: [Entry].self) == nil, "整份坏了返回 nil")
check(!FileManager.default.fileExists(atPath: broken), "坏文件被挪走（不会被默认值覆盖）")
check(((try? FileManager.default.contentsOfDirectory(atPath: tmp)) ?? []).contains { $0.hasPrefix("broken.json.corrupt-") }, "坏文件留证")
check(Store.readJSON(tmp + "/missing.json", as: [Int].self) == nil, "文件不在返回 nil")
var st = Stat(); st.hours = [1, 2]
eq(st.validated()?.hours.count, 24, "使用记录 hours 不是 24 个就重置（防越界崩溃）")
check(Stat(time: -1).validated() == nil, "负时长的使用记录丢掉")

// MARK: 正在播放的缓存格式
let n = Media.Now("music\tP\tSong – Artist")
eq(n?.source, "music", "来源"); eq(n?.playing, true, "在放"); eq(n?.text, "Song – Artist", "文字")
eq(n?.raw, "music\tP\tSong – Artist", "原样写回")
check(Media.Now("garbage") == nil && Media.Now("video\tS\t") == nil && Media.Now(nil) == nil, "坏数据当成没有")
check(Media.playGlyph(n).hasSuffix("\u{2006}"), "⏸ 补宽度")
eq(Media.playGlyph(nil), "", "没东西不显示")

// MARK: 电量文字
let sb = "⚡︎69%\u{2009}\u{1B}[90m0:07\u{1B}[0m"
eq(batteryTitle(raw: sb, showTime: false), "⚡︎69%", "电量")
eq(batteryTitle(raw: sb, showTime: true), "充满 0:07", "充电时预计充满")
eq(batteryTitle(raw: "80% 3:10", showTime: true), "剩余 3:10", "不充电预计剩余")
eq(batteryTitle(raw: "80%", showTime: true), "80%", "没有时间部分就只显示电量")
eq(batteryTitle(raw: "", showTime: true), "", "空")

// MARK: 时间
let d = Date(timeIntervalSince1970: 1_796_000_000)   // 2026-11-30 00:53:20 UTC
eq(clockTitle(d, showDate: false, zone: TimeZone(identifier: "UTC")!), "00:53", "时间")
eq(clockTitle(d, showDate: true, zone: TimeZone(identifier: "UTC")!), "Nov 30, 2026", "英文缩写日期")

// MARK: Dock 排序（防抖）
let sc: [String: Double] = ["a": 1, "b": 1.1, "c": 3, "new": 2, "zero": 0]
eq(rankOrder(["a", "b"], previous: ["a", "b"]) { sc[$0] ?? 0 }, ["a", "b"], "只高一点不换位置")
eq(rankOrder(["a", "c"], previous: ["a", "c"]) { sc[$0] ?? 0 }, ["c", "a"], "明显更热才往前")
eq(rankOrder(["a", "b", "new", "zero"], previous: ["a", "b"]) { sc[$0] ?? 0 }, ["new", "a", "b", "zero"], "新 App 按热度插入，没数据的放最后")
eq(rankOrder([], previous: ["a"]) { sc[$0] ?? 0 }, [], "都退出了")

// MARK: 开关和文件锁
let f = Flag(path: tmp + "/flag")
check(!f.isOn, "默认关"); f.isOn = true; f.isOn = true; check(f.isOn, "开（重复设置幂等）")
f.toggle(); check(!f.isOn, "切换")
let lockPath = tmp + "/x.lock"
check(!FileLock.isHeld(lockPath), "没人拿锁")
let held = FileLock.hold(lockPath)
check(held != nil && FileLock.isHeld(lockPath), "拿住后别人看到在用")
check(FileLock.hold(lockPath) == nil, "单实例：第二个拿不到")
if let held { close(held) }
check(!FileLock.isHeld(lockPath), "放掉后空闲")

// MARK: Dock 一排的组成（后台和原生 Dock 部件共用）
let fakeURL = URL(fileURLWithPath: "/Applications/X.app")
let runA = DockApp(bundle: "a", url: fakeURL), runB = DockApp(bundle: "b", url: fakeURL), runC = DockApp(bundle: "c", url: fakeURL)
eq(dockRow(pins: [], running: [runA, runB, runC], smart: ["c", "a", "b"]).map(\.bundle), ["c", "a", "b"], "按排序")
eq(dockRow(pins: ["b"], running: [runA, runB, runC], smart: ["c", "a"]).map(\.bundle), ["b", "c", "a"], "常驻在前")
eq(dockRow(pins: [], running: [runA, runB, runC], smart: ["b"]).map(\.bundle), ["b", "a", "c"], "还没排的新 App 在后面，保持启动先后")
check(dockRow(pins: ["b"], running: [runA, runB], smart: ["a"]).first?.dim == false, "在运行的常驻不变暗")
eq(dockRow(pins: ["no.such.app.zz"], running: [runA], smart: ["a"]).map(\.bundle), ["a"], "卸载了的常驻跳过")
eq(statusParts([]), [], "没有计时器整项隐藏")

// MARK: 日志有界
let lg = Log(path: tmp + "/big.log", tag: "t")
for i in 0..<2000 { lg("第 \(i) 行，填充填充填充填充填充填充填充填充填充") }
check((Store.age(lg.path) != nil) && ((try? FileManager.default.attributesOfItem(atPath: lg.path)[.size] as? Int) ?? 0) <= 140_000, "日志不超过上限")
check(lg.tail(1).first?.contains("第 1999 行") == true, "保留最新的")

print(failed == 0 ? "✓ 全部 \(passed) 项通过" : "✗ \(failed) 项失败，\(passed) 项通过")
exit(failed == 0 ? 0 : 1)
