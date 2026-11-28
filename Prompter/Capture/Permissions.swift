@preconcurrency import AVFoundation
import AppKit
import Observation
import Speech

/// Camera, microphone and speech-recognition permission state + requests.
@MainActor @Observable
final class Permissions {
    enum Status { case notDetermined, granted, denied }
    private(set) var camera: Status = .notDetermined
    private(set) var microphone: Status = .notDetermined
    private(set) var speech: Status = .notDetermined

    var allGranted: Bool { camera == .granted && microphone == .granted && speech == .granted }

    func refresh() {
        camera = Self.map(AVCaptureDevice.authorizationStatus(for: .video))
        microphone = Self.map(AVCaptureDevice.authorizationStatus(for: .audio))
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speech = .granted
        case .notDetermined: speech = .notDetermined
        default: speech = .denied
        }
    }

    /// Asks in order camera -> mic -> speech. Each prompt appears only once per signature (see spec §8).
    func requestAll() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        _ = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in c.resume(returning: status) }
        }
        refresh()
    }

    static func openSettings(_ pane: String) {
        // pane: "Privacy_Camera", "Privacy_Microphone", "Privacy_SpeechRecognition"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func map(_ s: AVAuthorizationStatus) -> Status {
        switch s { case .authorized: .granted; case .notDetermined: .notDetermined; default: .denied }
    }
}
