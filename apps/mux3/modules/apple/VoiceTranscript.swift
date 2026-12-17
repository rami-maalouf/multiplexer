import Speech
import SwiftUI

// never fall back to a network recognizer for a private message.
@MainActor
final class VoiceTranscript: ObservableObject {
    @Published var text = ""
    @Published var notice: String?
    @Published var working = false
    @Published private(set) var denied = false
    private var job: SFSpeechRecognitionTask?
    private var token: UUID?
    private let recognizer = SFSpeechRecognizer()

    func begin(_ file: URL) {
        guard !working else { return }
        guard let recognizer, recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            notice = "On-device speech recognition isn’t available for this language on this device."
            return
        }
        let id = UUID()
        token = id
        working = true
        notice = nil
        SFSpeechRecognizer.requestAuthorization { [weak self] permission in
            Task { @MainActor in
                guard let self, self.token == id else { return }
                guard permission == .authorized else {
                    self.denied = permission == .denied
                    self.notice = self.denied ? "Allow Speech Recognition in Settings to transcribe on this device."
                        : "Speech recognition is restricted on this iPhone."
                    self.cancel()
                    return
                }
                let request = SFSpeechURLRecognitionRequest(url: file)
                request.requiresOnDeviceRecognition = true
                request.shouldReportPartialResults = false
                self.job = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    let text = result?.bestTranscription.formattedString
                    let done = result?.isFinal == true
                    Task { @MainActor in
                        guard let self, self.token == id else { return }
                        if done, let text, !text.isEmpty {
                            self.text = text
                        } else if error != nil || done {
                            self.notice = "Couldn’t transcribe this audio on this device."
                        } else { return }
                        self.cancel()
                    }
                }
            }
        }
    }

    func refreshPermission() {
        if denied && SFSpeechRecognizer.authorizationStatus() != .denied {
            denied = false
            notice = nil
        }
    }

    func cancel() {
        token = nil
        job?.cancel()
        job = nil
        working = false
    }
}

struct TranscriptControls: View {
    let file: URL
    @StateObject private var transcript = VoiceTranscript()
    var body: some View {
        VStack(spacing: 10) {
            if transcript.working {
                ProgressView("Transcribing on this device…")
                Button("Cancel") { transcript.cancel() }
            } else if transcript.text.isEmpty {
                if transcript.denied {
                    Button("Open Settings") { openMuxSettings() }.buttonStyle(.bordered)
                } else {
                    Button("Transcribe on this device", systemImage: "text.bubble") { transcript.begin(file) }
                        .buttonStyle(.bordered)
                }
                if let notice = transcript.notice {
                    Text(notice).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            } else {
                Text(transcript.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            transcript.refreshPermission()
        }
        .onDisappear { transcript.cancel() }
    }
}
