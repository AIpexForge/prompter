@preconcurrency import AVFoundation
import Foundation
import os
import PrompterCore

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
    private var _cameraStatus: CameraStatus?
    /// The camera whose configuration lock we hold, and the frame duration it must keep (session queue only).
    private var lockedCamera: AVCaptureDevice?
    private var wantedFrameDuration: CMTime?
    private var mainsHz = 60.0
    private static let log = Logger(subsystem: "com.aipexforge.prompter", category: "capture")
    private var _onAudioBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    private var _onRecordingFinished: (@Sendable (URL, Error?, Bool) -> Void)?
    private var _onError: (@Sendable (String) -> Void)?

    private var videoInput: AVCaptureDeviceInput? {
        get { lock.withLock { _videoInput } }
        set { lock.withLock { _videoInput = newValue } }
    }

    /// What the camera reports after the last configure: format size and frame rate (nil if no camera).
    struct CameraStatus: Equatable, Sendable {
        var width: Int
        var height: Int
        /// Frames per second the camera says it delivers. The recorded file is checked as well (TakeInspector).
        var fps: Double
        var mainsHz: Double
    }

    var cameraStatus: CameraStatus? { lock.withLock { _cameraStatus } }
    /// "1920×1080 · 30 fps · Anti-flicker 60 Hz: frame rate only", for the UI (spec §7.3).
    var sourceCaption: String? {
        cameraStatus.map { AntiFlicker.caption(width: $0.width, height: $0.height, fps: $0.fps, mainsHz: $0.mainsHz) }
    }

    private func storeStatus(_ status: CameraStatus?) {
        lock.withLock { _cameraStatus = status }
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

    /// Configures inputs/outputs for the chosen devices and starts the session. `mainsHz` (50 or 60) is the
    /// frequency of the room lights' mains: the camera gets a frame rate that does not make their flicker roll.
    func configure(cameraID: String?, micID: String?, mainsHz: Double) {
        sessionQueue.async { [self] in
            session.beginConfiguration()
            // .inputPriority is iOS-only. On macOS the session only leaves a custom activeFormat and frame rate
            // alone while the device is locked for configuration, so the camera stays locked for as long as it is
            // this session's input (round 1 unlocked right after startRunning(); the take of 2026-11-28 then came
            // out at 25 fps although 30 was set).
            releaseCamera()
            self.mainsHz = mainsHz
            if let v = videoInput { session.removeInput(v); videoInput = nil }
            if let a = audioInput { session.removeInput(a); audioInput = nil }
            storeStatus(nil)
            if let id = cameraID {
                if let cam = AVCaptureDevice(uniqueID: id) {
                    do {
                        let input = try AVCaptureDeviceInput(device: cam)
                        if session.canAddInput(input) {
                            session.addInput(input); videoInput = input
                            if let duration = Self.applyFormat(cam, mainsHz: mainsHz, onFailure: { m in self.report(m) }) {
                                lockedCamera = cam
                                wantedFrameDuration = duration
                            }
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
                    // 16 kHz mono float for the speech recognizer. The movie output gets its own audio format
                    // below: without one, the take's sound came out in this format (2026-11-28: AAC 16 kHz mono).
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
            if let conn = movieOutput.connection(with: .audio) {
                // Said outright, so the file never takes over the speech feed's 16 kHz mono: AAC at 48 kHz, mono
                // or stereo like the mic (RecordedAudio). Connections are re-made with the inputs: set every time.
                let audio = RecordedAudio.settings(inputChannels: audioInput.flatMap { Self.channelCount($0.device) })
                movieOutput.setOutputSettings([AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: audio.sampleRate,
                                               AVNumberOfChannelsKey: audio.channels, AVEncoderBitRateKey: audio.bitRate],
                                              for: conn)
                let line = "take audio: AAC \(audio.sampleRate) Hz, \(audio.channels) ch, \(audio.bitRate) bit/s"
                Self.log.notice("\(line, privacy: .public)")
            }
            session.commitConfiguration()
            // The preview is mirrored like a selfie; the recording is not (spec §7.2). Preview connections are re-created
            // whenever the inputs change, so set it on every configure.
            for c in session.connections where c.videoPreviewLayer != nil && c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = true
            }
            if !session.isRunning { session.startRunning() }
            guard let cameraID = lockedCamera?.uniqueID else { return }
            checkCamera(when: "after start")
            // Once more when the session has settled: a reset by the session would show up here.
            sessionQueue.asyncAfter(deadline: .now() + 2) { [self] in
                guard lockedCamera?.uniqueID == cameraID else { return }   // another configure came in between
                checkCamera(when: "2 s after start")
            }
        }
    }

    /// Lets go of the camera we kept locked (session queue).
    private func releaseCamera() {
        lockedCamera?.unlockForConfiguration()
        lockedCamera = nil
        wantedFrameDuration = nil
    }

    /// Reads back what the locked camera reports, puts its frame rate back if it moved, and publishes the status
    /// (session queue).
    private func checkCamera(when: String) {
        guard let camera = lockedCamera else { return }
        if let wanted = wantedFrameDuration,
           CMTimeCompare(camera.activeVideoMinFrameDuration, wanted) != 0
            || CMTimeCompare(camera.activeVideoMaxFrameDuration, wanted) != 0 {
            let moved = "frame duration moved \(when): min \(camera.activeVideoMinFrameDuration.seconds) s, "
                + "max \(camera.activeVideoMaxFrameDuration.seconds) s; wanted \(wanted.seconds) s"
            Self.log.error("\(moved, privacy: .public)")
            // Only a duration the active format lists may be set (anything else raises an exception).
            let allowed = camera.activeFormat.videoSupportedFrameRateRanges.contains {
                CMTimeCompare($0.minFrameDuration, wanted) <= 0 && CMTimeCompare(wanted, $0.maxFrameDuration) <= 0
            }
            if allowed {
                camera.activeVideoMinFrameDuration = wanted
                camera.activeVideoMaxFrameDuration = wanted
            }
        }
        let dims = CMVideoFormatDescriptionGetDimensions(camera.activeFormat.formatDescription)
        let fps = Self.frameRate(camera.activeVideoMinFrameDuration)
        let line = "camera \(when): \(dims.width)x\(dims.height) at \(fps) fps, mains \(mainsHz) Hz"
        Self.log.notice("\(line, privacy: .public)")
        storeStatus(CameraStatus(width: Int(dims.width), height: Int(dims.height), fps: fps, mainsHz: mainsHz))
    }

    /// Channels of the mic's current format (nil if it does not say).
    private static func channelCount(_ mic: AVCaptureDevice) -> Int? {
        guard let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(mic.activeFormat.formatDescription) else { return nil }
        return Int(asbd.pointee.mChannelsPerFrame)
    }

    private static func frameRate(_ frameDuration: CMTime) -> Double {
        let seconds = frameDuration.seconds
        return seconds.isFinite && seconds > 0 ? 1 / seconds : 0
    }

    /// Sets the largest format that offers a frame rate at which the lights' flicker stands still (30 fps on 60 Hz
    /// mains, 25 on 50 Hz; never 25 on 60 Hz when the camera offers 30: see `AntiFlicker`), and that rate as both
    /// the shortest and the longest frame duration, so the camera cannot drift to another rate.
    /// Returns the frame duration it set, or nil if there was no format or the device could not be locked.
    /// On success the device is left locked: the caller keeps it locked while it is the session's input.
    ///
    /// Exposure time is not set: AVFoundation on macOS has no call for it (custom exposure is iOS only).
    static func applyFormat(_ device: AVCaptureDevice, mainsHz: Double, onFailure: (String) -> Void = { _ in }) -> CMTime? {
        let formats = device.formats
        let described = formats.map { f -> AntiFlicker.Format in
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return AntiFlicker.Format(width: Int(d.width), height: Int(d.height), ranges: f.videoSupportedFrameRateRanges.map {
                AntiFlicker.FrameRateRange(min: $0.minFrameRate, max: $0.maxFrameRate)
            })
        }
        let listing = described.map { f in
            "\(f.width)x\(f.height)@" + f.ranges.map { "\($0.min)-\($0.max)" }.joined(separator: ",")
        }.joined(separator: " ")
        let name = device.localizedName
        log.notice("camera \(name, privacy: .public) formats: \(listing, privacy: .public)")
        guard let choice = AntiFlicker.chooseFormat(described, mainsHz: mainsHz) else { return nil }
        do {
            try device.lockForConfiguration()
        } catch {
            onFailure("Can't set the camera format: \(error.localizedDescription)")
            return nil
        }
        let format = formats[choice.formatIndex]
        let range = format.videoSupportedFrameRateRanges[choice.rangeIndex]
        // At an end of a range the camera's own duration is used: a camera refuses a duration it did not list.
        let duration: CMTime
        switch choice.duration {
        case .rangeMax: duration = range.minFrameDuration
        case .rangeMin: duration = range.maxFrameDuration
        case .exact: duration = CMTime(value: 1000, timescale: CMTimeScale((choice.fps * 1000).rounded()))
        }
        device.activeFormat = format
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        let chosen = "chose \(described[choice.formatIndex].width)x\(described[choice.formatIndex].height) at \(choice.fps) fps "
            + "(frame duration \(duration.seconds) s, steady under \(mainsHz) Hz lights: \(choice.isSteady))"
        log.notice("\(chosen, privacy: .public)")
        if !choice.isSteady {
            onFailure("This camera has no frame rate that suits \(Int(mainsHz)) Hz lights: flicker bands may roll through the picture.")
        }
        return duration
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
            // The take must start at the chosen frame rate: put it back if anything moved it since configure.
            checkCamera(when: "at take start")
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
