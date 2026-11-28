@preconcurrency import AVFoundation
@preconcurrency import Speech
import Foundation

/// Feeds mic buffers into on-device SFSpeechRecognizer tasks, rotating tasks ("epochs") before the ~1 min limit.
/// Emits (transcript, epoch, time) and audio levels on the main actor. Never sends audio off the Mac:
/// `requiresOnDeviceRecognition = true` and voice mode is refused when on-device recognition is unavailable.
final class SpeechFollower: @unchecked Sendable {
    enum Availability: Equatable { case ready, onDeviceUnavailable, notAuthorized }

    // Public callbacks and settings are lock-protected: they are set from main and read on the audio queue.
    // Backing storage is only touched while `lock` is held. Never call a computed accessor under the lock.
    var onTranscript: (@MainActor (String, Int, Double) -> Void)? {
        get { lock.withLock { _onTranscript } }
        set { lock.withLock { _onTranscript = newValue } }
    }
    var onLevel: (@MainActor (Double, Double) -> Void)? {
        get { lock.withLock { _onLevel } }
        set { lock.withLock { _onLevel = newValue } }
    }
    var onGiveUp: (@MainActor (String) -> Void)? {
        get { lock.withLock { _onGiveUp } }
        set { lock.withLock { _onGiveUp = newValue } }
    }
    var silenceThresholdDBFS: Double {
        get { lock.withLock { _silenceThresholdDBFS } }
        set { lock.withLock { _silenceThresholdDBFS = newValue } }
    }
    private var _onTranscript: (@MainActor (String, Int, Double) -> Void)?
    private var _onLevel: (@MainActor (Double, Double) -> Void)?
    private var _onGiveUp: (@MainActor (String) -> Void)?
    private var _silenceThresholdDBFS = -45.0

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var epoch = 0
    private var epochStart = Date()
    private var lastLoud = Date()
    private var running = false
    private var contextualStrings: [String] = []
    private var replay: [CMSampleBuffer] = []          // last ~1 s of audio, re-fed into a new task
    private var replaySeconds = 0.0
    private let maxReplaySeconds = 1.0
    private var errorTimes: [Date] = []
    private let maxEpochSeconds = 50.0
    private let rotateOnSilence = 2.5

    var availability: Availability {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { return .notAuthorized }
        guard let r = recognizer, r.supportsOnDeviceRecognition else { return .onDeviceUnavailable }
        return .ready
    }

    func start(contextualStrings: [String]) {
        lock.withLock {
            self.contextualStrings = Array(contextualStrings.prefix(100))
            running = true
        }
        startEpoch()
    }

    func stop() {
        lock.withLock {
            running = false
            task?.cancel(); task = nil
            request?.endAudio(); request = nil
            replay = []; replaySeconds = 0
        }
    }

    /// Called on the capture audio queue for every buffer.
    func append(_ buffer: CMSampleBuffer) {
        let db = Self.rmsDBFS(buffer)
        let now = Date()
        var shouldRotate = false
        var cb: (@MainActor (Double, Double) -> Void)?
        lock.withLock {
            cb = _onLevel
            guard running else { return }
            request?.appendAudioSampleBuffer(buffer)
            // Keep about 1 s of audio by duration: buffer sizes vary with the device and the converter.
            replay.append(buffer)
            replaySeconds += Self.seconds(buffer)
            while replay.count > 1, replaySeconds - Self.seconds(replay[0]) >= maxReplaySeconds {
                replaySeconds -= Self.seconds(replay.removeFirst())
            }
            if db >= _silenceThresholdDBFS { lastLoud = now }
            let age = now.timeIntervalSince(epochStart)
            let quietFor = now.timeIntervalSince(lastLoud)
            shouldRotate = age >= maxEpochSeconds || (age > 10 && quietFor >= rotateOnSilence)
        }
        let t = now.timeIntervalSinceReferenceDate
        let levelCb = cb
        Task { @MainActor in levelCb?(db, t) }
        if shouldRotate { startEpoch() }
    }

    private func startEpoch() {
        lock.lock()
        guard running, let recognizer, recognizer.supportsOnDeviceRecognition else { lock.unlock(); return }
        task?.finish(); request?.endAudio()
        epoch += 1
        let myEpoch = epoch
        epochStart = Date()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition = true
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.addsPunctuation = false
        req.contextualStrings = contextualStrings
        for b in replay { req.appendAudioSampleBuffer(b) }
        request = req
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            self?.handle(result: result, error: error, epoch: myEpoch)
        }
        lock.unlock()
    }

    private func handle(result: SFSpeechRecognitionResult?, error: Error?, epoch myEpoch: Int) {
        // A task that was replaced still delivers its final result (or an error) afterwards. Drop both.
        guard lock.withLock({ myEpoch == epoch && running }) else { return }
        if let result {
            let text = result.bestTranscription.formattedString
            let t = Date().timeIntervalSinceReferenceDate
            let cb = onTranscript
            // The recognizer calls back on the main queue by default: deliver right away instead of queueing a
            // second main-actor hop behind other work (each hop adds latency between a word and its highlight).
            if Thread.isMainThread {
                MainActor.assumeIsolated { cb?(text, myEpoch, t) }
            } else {
                Task { @MainActor in cb?(text, myEpoch, t) }
            }
            if result.isFinal { startEpoch() }
        } else if error != nil {
            let now = Date()
            let tooMany: Bool = lock.withLock {
                errorTimes = errorTimes.filter { now.timeIntervalSince($0) < 60 } + [now]
                return errorTimes.count > 3
            }
            if tooMany {
                stop()
                let cb = onGiveUp
                Task { @MainActor in cb?("Speech recognition keeps failing; switched to Timed scroll.") }
            } else {
                let delay = [0.25, 0.5, 1.0][min(lock.withLock { errorTimes.count } - 1, 2)]
                DispatchQueue.global().asyncAfter(deadline: .now() + delay) { [weak self] in self?.startEpoch() }
            }
        }
    }

    private static func seconds(_ buffer: CMSampleBuffer) -> Double {
        let d = CMSampleBufferGetDuration(buffer).seconds
        return d.isFinite ? d : 0
    }

    /// RMS level of a float32 PCM buffer in dBFS (-160 for silence).
    static func rmsDBFS(_ buffer: CMSampleBuffer) -> Double {
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return -160 }
        var length = 0
        var pointer: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: nil,
                                          dataPointerOut: &pointer) == kCMBlockBufferNoErr, let pointer, length >= 4
        else { return -160 }
        let count = length / MemoryLayout<Float>.size
        let samples = UnsafeRawPointer(pointer).bindMemory(to: Float.self, capacity: count)
        var sum: Float = 0
        for i in 0..<count { sum += samples[i] * samples[i] }
        let rms = sqrt(sum / Float(max(count, 1)))
        return rms > 0 ? Double(20 * log10(rms)) : -160
    }
}
