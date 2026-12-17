import ExactModules
import Foundation
import Speech

extension MediaSessionModule {
    func startSpeechRecognition(context: CallContext, args: LocalMediaSession_StartSpeechRecognitionArgs) async throws -> SpeechRecognitionInfo {
        // only a downloaded voice note in the app's media cache can be transcribed.
        let prefix = "app:/cache/matrix-media/"
        let leaf = String(args.path.dropFirst(prefix.count))
        let unavailable = SpeechRecognitionInfo(id: "", error: "unavailable")
        guard context.foreground, args.path.hasPrefix(prefix), !leaf.contains("/"),
              !leaf.isEmpty, leaf != ".", leaf != "..",
              let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            return unavailable
        }
        let file = URL.cachesDirectory.appending(path: "matrix-media").appending(path: leaf)
        guard FileManager.default.fileExists(atPath: file.path) else { return unavailable }
        let allowed = await withCheckedContinuation { permission in
            SFSpeechRecognizer.requestAuthorization { permission.resume(returning: $0 == .authorized) }
        }
        guard allowed, !Task.isCancelled else { return unavailable }
        let id = transcription.begin(recognizer, file: file)
        return SpeechRecognitionInfo(id: id, error: nil)
    }

    func speechRecognitionState(context: CallContext) -> AsyncStream<SpeechRecognitionState> {
        transcription.updates
    }
}

@MainActor
final class Transcription {
    private var task: SFSpeechRecognitionTask?
    private var active: String?
    private var sink: AsyncStream<SpeechRecognitionState>.Continuation?
    private(set) var updates = AsyncStream<SpeechRecognitionState> { $0.finish() }

    func begin(_ recognizer: SFSpeechRecognizer, file: URL) -> String {
        cancel()
        let id = UUID().uuidString
        let request = SFSpeechURLRecognitionRequest(url: file)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let (stream, continuation) = AsyncStream<SpeechRecognitionState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        updates = stream
        active = id
        sink = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in
                if self?.active == id { self?.cancel() }
            }
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            let ended = error != nil || result?.isFinal == true
            let problem = error.map { ($0 as NSError).code == 1110 ? "no-speech" : "unavailable" }
            Task { @MainActor in
                guard let self, self.active == id else { return }
                let result = SpeechResult(alternatives: [SpeechAlternative(transcript: text)])
                self.sink?.yield(SpeechRecognitionState(id: id, state: ended ? "ended" : "running",
                                                        results: [result], error: problem))
                if ended { self.cancel() }
            }
        }
        return id
    }

    func cancel() {
        active = nil
        sink?.finish()
        sink = nil
        task?.cancel()
        task = nil
    }
}
