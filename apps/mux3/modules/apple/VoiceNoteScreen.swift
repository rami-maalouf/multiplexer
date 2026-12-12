import AVFoundation
import MatrixCore
import SwiftUI
import UniformTypeIdentifiers

struct VoiceNoteScreen: View {
    @ObservedObject var thread: Conversation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var recorder: AVAudioRecorder?
    @State private var start: Date?
    @State private var folder = AttachmentDraft.staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    @State private var note: VoiceNote?
    @State private var player: AVPlayer?
    @State private var picking = false
    @State private var busy = false
    @State private var problem: String?
    @State private var microphoneDenied = AVAudioApplication.shared.recordPermission == .denied
    @State private var keep = false
    @State private var visible = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: type.isAccessibilitySize ? 16 : 24) {
                    if !type.isAccessibilitySize {
                        Image(systemName: "waveform").font(.system(size: 54))
                            .foregroundStyle(recorder == nil ? Color.accentColor : .red)
                            .accessibilityHidden(true)
                    }
                    Text(thread.chat.destination).font(.title2.bold()).multilineTextAlignment(.center)
                    if let quote = thread.draft.quote {
                        Label(quote.text, systemImage: "arrowshape.turn.up.left").lineLimit(2).foregroundStyle(.secondary)
                    }
                    if let player, let note {
                        AudioControls(player: player, waveform: note.waveform)
                        Button("Send voice message", systemImage: "arrow.up.circle.fill") { send(note) }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                        Button("Start over") { reset() }
                    } else if let start {
                        Text(start, style: .timer).font(.title.monospacedDigit())
                        Button("Stop", systemImage: "stop.fill") { finish() }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(.red)
                    } else if !busy {
                        if microphoneDenied {
                            Text("Allow microphone access to record.").multilineTextAlignment(.center)
                            Button("Open Settings", systemImage: "gear") { openMuxSettings() }
                                .buttonStyle(.borderedProminent).controlSize(.large)
                        } else {
                            Button("Record", systemImage: "mic.fill") { record() }
                                .buttonStyle(.borderedProminent).controlSize(.large)
                        }
                        Button("Choose audio file", systemImage: "folder") { picking = true }
                        Text("Review the audio before you send it.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if busy || thread.sending { ProgressView() }
                    if let problem { Text(problem).foregroundStyle(.red).multilineTextAlignment(.center) }
                }
                .padding(.horizontal, 24).padding(.vertical, type.isAccessibilitySize ? 16 : 36).frame(maxWidth: .infinity)
                .disabled(busy || thread.sending)
            }
            .navigationTitle("Voice message").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(thread.sending || busy)
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
                guard case .success(let file) = result else { problem = "Couldn’t open the file."; return }
                prepare(file, scoped: true)
            }
        }
        .interactiveDismissDisabled(busy || thread.sending || recorder != nil)
        .onAppear { visible = true }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            microphoneDenied = AVAudioApplication.shared.recordPermission == .denied
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            if recorder != nil { finish() }
            player?.pause()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
            if recorder != nil { finish() }
        }
        .onDisappear {
            visible = false
            if !keep { reset() }
        }
    }

    private func record() {
        problem = nil
        busy = true
        Task {
            defer { busy = false }
            guard await AVAudioApplication.requestRecordPermission() else {
                microphoneDenied = true
                return
            }
            guard visible, UIApplication.shared.applicationState != .background else { return }
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                try audio.setActive(true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let recording = try AVAudioRecorder(url: folder.appending(path: "Recording.m4a"), settings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                ])
                guard recording.record() else { throw CocoaError(.fileWriteUnknown) }
                recorder = recording
                start = .now
            } catch {
                deactivate()
                problem = "Couldn’t start recording. Check the microphone and try again."
            }
        }
    }

    private func deactivate() {
        let audio = AVAudioSession.sharedInstance()
        try? audio.setActive(false, options: .notifyOthersOnDeactivation)
        try? audio.setCategory(.playback)
    }

    private func finish() {
        guard let recorder else { return }
        recorder.stop()
        self.recorder = nil
        start = nil
        deactivate()
        prepare(recorder.url, scoped: false)
    }

    private func prepare(_ file: URL, scoped: Bool) {
        problem = nil
        busy = true
        Task {
            defer { busy = false }
            let access = scoped && file.startAccessingSecurityScopedResource()
            defer { if access { file.stopAccessingSecurityScopedResource() } }
            do {
                let encoded = try await VoiceNote.prepare(recording: file, directory: folder)
                guard encoded.duration > 0 else { throw CocoaError(.fileReadCorruptFile) }
                note = encoded
                player = AVPlayer(url: encoded.file)
            } catch {
                reset()
                problem = "Couldn’t prepare the voice message. Try a longer recording or a different file."
            }
        }
    }

    private func reset() {
        player?.pause()
        player = nil
        note = nil
        if let recorder { recorder.stop(); deactivate() }
        recorder = nil
        start = nil
        try? FileManager.default.removeItem(at: folder)
    }

    private func send(_ note: VoiceNote) {
        guard !thread.sending, thread.editing == nil else { return }
        thread.sending = true
        player?.pause()
        Task {
            defer { thread.sending = false }
            do {
                if let account = thread.messenger.account {
                    _ = try await account.sendVoice(roomId: thread.room, note: note, replyTo: thread.draft.quote?.id)
                    thread.requestRefresh()
                } else if thread.messenger.isSample {
                    thread.appendSample(text: "", quote: thread.draft.quote, file: note.file, kind: .audio)
                    keep = true
                } else { throw CocoaError(.fileWriteUnknown) }
                thread.draft.quote = nil
                thread.messenger.drafts[thread.room] = thread.draft
                thread.persist()
                dismiss()
            } catch { problem = "Couldn’t send the recording. Try again." }
        }
    }
}

