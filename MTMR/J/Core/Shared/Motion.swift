// The one place for motion: every widget and page animates through here, so the whole bar feels the same
// and one number changes it all. Core Animation only (no frame timers). With the system's
// "Reduce motion" setting on, changes simply happen without animation.
import AppKit
import QuartzCore

enum Motion {
    // MARK: tuning
    static let appear: TimeInterval = 0.26       // something arrives / opens
    static let disappear: TimeInterval = 0.18    // something leaves / closes (a bit quicker: never in the way)
    static let spread: TimeInterval = 0.14       // unfold: extra delay for the item farthest from the origin
    static let travel: CGFloat = 14              // unfold: how far an item slides in from the origin side
    static let soft = CAMediaTimingFunction(controlPoints: 0.22, 0.9, 0.3, 1)    // fast start, gentle stop
    static let away = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.9, 0.6)     // gentle start, quick end

    /// Follows the system's "Reduce motion". `defaults write <app> JMotionTest -bool YES` plays the motion anyway,
    /// for checking it on a Mac that reduces motion (testing only; delete the key afterwards).
    static var reduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !UserDefaults.standard.bool(forKey: "JMotionTest")
    }

    // MARK: size changes on the bar
    /// Change a widget's width; its neighbours slide along. Growing uses `appear`, shrinking `disappear`.
    @MainActor static func resize(_ c: NSLayoutConstraint, to width: CGFloat, in view: NSView) {
        guard c.constant != width else { return }
        let root = view.window?.contentView
        guard !reduced, let root, view.window != nil else { c.constant = width; return }
        let growing = width > c.constant
        root.layoutSubtreeIfNeeded()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = growing ? appear : disappear
            ctx.timingFunction = growing ? soft : away
            ctx.allowsImplicitAnimation = true
            c.animator().constant = width
            root.layoutSubtreeIfNeeded()
        }
    }

    /// Fade content in (a new song, a widget appearing) or out.
    @MainActor static func fade(_ v: NSView, in show: Bool, completion: (() -> Void)? = nil) {
        guard !reduced else { v.alphaValue = show ? 1 : 0; completion?(); return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = show ? appear : disappear
            ctx.timingFunction = show ? soft : away
            v.animator().alphaValue = show ? 1 : 0
        }, completionHandler: completion)
    }

    /// Content changes in place (switching timers): the new content slides in from that side.
    @MainActor static func slide(_ v: NSView, forward: Bool) {
        guard !reduced else { return }
        v.wantsLayer = true
        let t = CATransition()
        t.type = .push
        t.subtype = forward ? .fromRight : .fromLeft
        t.duration = appear
        t.timingFunction = soft
        v.layer?.add(t, forKey: "motion.slide")
    }

    // MARK: pages
    /// Unfold a page from where it was opened: each part slides out from the origin's side and fades in,
    /// the nearest first. `originX` is in window coordinates (from the right edge: leftwards; middle: both ways).
    @MainActor static func unfold(_ views: [NSView], from originX: CGFloat) {
        guard !reduced else { return }
        let width = max(views.first?.window?.frame.width ?? 1085, 1)
        for v in views {
            guard let layer = layer(of: v) else { continue }
            let mid = v.convert(NSPoint(x: v.bounds.midX, y: 0), to: nil).x
            let side: CGFloat = mid < originX ? -1 : 1                 // which way from the origin
            let delay = spread * Double(abs(mid - originX) / width)
            let move = CABasicAnimation(keyPath: "transform.translation.x")
            move.fromValue = -side * travel
            move.toValue = 0
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            let g = CAAnimationGroup()
            g.animations = [move, fade]
            g.duration = appear
            g.beginTime = CACurrentMediaTime() + delay
            g.timingFunction = soft
            g.fillMode = .backwards                                     // hidden until its turn
            layer.add(g, forKey: "motion.unfold")
        }
    }

    /// The reverse, all at once and quicker: parts slide back towards the origin and fade; then `done`.
    @MainActor static func fold(_ views: [NSView], to originX: CGFloat, done: @escaping () -> Void) {
        guard !reduced, !views.isEmpty else { done(); return }
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        for v in views {
            guard let layer = layer(of: v) else { continue }
            let mid = v.convert(NSPoint(x: v.bounds.midX, y: 0), to: nil).x
            let side: CGFloat = mid < originX ? -1 : 1
            let move = CABasicAnimation(keyPath: "transform.translation.x")
            move.toValue = -side * travel
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.toValue = 0
            let g = CAAnimationGroup()
            g.animations = [move, fade]
            g.duration = disappear
            g.timingFunction = away
            g.fillMode = .forwards
            g.isRemovedOnCompletion = false
            layer.add(g, forKey: "motion.fold")
        }
        CATransaction.commit()
    }

    @MainActor private static func layer(of v: NSView) -> CALayer? {
        v.wantsLayer = true
        return v.layer
    }
}
