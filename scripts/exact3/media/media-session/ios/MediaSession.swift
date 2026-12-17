import AVFoundation
import ExactAppModules
import ExactModules
import UIKit

final class MediaSessionModule: ExactModule {
    var microphoneStatus: MicrophoneStatus {
        MicrophoneStatus(state: status(.audio))
    }

    var cameraStatus: CameraStatus {
        CameraStatus(state: status(.video), available: !enumerateDevices.devices.isEmpty)
    }

    var enumerateDevices: MediaDeviceList {
        let modes = ["environment", "user"].filter { Self.device($0) != nil }
        return MediaDeviceList(devices: modes.map { CameraDevice(facingMode: $0) })
    }

    private func status(_ type: AVMediaType) -> String {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return "granted"
        case .notDetermined: return "prompt"
        default: return "denied"
        }
    }

    nonisolated static func device(_ facing: String) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: facing == "user" ? .front : .back)
    }

    let microphone = Microphone()
    let transcription = Transcription()
    var camera: Camera?

    override class var views: [String: ExactNativeFactory] {
        [
            Viewfinder.tag: Viewfinder.factory { Viewfinder($0, $1) },
            Waveform.tag: Waveform.factory { Waveform($0, $1) },
            VoicePlayback.tag: VoicePlayback.factory { _, events in VoicePlayback(events: events) },
            VoiceSeeker.tag: VoiceSeeker.factory { _, events in VoiceSeeker(events: events) },
        ]
    }

    func openMicrophone(context call: CallContext, args: LocalMediaSession_OpenMicrophoneArgs) async throws -> MediaStream {
        guard try await context.request(.microphone, for: call) else {
            return MediaStream(id: "", tracks: [], denied: true)
        }
        guard microphone.id == nil else { throw ModuleCallError.busy(resource: "microphone") }
        let id = UUID().uuidString
        microphone.id = id
        return MediaStream(id: id, tracks: [MediaStreamTrack(id: id, capabilities: nil)], denied: false)
    }

    func openViewfinder(context call: CallContext, args: LocalMediaSession_OpenViewfinderArgs) async throws -> MediaStream {
        guard try await context.request(.camera, for: call) else {
            return MediaStream(id: "", tracks: [], denied: true)
        }
        guard camera == nil else { throw ModuleCallError.busy(resource: "camera") }
        let session = Camera()
        camera = session
        do {
            let track = try await session.configure(args.facingMode)
            try Task.checkCancellation()
            return MediaStream(id: track.id, tracks: [track], denied: false)
        } catch {
            session.stop()
            if camera === session { camera = nil }
            throw error
        }
    }

    func stopTrack(context: CallContext, args: LocalMediaSession_StopTrackArgs) async throws -> MediaStreamTrack {
        if args.track == microphone.id { microphone.close() }
        if args.track == camera?.id {
            camera?.stop()
            camera = nil
        }
        return MediaStreamTrack(id: args.track, capabilities: nil)
    }

    override func destroy() {
        camera?.stop()
        camera = nil
        microphone.close()
        transcription.cancel()
    }
}