struct AudioControls: View {
    let player: AVPlayer
    let waveform: [Double]
    @State private var position = 0.0
    @State private var duration = 0.0
    @State private var playing = false
    @State private var seeking = false
    @AppStorage("voiceSpeed") private var speed = 1.0
    private let speeds = [0.75, 1.0, 1.25, 1.5, 2.0]
    @State private var failed = false

    var body: some View {
        VStack(spacing: 16) {
            if failed {
                Text("This audio can’t be played on this device.").foregroundStyle(.secondary)
            } else {
                if !waveform.isEmpty {
                    Canvas { context, size in
                        let step = size.width / CGFloat(waveform.count)
                        for (i, value) in waveform.enumerated() {
                            let height = max(3, size.height * min(value, 1))
                            let bar = CGRect(x: step * CGFloat(i), y: (size.height - height) / 2, width: step * 0.65, height: height)
                            let reached = Double(i) / Double(waveform.count) <= position / max(duration, 0.01)
                            context.fill(Path(roundedRect: bar, cornerRadius: 2), with: .color(reached ? .accentColor : .secondary))
                        }
                    }.frame(height: 56).accessibilityHidden(true)
                }
                Slider(value: $position, in: 0...max(0.01, duration)) { change in
                    seeking = change
                    if !change { player.seek(to: CMTime(seconds: position, preferredTimescale: 600)) }
                }
                .accessibilityLabel("Playback position")
                .accessibilityValue(time(position))
                HStack {
                    Text(time(position))
                    Spacer()
                    Button {
                        if playing { player.pause() }
                        else {
                            if duration > 0, position + 0.05 >= duration { player.seek(to: .zero) }
                            player.defaultRate = Float(speed)
                            player.play()
                        }
                        playing.toggle()
                    } label: {
                        Image(systemName: playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 48))
                    }
                    .accessibilityLabel(playing ? "Pause" : "Play")
                    Spacer()
                    Text(time(duration))
                }.monospacedDigit()
                Menu {
                    Picker("Playback speed", selection: $speed) {
                        ForEach(speeds, id: \.self) { value in
                            Text(value.formatted() + "×").tag(value)
                        }
                    }
                } label: {
                    Text(speed.formatted() + "×").font(.subheadline.weight(.semibold))
                        .frame(minWidth: 60, minHeight: 44)
                        .background(Color(uiColor: .secondarySystemFill), in: Capsule())
                }
                .accessibilityLabel("Playback speed")
                .accessibilityValue(speed.formatted() + " times")
                .onChange(of: speed) { _, rate in
                    player.defaultRate = Float(rate)
                    if playing { player.rate = Float(rate) }
                }
            }
        }
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            failed = player.currentItem?.status == .failed
            guard let length = player.currentItem?.duration.seconds, length.isFinite, length > 0 else { return }
            duration = length
            playing = player.timeControlStatus != .paused
            if !seeking { position = min(max(0, player.currentTime().seconds), length) }
        }
        .onDisappear { player.pause() }
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < Double(Int.max) else { return "0:00" }
        return String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
