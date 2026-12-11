// MTMR-J: base for text widgets. A CustomButtonTouchBarItem, so preset actions, width, bordered and
// background keep working; adds the widget's own tap / long-press behaviour, change-only redraws and
// pausing while the Touch Bar is idle.
import AppKit

@MainActor class JButtonItem: CustomButtonTouchBarItem {
    private var activityToken: JToken?

    init(identifier: NSTouchBarItem.Identifier) {
        super.init(identifier: identifier, title: "")
        isBordered = false
        hidesEmptyOutput = true                       // nothing to show → zero width, no empty slot
        activityToken = JActivity.shared.observe { [weak self] active in self?.activityChanged(active) }
    }

    /// The widget's own tap / long press. They are defaults: MTMR adds the preset's actions right after the
    /// item is made, so ours go in on the next turn, and only for gestures the preset left free.
    func setDefaultGestures(tap: (() -> Void)? = nil, longTap: (() -> Void)? = nil) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for (trigger, body) in [(Action.Trigger.singleTap, tap), (.longTap, longTap)] {
                guard let body, !self.actions.contains(where: { $0.trigger == trigger }) else { continue }
                self.actions.append(ItemAction(trigger: trigger, body))
            }
        }
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Sets the title only when it changed (no needless redraws or preview updates).
    func show(_ title: NSAttributedString) {
        guard !title.isEqual(to: attributedTitle) else { return }
        attributedTitle = title
        hidesEmptyOutput = title.length == 0
    }

    /// Override to stop / restart timers. Called on the main thread.
    func activityChanged(_ active: Bool) {}
}
