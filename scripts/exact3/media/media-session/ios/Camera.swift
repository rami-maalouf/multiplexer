import AVFoundation
import ExactAppModules
import ExactModules
import ImageIO
import UIKit

extension MediaSessionModule {
    func applyConstraints(context: CallContext, args: LocalMediaSession_ApplyConstraintsArgs) async throws -> MediaStreamTrack {
        guard let camera, camera.id == args.track else { throw CameraError.unavailable }
        return try await camera.configure(args.facingMode)
    }

    func takePhoto(context: CallContext, args: LocalMediaSession_TakePhotoArgs) async throws -> TakenPhoto {
        guard let camera, camera.id == args.track else { throw CameraError.unavailable }
        return try await camera.capture(flash: args.fillLightMode == "flash")
    }
}

private enum CameraError: Error { case unavailable, captureFailed }

// all session mutation, including lens changes and delegate retirement, runs on one queue.
// only the preview layer connects to the session from the main actor.
final class Camera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let id = UUID().uuidString
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "capture.camera")
    private let output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var pending: CheckedContinuation<TakenPhoto, Error>?
    private var stopped = false

    func configure(_ facing: String) async throws -> MediaStreamTrack {
        try await withCheckedThrowingContinuation { result in
            queue.async { [self] in
                do {
                    guard !stopped, pending == nil, let next = MediaSessionModule.device(facing) else {
                        throw CameraError.unavailable
                    }
                    let input = try AVCaptureDeviceInput(device: next)
                    session.beginConfiguration()
                    session.sessionPreset = .photo
                    let previous = session.inputs.first
                    if let previous { session.removeInput(previous) }
                    guard session.canAddInput(input) else {
                        if let previous { session.addInput(previous) }
                        session.commitConfiguration()
                        throw CameraError.unavailable
                    }
                    session.addInput(input)
                    if session.outputs.isEmpty {
                        guard session.canAddOutput(output) else {
                            session.commitConfiguration()
                            throw CameraError.unavailable
                        }
                        session.addOutput(output)
                    }
                    device = next
                    session.commitConfiguration()
                    if !session.isRunning { session.startRunning() }
                    guard session.isRunning else { throw CameraError.unavailable }
                    result.resume(returning: MediaStreamTrack(id: id, capabilities: TrackSettings(torch: next.hasFlash)))
                } catch {
                    result.resume(throwing: error)
                }
            }
        }
    }

    func focus(_ point: CGPoint) {
        updateLens { device in
            if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposurePointOfInterest = point
                device.exposureMode = .continuousAutoExposure
            }
        }
    }

    func zoom(_ scale: CGFloat) {
        updateLens { device in
            device.videoZoomFactor = min(device.maxAvailableVideoZoomFactor,
                                         max(device.minAvailableVideoZoomFactor, device.videoZoomFactor * scale))
        }
    }

    private func updateLens(_ body: @escaping @Sendable (AVCaptureDevice) -> Void) {
        queue.async { [self] in
            guard !stopped, let device, (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            body(device)
        }
    }

    func capture(flash: Bool) async throws -> TakenPhoto {
        try await withCheckedThrowingContinuation { result in
            queue.async { [self] in
                guard !stopped, pending == nil, session.isRunning else {
                    result.resume(throwing: CameraError.unavailable)
                    return
                }
                let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                if flash, output.supportedFlashModes.contains(.on) { settings.flashMode = .on }
                pending = result
                output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let bytes = photo.fileDataRepresentation()
        queue.async { [self] in
            guard let result = pending else { return }
            pending = nil
            do {
                if let error { throw error }
                guard let bytes, let image = CGImageSourceCreateWithData(bytes as CFData, nil),
                      let info = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
                      let width = info[kCGImagePropertyPixelWidth] as? NSNumber,
                      let height = info[kCGImagePropertyPixelHeight] as? NSNumber else {
                    throw CameraError.captureFailed
                }
                let rotated = (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
                let name = UUID().uuidString + ".jpg"
                let directory = FileManager.default.temporaryDirectory.appending(path: "camera", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try bytes.write(to: directory.appending(path: name), options: .atomic)
                result.resume(returning: TakenPhoto(path: "app:/tmp/camera/" + name, type: "image/jpeg", size: Double(bytes.count),
                                                   width: (rotated ? height : width).doubleValue,
                                                   height: (rotated ? width : height).doubleValue))
            } catch {
                result.resume(throwing: error)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: Error?) {
        guard let error else { return }
        queue.async { [self] in
            pending?.resume(throwing: error)
            pending = nil
        }
    }

    func stop() {
        queue.async { [self] in
            stopped = true
            pending?.resume(throwing: CancellationError())
            pending = nil
            session.stopRunning()
        }
    }
}

final class Viewfinder: LocalMediaSession_CameraPreview {
    private final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    private let canvas = Preview()
    private let module: MediaSessionModule
    private weak var camera: Camera?
    override var view: UIView { canvas }

    init(_ module: MediaSessionModule, _ events: ExactNativeEvents) {
        self.module = module
        super.init(events: events)
        canvas.preview.videoGravity = .resizeAspect
        canvas.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(focus)))
        canvas.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(zoom)))
    }

    override func update(_ props: Props) {
        camera = module.camera?.id == props.track ? module.camera : nil
        if canvas.preview.session !== camera?.session { canvas.preview.session = camera?.session }
    }

    @objc private func focus(_ gesture: UITapGestureRecognizer) {
        camera?.focus(canvas.preview.captureDevicePointConverted(fromLayerPoint: gesture.location(in: canvas)))
    }

    @objc private func zoom(_ gesture: UIPinchGestureRecognizer) {
        camera?.zoom(gesture.scale)
        gesture.scale = 1
    }

    override func destroy() {
        canvas.preview.session = nil
    }
}
