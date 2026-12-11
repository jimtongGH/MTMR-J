// 智能 Dock 用到的路径和常量
import Foundation

let DOCK_DIR = DIR + "/dock"
let ICON_DIR = DOCK_DIR + "/icons"
let USAGE_FILE = DOCK_DIR + "/usage.json"
let ORDER_FILE = DOCK_DIR + "/order.json"
let ITEMS_BACKUP = DIR + "/items.backup.json"   // 每次改 MTMR 配置都在这里留一份，MTMR 重装 / 更新后可以拿回来

/// 图标尺寸（点）和每个按钮的宽度（点）。Touch Bar 高 30 点；按钮宽就是手指能点的范围
let ICON_PT = 40, SLOT_W = 34

let ignoredBundles: Set<String> = ["local.mtmr.timerbar", "com.toxblh.mtmr"]

