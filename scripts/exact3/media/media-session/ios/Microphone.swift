import AVFoundation
import ExactAppModules
import ExactModules
import UIKit

@MainActor
final class Microphone {
    var id: String?
    var recorder: AVAudioRecorder?

    func close() {
        id = nil
        guard let recorder else { return }
        recorder.stop()
        self.recorder = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(.playback)
    }
}

extension MediaSessionModule {
    func startMediaRecorder(context: CallContext, args: LocalMediaSession_StartMediaRecorderArgs) async throws -> MediaRecorderInfo {
        guard args.stream == microphone.id, microphone.recorder == nil else {
            throw ModuleCallError.declaredRefusal(reason: "Microphone unavailable")
        }
        let directory = FileManager.default.temporaryDirectory.appending(path: "voice", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: args.stream + ".m4a")
        let session = AVAudioSession.sharedInstance()
        let recorder = try AVAudioRecorder(url: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 48000, AVEncoderBitRateKey: 96000,
        ])
        microphone.recorder = recorder
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            recorder.isMeteringEnabled = true
            guard recorder.record() else { throw ModuleCallError.declaredRefusal(reason: "Recording failed") }
            return MediaRecorderInfo(id: args.stream, duration: 0)
        } catch {
            microphone.close()
            throw error
        }
    }

    func mediaRecorderState(context: CallContext) -> AsyncStream<MediaRecorderInfo> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { stream in
            let task = Task { @MainActor [weak microphone] in
                defer { stream.finish() }
                while !Task.isCancelled, let recorder = microphone?.recorder, let id = microphone?.id {
                    stream.yield(MediaRecorderInfo(id: id, duration: recorder.currentTime * 1000))
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            stream.onTermination = { _ in task.cancel() }
        }
    }

    func stopMediaRecorder(context: CallContext, args: LocalMediaSession_StopMediaRecorderArgs) async throws -> RecordedMedia {
        guard args.recorder == microphone.id, let recorder = microphone.recorder else {
            throw ModuleCallError.declaredRefusal(reason: "Missing recording")
        }
        let duration = recorder.currentTime * 1000
        microphone.close()
        guard duration > 0, FileManager.default.fileExists(atPath: recorder.url.path) else {
            throw ModuleCallError.declaredRefusal(reason: "Empty recording")
        }
        return RecordedMedia(path: "app:/tmp/voice/" + recorder.url.lastPathComponent, duration: duration)
    }
}

// keep the original spacing, timing and decibel scale. only the elapsed time enters contract.
final class Waveform: LocalMediaSession_AudioWaveform {
    private let canvas = Levels()
    private let module: MediaSessionModule
    private var tick: ExactTicket?
    private var track = ""
    override var view: UIView { canvas }

    init(_ module: MediaSessionModule, _ events: ExactNativeEvents) {
        self.module = module
        super.init(events: events)
        canvas.isOpaque = false
        canvas.isUserInteractionEnabled = false
        var last = 0.0
        tick = module.context.frames { [weak self] frame in
            guard let self, frame.now - last >= 50, track == module.microphone.id,
                  let recorder = module.microphone.recorder else { return }
            last = frame.now
            recorder.updateMeters()
            canvas.append(CGFloat(recorder.averagePower(forChannel: 0)))
        }
    }

    override func update(_ props: Props) {
        if track != props.track { canvas.bars.removeAll() }
        track = props.track
        if let color = UInt32(props.tint.dropFirst(), radix: 16) {
            canvas.tintColor = UIColor(red: CGFloat(color >> 16) / 255, green: CGFloat((color >> 8) & 255) / 255,
                                       blue: CGFloat(color & 255) / 255, alpha: 1)
        }
    }

    override func destroy() { tick?.stop() }
}

private final class Levels: UIView {
    var bars: [CGFloat] = []

    func append(_ decibels: CGFloat) {
        bars.append(max(0, min(1, (decibels + 50) / 44)))
        let count = Int((bounds.width + 2) / 5)
        if bars.count > count { bars.removeFirst(bars.count - count) }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        tintColor.setFill()
        for (index, level) in bars.enumerated() {
            let x = bounds.width - CGFloat(bars.count - index) * 5 + 2
            let half = max(1, level * (bounds.height / 2 - 2))
            UIRectFill(CGRect(x: x, y: bounds.midY - half, width: 3, height: 2 * half))
        }
    }
}
