@preconcurrency import AVFoundation
import Foundation

/// Owns the single AVCaptureSession: camera + mic inputs, movie file output, and an audio tap for speech.
/// All session work happens on `sessionQueue`; public state updates are delivered on the main actor.
final class CaptureController: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "prompter.session")
    private let audioQueue = DispatchQueue(label: "prompter.audio")
    private let movieOutput = AVCaptureMovieFileOutput()
    private let audioTap = AVCaptureAudioDataOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?

    /// Called on `audioQueue` for every mic buffer (speech recognition + level meter).
    var onAudioBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    /// Called on the main queue when a recording finishes (url, error).
    var onRecordingFinished: (@Sendable (URL, Error?) -> Void)?
    /// Called on the main queue when the session reports a runtime error or a device drops.
    var onError: (@Sendable (String) -> Void)?

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                                               object: session, queue: .main) { [weak self] n in
            let e = n.userInfo?[AVCaptureSessionErrorKey] as? Error
            self?.onError?("Capture error: \(e?.localizedDescription ?? "unknown")")
        }
    }

    /// Configures inputs/outputs for the chosen devices and starts the session.
    func configure(cameraID: String?, micID: String?) {
        sessionQueue.async { [self] in
            session.beginConfiguration()
            session.sessionPreset = .inputPriority
            if let v = videoInput { session.removeInput(v); videoInput = nil }
            if let a = audioInput { session.removeInput(a); audioInput = nil }
            if let id = cameraID, let cam = AVCaptureDevice(uniqueID: id),
               let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input) {
                session.addInput(input); videoInput = input
                Self.selectBestFormat(cam)
            }
            if let id = micID, let mic = AVCaptureDevice(uniqueID: id),
               let input = try? AVCaptureDeviceInput(device: mic), session.canAddInput(input) {
                session.addInput(input); audioInput = input
            }
            if !session.outputs.contains(movieOutput), session.canAddOutput(movieOutput) {
                session.addOutput(movieOutput)
            }
            if !session.outputs.contains(audioTap), session.canAddOutput(audioTap) {
                // 16 kHz mono float for the speech recognizer, independent of the movie's audio format.
                audioTap.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                                          AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
                                          AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false]
                audioTap.setSampleBufferDelegate(self, queue: audioQueue)
                session.addOutput(audioTap)
            }
            if let conn = movieOutput.connection(with: .video) {
                if movieOutput.availableVideoCodecTypes.contains(.hevc) {
                    movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: conn)
                }
                if conn.isVideoMirroringSupported { conn.automaticallyAdjustsVideoMirroring = false; conn.isVideoMirrored = false }
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Highest resolution format at <= 30 fps (prefers 4K), locked to 30 fps.
    static func selectBestFormat(_ device: AVCaptureDevice) {
        let candidates = device.formats.filter { f in
            f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 && $0.minFrameRate <= 30 }
        }
        guard let best = candidates.max(by: { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
            let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            return Int(da.width) * Int(da.height) < Int(db.width) * Int(db.height)
        }) else { return }
        do {
            try device.lockForConfiguration()
            device.activeFormat = best
            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
            device.unlockForConfiguration()
        } catch {}
    }

    var isRecording: Bool { movieOutput.isRecording }

    func startRecording(to url: URL) {
        sessionQueue.async { [self] in
            guard !movieOutput.isRecording else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() { sessionQueue.async { [self] in movieOutput.stopRecording() } }

    /// Source video dimensions of the active camera format (for the UI and crop maths).
    var activeDimensions: CMVideoDimensions? {
        videoInput.map { CMVideoFormatDescriptionGetDimensions($0.device.activeFormat.formatDescription) }
    }
}

extension CaptureController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // AVFoundation reports success-with-error when the file is still playable (e.g. device dropped).
        let playable = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? (error == nil)
        let cb = onRecordingFinished
        DispatchQueue.main.async { cb?(outputFileURL, playable ? nil : error) }
    }
}

extension CaptureController: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        onAudioBuffer?(sampleBuffer)
    }
}
