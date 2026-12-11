// 所有路径集中在这里：自定义的东西都在 MTMR/Extras，和 MTMR 自己的文件分开
import Foundation

let DIR = NSHomeDirectory() + "/Library/Application Support/MTMR/Extras"
let MTMR_ITEMS = NSHomeDirectory() + "/Library/Application Support/MTMR/items.json"

/// 可执行文件
enum Bin {
    static let core = DIR + "/tbcore"                                    // 命令行小工具（MTMR 每秒调用）
    static let ui = DIR + "/TimerBar.app/Contents/MacOS/TimerBar"      // Touch Bar 页面 + mediad
    static let dock = DIR + "/tbdock"                                    // 智能 Dock 后台
    static let smartBattery = "/Applications/Smart Battery.app/Contents/MacOS/sbtouchbar"
}
