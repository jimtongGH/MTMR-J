// 系统级 Touch Bar：盖在 MTMR 上面，关掉后 MTMR 自动回来（私有接口）
import Cocoa

func presentModal(_ tb: NSTouchBar) {
    let sel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
    if let m = class_getClassMethod(NSTouchBar.self, sel) {
        typealias Fn = @convention(c) (AnyObject, Selector, NSTouchBar, Int64, NSString?) -> Void
        unsafeBitCast(method_getImplementation(m), to: Fn.self)(NSTouchBar.self, sel, tb, 1, "com.mtmr.timerbar")
    }
}
func dismissModal(_ tb: NSTouchBar) {
    let sel = NSSelectorFromString("dismissSystemModalTouchBar:")
    if NSTouchBar.responds(to: sel) { NSTouchBar.perform(sel, with: tb) }
}
