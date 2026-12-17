import ExactAppModules
import UIKit

// this transparent view handles touch only. the shipping contract draws the
// waveform, playhead and remaining time in the conversation, replies and draft.
final class VoiceSeeker: LocalMediaSession_VoiceSeeker {
    private let surface = SeekSurface()
    override var view: UIView { surface }
    private var current: Props?
    private var dragID: String?

    override init(events: ExactNativeEvents) {
        super.init(events: events)
        surface.isAccessibilityElement = true
        surface.accessibilityTraits = .adjustable
        surface.accessibilityLabel = "Playback position"
        surface.adjust = { [weak self] amount in
            guard let self, let current else { return }
            commit(max(0, current.fraction) + amount)
        }
        surface.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        surface.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan)))
    }

    override func update(_ props: Props) {
        current = props
        surface.accessibilityValue = max(0, props.fraction).formatted(.percent.precision(.fractionLength(0)))
    }

    private func position(_ gesture: UIGestureRecognizer) -> Double {
        min(1, max(0, gesture.location(in: surface).x / max(1, surface.bounds.width)))
    }

    private func commit(_ value: Double) {
        guard let current else { return }
        try? emitLanded(VoicePosition(message: current.voiceID, seconds: current.seconds, fraction: min(1, max(0, value))))
    }

    @objc private func tap(_ gesture: UITapGestureRecognizer) { commit(position(gesture)) }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        guard let current else { return }
        if gesture.state == .began {
            dragID = current.voiceID
            UISelectionFeedbackGenerator().selectionChanged()
        }
        guard dragID == current.voiceID else { return }
        switch gesture.state {
        case .began, .changed:
            try? emitScrubbed(VoicePosition(message: current.voiceID, seconds: current.seconds, fraction: position(gesture)))
        case .ended:
            dragID = nil
            commit(position(gesture))
        case .cancelled, .failed:
            dragID = nil
            try? emitScrubbed(VoicePosition(message: current.voiceID, seconds: current.seconds, fraction: -1))
        default:
            break
        }
    }

    override func destroy() {
        current = nil
        surface.adjust = nil
        surface.gestureRecognizers = nil
    }
}

private final class SeekSurface: UIView {
    var adjust: ((Double) -> Void)?
    override func accessibilityIncrement() { adjust?(0.1) }
    override func accessibilityDecrement() { adjust?(-0.1) }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        let speed = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }
}
