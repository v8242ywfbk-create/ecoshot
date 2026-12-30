import AVFoundation
import EchoShotCore
import Photos
import SwiftUI

@MainActor
protocol AppCamera: PhotoCamera {
    /// Kamera und Mediathek freigeben lassen, bevor sich jemand vom iPhone entfernt.
    func start() async throws
    func stop()
    /// Kurzes Lichtzeichen, falls die aktive Kamera eine Leuchte hat.
    func blink()
    var preview: AnyView { get }
}

enum CameraFailure: LocalizedError {
    case cameraDenied, libraryDenied, unavailable, notRunning, noImage

    var errorDescription: String? {
        switch self {
        case .cameraDenied: "Kamera nicht erlaubt. Einstellungen → Apps → EchoShot → Kamera."
        case .libraryDenied: "Fotos können nicht gesichert werden. Einstellungen → Apps → EchoShot → Fotos."
        case .unavailable: "Keine Kamera verfügbar."
        case .notRunning: "Die Kamera ist gerade nicht bereit."
        case .noImage: "Die Kamera hat kein Bild geliefert."
        }
    }
}

@MainActor
final class CameraService: AppCamera {
    private let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    /// startRunning() und Umbauten blockieren und gehören nicht auf den Main Thread.
    private let queue = DispatchQueue(label: "camera")
    private var device: AVCaptureDevice?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var position: AVCaptureDevice.Position = .front
    private var inFlight: PhotoReceiver?

    var preview: AnyView { AnyView(CameraPreview(session: session)) }

    func start() async throws {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw CameraFailure.cameraDenied }
        if device == nil {
            // Die Tonsitzung verwaltet SpeechListener.
            session.automaticallyConfiguresApplicationAudioSession = false
            try configure(position)
        }
        let session = session
        queue.async { if !session.isRunning { session.startRunning() } }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw CameraFailure.libraryDenied }
    }

    func stop() {
        let session = session
        queue.async { session.stopRunning() }
    }

    func switchCamera() {
        try? configure(position == .front ? .back : .front)
    }

    private func configure(_ target: AVCaptureDevice.Position) throws {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: target) else {
            throw CameraFailure.unavailable
        }
        let input = try AVCaptureDeviceInput(device: camera)
        let configured = queue.sync { [session, output] in
            session.beginConfiguration()
            defer { session.commitConfiguration() }
            session.sessionPreset = .photo
            let previous = session.inputs
            previous.forEach(session.removeInput)
            guard session.canAddInput(input) else {
                previous.forEach(session.addInput)
                return false
            }
            session.addInput(input)
            if session.outputs.isEmpty, session.canAddOutput(output) { session.addOutput(output) }
            return true
        }
        guard configured else { throw CameraFailure.unavailable }
        device = camera
        position = target
        rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
    }

    func capture() async throws {
        let angle = rotation?.videoRotationAngleForHorizonLevelCapture
        defer { inFlight = nil }
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            // Ohne aktive Verbindung wirft capturePhoto eine ObjC-Ausnahme und beendet die App.
            guard session.isRunning, let connection = output.connection(with: .video), connection.isActive else {
                return continuation.resume(throwing: CameraFailure.notRunning)
            }
            if let angle, connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
            let receiver = PhotoReceiver(continuation)
            inFlight = receiver
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: receiver)
        }
        try await Self.save(data)
    }

    private nonisolated static func save(_ data: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }

    func blink() {
        guard let device, device.hasTorch, device.isTorchAvailable else { return }
        setTorch(device, .on)
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            setTorch(device, .off)
        }
    }

    private func setTorch(_ device: AVCaptureDevice, _ mode: AVCaptureDevice.TorchMode) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = mode
        device.unlockForConfiguration()
    }
}

/// Setzt die Continuation genau einmal fort, auch wenn die Aufnahme ohne Bilddaten endet.
private final class PhotoReceiver: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, Error>?

    init(_ continuation: CheckedContinuation<Data, Error>) { self.continuation = continuation }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error { return finish(.failure(error)) }
        finish(photo.fileDataRepresentation().map(Result.success) ?? .failure(CameraFailure.noImage))
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: Error?) {
        finish(.failure(error ?? CameraFailure.noImage))
    }

    private func finish(_ result: Result<Data, Error>) {
        let pending = lock.withLock {
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(with: result)
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

#if targetEnvironment(simulator)
/// Der Simulator hat keine Kamera. Damit lassen sich Oberfläche und Ablauf trotzdem prüfen.
@MainActor
final class SimulatorCamera: AppCamera {
    var preview: AnyView {
        AnyView(LinearGradient(colors: [.teal, .indigo], startPoint: .top, endPoint: .bottom))
    }
    func start() async throws {}
    func stop() {}
    func blink() {}
    func switchCamera() {}
    func capture() async throws { try await Task.sleep(for: .milliseconds(200)) }
}
#endif
