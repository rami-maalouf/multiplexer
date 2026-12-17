import AVFoundation
import ExactAppModules
import UIKit

// the chat mounts a single player. its source and seek revisions are independent
// of elapsed time, so dragging a waveform or updating the clock cannot rewind it.
final class VoicePlayback: LocalMediaSession_VoicePlayback {
    private let anchor = UIView()
    override var view: UIView { anchor }
    private let player = AVPlayer()
    private var prior: Props?
    private var progress: Any?
    private var status: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private var interrupted = false
    private var seeking = false

    override func update(_ props: Props) {
        let newSource = prior?.file != props.file || prior?.voiceID != props.voiceID
        let seek = newSource || prior?.seekSerial != props.seekSerial
        let rateChanged = newSource || prior?.speed != props.speed || prior?.silenced != props.silenced
        if newSource { clear() }
        prior = props
        if newSource {
            guard let url = VoiceFileLocation.resolve(props.file) else {
                // avoid emitting during the host's mounting transaction.
                Task { @MainActor [weak self] in
                    if self?.prior?.file == props.file && self?.prior?.voiceID == props.voiceID { self?.finish() }
                }
                return
            }
            let item = AVPlayerItem(url: url)
            item.audioTimePitchAlgorithm = .timeDomain
            player.replaceCurrentItem(with: item)
            observe(item)
        }
        if seek && (!newSource || props.offsetSeconds > 0) {
            seeking = true
            let time = CMTime(seconds: max(0, props.offsetSeconds), preferredTimescale: 600)
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.prior?.voiceID == props.voiceID,
                          self.prior?.seekSerial == props.seekSerial else { return }
                    self.seeking = false
                }
            }
        }
        if rateChanged {
            if props.silenced { pause() }
            else { play(speed: props.speed) }
        }
    }

    private func play(speed: Double) {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback)
            try session.setActive(true)
            player.playImmediately(atRate: Float(min(2, max(1, speed))))
        } catch {
            let item = player.currentItem
            Task { @MainActor [weak self] in
                if self?.player.currentItem === item { self?.finish() }
            }
        }
    }

    private func pause() {
        player.pause()
        let session = AVAudioSession.sharedInstance()
        // the composer can transition directly to recording on the same audio session.
        if player.currentItem != nil && session.category == .playback && !interrupted {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func observe(_ item: AVPlayerItem) {
        let center = NotificationCenter.default
        for name in [AVPlayerItem.didPlayToEndTimeNotification, AVPlayerItem.failedToPlayToEndTimeNotification] {
            observers.append(center.addObserver(forName: name, object: item, queue: .main) { [weak self] note in
                guard let finished = note.object as? AVPlayerItem else { return }
                MainActor.assumeIsolated {
                    if let self, self.player.currentItem === finished { self.finish() }
                }
            })
        }
        status = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            if item.status == .failed {
                Task { @MainActor in
                    if let self, self.player.currentItem === item { self.finish() }
                }
            }
        }
        progress = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] t in
            MainActor.assumeIsolated {
                guard let self, self.player.currentItem === item, !self.seeking, t.seconds.isFinite else { return }
                try? self.emitTicked(t.seconds)
            }
        }
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            MainActor.assumeIsolated {
                guard let self else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    self.interrupted = self.prior?.silenced == false
                    self.player.pause()
                    try? self.emitInterrupted()
                } else if self.interrupted {
                    self.interrupted = false
                    if AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                        try? self.emitResumed()
                    }
                }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            guard note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated {
                self?.interrupted = false
                self?.player.pause()
                try? self?.emitInterrupted()
            }
        })
    }

    private func finish() {
        guard prior != nil else { return }
        clear()
        try? emitCompleted()
    }

    private func clear() {
        prior = nil
        interrupted = false
        seeking = false
        status?.invalidate()
        status = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        if let progress { player.removeTimeObserver(progress) }
        progress = nil
        pause()
        player.replaceCurrentItem(with: nil)
    }

    override func destroy() { clear() }
}
