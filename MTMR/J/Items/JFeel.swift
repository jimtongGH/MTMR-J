// MTMR-J: haptics for widgets that draw their own view (their taps don't go through MTMR's buttons).
// Uses MTMR's own HapticFeedback, so they feel like the other buttons and follow the menu's
// "Haptic Feedback" switch.
import Foundation

enum JFeel {
    /// A tap was recognised
    static func tap() { HapticFeedback.instance.tap(type: .click) }
    /// A long press fired (same as MTMR's long press)
    static func hold() { HapticFeedback.instance.tap(type: .strong) }
    /// One step of a ratchet (scrubber, speed)
    static func tick() { HapticFeedback.instance.tap(type: .weak) }
}
