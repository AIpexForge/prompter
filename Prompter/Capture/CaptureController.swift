@preconcurrency import AVFoundation
import Foundation

/// Why a take could not start or was cut short.
enum CaptureError: LocalizedError {
    case noCamera
    var errorDescription: String? {
        switch self { case .noCamera: "No camera is connected to the recording session." }
    }
}

/// Owns the single AVCaptureSession: camera + mic inputs, movie file output, and an audio tap for speech.
/// All session work happens on `sessionQueue`; public state updates are delivered on the main actor.
final class CaptureController: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "prompter.session")
    private let audioQueue = DispatchQueue(label: "prompter.audio")
    private let movieOutput = AVCaptureMovieFileOutput()
    private let audioTap = AVCaptureAudioDataOutput()
    private let lock = NSLock()
    private var _videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var _chosenDimensions: CMVideoDimensions?
    private var _onAudioBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    private var _onRecordingFinished: (@Sendable (URL, Error?, Bool) -> Void)?
    private var _onError: (@Sendable (String) -> Void)?

    private var videoInput: AVCaptureDeviceInput? {
        get { lock.withLock { _videoInput } }
        set { lock.withLock { _videoInput = newValue } }
    }

    /// Dimensions of the format `selectBestFormat` chose at the last configure (nil if no camera).
    /// Compare a recorded file against this to detect a format reset.
    var chosenDimensions: CMVideoDimensions? { lock.withLock { _chosenDimensions } }
    /// The chosen camera format as "3840×2160", for the UI (spec §7.3).
    var chosenResolutionText: String? { chosenDimensions.map { "\($0.width)×\($0.height)" } }

    private func storeChosenDimensions(_ dims: CMVideoDimensions?) {
        lock.withLock { _chosenDimensions = dims }
    }

    /// Called on `audioQueue` for every mic buffer (speech recognition + level meter).
    var onAudioBuffer: (@Sendable (CMSampleBuffer) -> Void)? {
        get { lock.withLock { _onAudioBuffer } }
        set { lock.withLock { _onAudioBuffer = newValue } }
    }
    /// Called on the main queue when a recording finishes or fails to start: (url, error or nil, kept).
    /// `kept` is true when the file at `url` is playable (even if `error` says the take was cut short).
    var onRecordingFinished: (@Sendable (URL, Error?, Bool) -> Void)? {
        get { lock.withLock { _onRecordingFinished } }
        set { lock.withLock { _onRecordingFinished = newValue } }
    }
    /// Called on the main queue when the session reports a runtime error or a device drops.
    var onError: (@Sendable (String) -> Void)? {
        get { lock.withLock { _onError } }
        set { lock.withLock { _onError = newValue } }
    }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                                               object: session, queue: .main) { [weak self] n in
            let e = n.userInfo?[AVCaptureSessionErrorKey] as? Error
            self?.onError?("Capture error: \(e?.localizedDescription ?? "unknown")")
        }
    }

    private func report(_ message: String) {
        let cb = onError
        DispatchQueue.main.async { cb?(message) }
    }

    /// Configures inputs/outputs for the chosen devices and starts the session.
    func configure(cameraID: String?, micID: String?) {
        sessionQueue.async { [self] in
            session.beginConfiguration()
            // .inputPriority is iOS-only. On macOS the session honors a custom
            // activeFormat if the device stays locked through startRunning().
            var formatLockedDevice: AVCaptureDevice?
            if let v = videoInput { session.removeInput(v); videoInput = nil }
            if let a = audioInput { session.removeInput(a); audioInput = nil }
            storeChosenDimensions(nil)
            if let id = cameraID {
                if let cam = AVCaptureDevice(uniqueID: id) {
                    do {
                        let input = try AVCaptureDeviceInput(device: cam)
                        if session.canAddInput(input) {
                            session.addInput(input); videoInput = input
                            let dims = Self.selectBestFormat(cam, onFailure: { m in self.report(m) })
                            if dims != nil { formatLockedDevice = cam }
                            storeChosenDimensions(dims)
                        } else {
                            report("Can't add the camera to the session.")
                        }
                    } catch {
                        report("Can't use the camera: \(error.localizedDescription)")
                    }
                } else {
                    report("Camera not found. Pick another camera.")
                }
            }
            if let id = micID {
                if let mic = AVCaptureDevice(uniqueID: id) {
                    do {
                        let input = try AVCaptureDeviceInput(device: mic)
                        if session.canAddInput(input) {
                            session.addInput(input); audioInput = input
                        } else {
                            report("Can't add the microphone to the session.")
                        }
                    } catch {
                        report("Can't use the microphone: \(error.localizedDescription)")
                    }
                } else {
                    report("Microphone not found. Pick another microphone.")
                }
            }
            if !session.outputs.contains(movieOutput) {
                if session.canAddOutput(movieOutput) {
                    session.addOutput(movieOutput)
                } else {
                    report("Can't set up recording output.")
                }
            }
            if !session.outputs.contains(audioTap) {
                if session.canAddOutput(audioTap) {
                    // 16 kHz mono float for the speech recognizer, independent of the movie's audio format.
                    audioTap.audioSettings = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000,
                                              AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
                                              AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false]
                    audioTap.setSampleBufferDelegate(self, queue: audioQueue)
                    session.addOutput(audioTap)
                } else {
                    report("Can't set up the speech audio feed.")
                }
            }
            if let conn = movieOutput.connection(with: .video) {
                // availableVideoCodecTypes is iOS-only; HEVC is available on Apple Silicon macOS 15+.
                movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: conn)
                if conn.isVideoMirroringSupported { conn.automaticallyAdjustsVideoMirroring = false; conn.isVideoMirrored = false }
            }
            session.commitConfiguration()
            // The preview is mirrored like a selfie; the recording is not (spec §7.2). Preview connections are re-created
            // whenever the inputs change, so set it on every configure.
            for c in session.connections where c.videoPreviewLayer != nil && c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = true
            }
            if !session.isRunning { session.startRunning() }
            // Unlock after startRunning so macOS does not reset the chosen format.
            formatLockedDevice?.unlockForConfiguration()
        }
    }

    /// Highest resolution format at <= 30 fps (prefers 4K), locked to 30 fps.
    /// Returns the chosen dimensions, or nil if there was no candidate or the device could not be locked.
    /// On success the device is left locked so the caller can unlock after `startRunning()`;
    /// unlocking earlier lets the macOS session reset the format.
    @discardableResult
    static func selectBestFormat(_ device: AVCaptureDevice, onFailure: (String) -> Void = { _ in }) -> CMVideoDimensions? {
        let candidates = device.formats.filter { f in
            f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 && $0.minFrameRate <= 30 }
        }
        guard let best = candidates.max(by: { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription)
            let db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            return Int(da.width) * Int(da.height) < Int(db.width) * Int(db.height)
        }) else { return nil }
        do {
            try device.lockForConfiguration()
        } catch {
            onFailure("Can't set the camera format: \(error.localizedDescription)")
            return nil
        }
        device.activeFormat = best
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        return CMVideoFormatDescriptionGetDimensions(best.formatDescription)
    }

    var isRecording: Bool { movieOutput.isRecording }

    func startRecording(to url: URL) {
        sessionQueue.async { [self] in
            guard !movieOutput.isRecording else { return }
            guard let conn = movieOutput.connection(with: .video), conn.isActive, conn.isEnabled else {
                let cb = onRecordingFinished
                DispatchQueue.main.async { cb?(url, CaptureError.noCamera, false) }
                return
            }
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
        // AVFoundation reports an error with AVErrorRecordingSuccessfullyFinishedKey == true when the file is
        // still playable (disk full, device lost, max size). Always pass the error through; `playable` says kept.
        let playable = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? (error == nil)
        let cb = onRecordingFinished
        DispatchQueue.main.async { cb?(outputFileURL, error, playable) }
    }
}

extension CaptureController: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        onAudioBuffer?(sampleBuffer)
    }
}
