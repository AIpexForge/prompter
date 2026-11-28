import AppKit
import Foundation
import Observation
import PrompterCore

/// Central coordinator: owns settings, devices, capture, speech and the follow engine.
@MainActor @Observable
final class AppState {
    let settings: AppSettings
    let devices = DeviceCatalog()
    let permissions = Permissions()
    @ObservationIgnored let capture = CaptureController()
    @ObservationIgnored let speech = SpeechFollower()
    /// Mic level for the meters. Not observed: level updates must not re-render the script (see LevelBeam).
    @ObservationIgnored let level = LevelMonitor()
    @ObservationIgnored private var engine: FollowEngine
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var hoverPaused = false
    /// Set by the app delegate: is the pointer over the prompter panel right now?
    @ObservationIgnored var isPointerOverPanel: (@MainActor () -> Bool)?
    @ObservationIgnored private var stopAtEndScheduled = false
    @ObservationIgnored private var countdownTask: Task<Void, Never>?

    private(set) var document: ScriptDocument
    private(set) var followState: FollowState
    private(set) var isRecording = false
    private(set) var recordingStartedAt: Date?
    private(set) var countdown: Int?
    private(set) var banner: String?
    private(set) var lastSavedURL: URL?
    /// The finished 9:16 copy of `lastSavedURL` (nil while it is exporting, if it failed, or when none is made).
    @ObservationIgnored private var lastVerticalURL: URL?
    /// The file the take preview is playing; nil when the preview is closed.
    private(set) var previewURL: URL?
    private(set) var sourceResolution: String?
    private(set) var isHoveringPanel = false
    private(set) var isManuallyPaused = false
    /// Counts the times the prompter must pin the reading row again even if the current word did not change
    /// (Restart Script at the first word, a nudge at either end, a mode switch after scrolling by hand).
    private(set) var scrollRequest = 0

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
        let doc = ScriptDocument(text: settings.scriptText)
        document = doc
        engine = FollowEngine(script: doc, mode: settings.followMode, config: settings.followConfig)
        followState = engine.state
        wire()
    }

    // MARK: Setup

    private func wire() {
        devices.onChange = { [weak self] in self?.devicesChanged() }
        capture.onAudioBuffer = { [speech] buf in speech.append(buf) }
        capture.onRecordingFinished = { [weak self] url, error, kept in
            MainActor.assumeIsolated { self?.recordingFinished(url: url, error: error, kept: kept) }
        }
        capture.onError = { [weak self] msg in MainActor.assumeIsolated { self?.banner = msg } }
        speech.onTranscript = { [weak self] text, epoch, t in
            TranscriptDump.append(t: t, epoch: epoch, text: text)
            guard let self else { return }
            engine.ingest(transcript: text, epoch: epoch, at: t)
            publish()
        }
        speech.onLevel = { [weak self] db, t in
            guard let self else { return }
            level.push(dbfs: db, at: t)
            engine.audioLevel(dbfs: db, at: t)
        }
        speech.onGiveUp = { [weak self] msg in self?.banner = msg; self?.setMode(.timed) }
        let ticker = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // A hover whose end was never reported (the pointer left while another app was active) must not
                // keep the prompter paused for the rest of the take.
                if self.isHoveringPanel, let over = self.isPointerOverPanel, !over() { self.setHoveringPanel(false) }
                self.engine.tick(at: Date().timeIntervalSinceReferenceDate)
                self.publish()
                let res = self.capture.sourceCaption; if res != self.sourceResolution { self.sourceResolution = res }
            }
        }
        // Common modes: keeps ticking while a window is dragged or a menu is open (default mode would freeze it).
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
    }

    func start() async {
        permissions.refresh()
        if !permissions.allGranted { await permissions.requestAll() }
        devices.refresh()
        let cam = DeviceDefaults.pickCamera(saved: settings.cameraID, available: devices.cameras)
        let mic = DeviceDefaults.pickMic(saved: settings.micID, available: devices.mics)
        settings.cameraID = cam?.id
        settings.micID = mic?.id
        capture.configure(cameraID: cam?.id, micID: mic?.id, mainsHz: mainsHz)
        setMode(settings.followMode)
    }

    // MARK: Script & follow

    func setScript(_ text: String) {
        settings.scriptText = text
        let doc = ScriptDocument(text: text)
        guard doc != document else { return }   // same words and lines (e.g. a typo undone): keep the place
        document = doc
        engine = FollowEngine(script: document, mode: settings.followMode, config: settings.followConfig)
        engine.setManualPause(isManuallyPaused || hoverPaused || previewURL != nil)
        restartSpeechIfNeeded()
        publish()
    }

    func setMode(_ mode: FollowMode) {
        settings.followMode = mode
        engine.setMode(mode)
        restartSpeechIfNeeded()
        scrollRequest += 1
        publish()
    }

    private func restartSpeechIfNeeded() {
        speech.stop()
        speech.silenceThresholdDBFS = settings.silenceThresholdDBFS
        guard settings.followMode == .voice else { return }
        switch speech.availability {
        case .ready:
            // Distinctive words (>= 5 letters) help on-device recognition with jargon/proper nouns.
            let words = Set(document.words.map(\.display).filter { $0.count >= 5 }
                .map { $0.trimmingCharacters(in: .punctuationCharacters) })
            speech.start(contextualStrings: Array(words))
        case .onDeviceUnavailable:
            banner = "On-device speech isn't available. Enable Dictation in System Settings to download it. Using Timed scroll."
            settings.followMode = .timed; engine.setMode(.timed)
        case .notAuthorized:
            banner = "Speech Recognition permission is off. Using Timed scroll."
            settings.followMode = .timed; engine.setMode(.timed)
        }
    }

    /// Applies changed follow settings (look-ahead, pause delay, mic sensitivity, WPM) without losing the place.
    func settingsChanged() {
        engine.config = settings.followConfig
        speech.silenceThresholdDBFS = settings.silenceThresholdDBFS
        publish()
    }

    func toggleManualPause() { isManuallyPaused.toggle(); applyPause() }
    func setHoveringPanel(_ hovering: Bool) {
        isHoveringPanel = hovering
        hoverPaused = hovering && settings.hoverPauses
        applyPause()
    }
    /// While a take plays back its audio reaches the mic, so following waits too.
    private func applyPause() { engine.setManualPause(isManuallyPaused || hoverPaused || previewURL != nil); publish() }
    func nudge(words: Int) { engine.moveWords(by: words); scrollRequest += 1; publish() }
    func resetScriptPosition() { engine.reset(); scrollRequest += 1; publish() }

    private func publish() {
        let s = engine.state
        if s != followState { followState = s }
        // publish() runs ten times a second, so schedule the stop once per take.
        if s.isFinished, isRecording, settings.stopAtEnd, !stopAtEndScheduled {
            stopAtEndScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                MainActor.assumeIsolated { if self?.isRecording == true { self?.stopRecording() } }
            }
        }
    }

    // MARK: Devices

    func selectCamera(_ id: String) { settings.cameraID = id; capture.configure(cameraID: id, micID: settings.micID, mainsHz: mainsHz) }
    func selectMic(_ id: String) { settings.micID = id; capture.configure(cameraID: settings.cameraID, micID: id, mainsHz: mainsHz) }

    /// Mains frequency of the room lights, from the Anti-flicker setting ("Auto" goes by the Mac's region).
    private var mainsHz: Double { AntiFlicker.mainsHz(settings.antiFlicker, regionCode: Locale.current.region?.identifier) }

    /// The Anti-flicker setting changed: give the camera its new frame rate (not in the middle of a take).
    func antiFlickerChanged() {
        guard !isRecording, countdown == nil else { return }
        capture.configure(cameraID: settings.cameraID, micID: settings.micID, mainsHz: mainsHz)
    }

    /// A device was plugged in or removed. If the selected camera or mic is gone, say which one and fall back
    /// to the default choice. (A take in progress is finished by AVFoundation and its file is kept.)
    private func devicesChanged() {
        var lost: [String] = []
        if let id = settings.cameraID, !devices.cameras.contains(where: { $0.id == id }) {
            lost.append("camera")
            settings.cameraID = DeviceDefaults.pickCamera(saved: nil, available: devices.cameras)?.id
        }
        if let id = settings.micID, !devices.mics.contains(where: { $0.id == id }) {
            lost.append("microphone")
            settings.micID = DeviceDefaults.pickMic(saved: nil, available: devices.mics)?.id
        }
        guard !lost.isEmpty else { return }
        banner = "The \(lost.joined(separator: " and ")) was disconnected. Switched to the default device."
        capture.configure(cameraID: settings.cameraID, micID: settings.micID, mainsHz: mainsHz)
    }

    // MARK: Recording

    func toggleRecording() { isRecording || countdown != nil ? stopRecording() : startCountdown() }

    private func startCountdown() {
        closePreview()   // never play a take back into the next one
        resetPrompterForTake()   // once, here: also the start of the take when the countdown is off
        let n = settings.countdownSeconds
        guard n > 0 else { beginRecording(); return }
        // One countdown at a time: Cancel then Record within a second must not leave the old loop running.
        countdownTask?.cancel()
        countdown = n
        countdownTask = Task { @MainActor in
            for remaining in stride(from: n, to: 0, by: -1) {
                guard !Task.isCancelled else { return }
                countdown = remaining
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            beginRecording()
        }
    }

    /// A take is read from the top: when Record is pressed (before the countdown), the prompter goes back to the
    /// first word with its row pinned at the top, a pause left on is lifted, and nothing heard so far counts.
    private func resetPrompterForTake() {
        isManuallyPaused = false
        // The pointer may still rest on the panel (a click on its toolbar, a hotkey pressed there): that must not
        // pause the take from its first second. Hover pauses again once the pointer has left and come back.
        hoverPaused = false
        engine.resetForRecording()
        restartSpeechIfNeeded()   // a fresh recognition task: what the old one still reports is not this take
        scrollRequest += 1
        publish()
    }

    private func beginRecording() {
        let folder = URL(fileURLWithPath: settings.saveFolderPath, isDirectory: true)
        let url = FileNaming.uniqueURL(in: folder, base: FileNaming.takeBaseName(for: Date()))
        capture.startRecording(to: url)
        isRecording = true
        recordingStartedAt = Date()
        stopAtEndScheduled = false
        banner = nil
    }

    func stopRecording() {
        if countdown != nil { countdownTask?.cancel(); countdownTask = nil; countdown = nil; return }
        capture.stopRecording()
    }

    private func recordingFinished(url: URL, error: Error?, kept: Bool) {
        isRecording = false
        recordingStartedAt = nil
        if let error, !kept { banner = "Recording failed: \(error.localizedDescription)"; return }
        lastSavedURL = url
        lastVerticalURL = nil
        // A take cut short (disk full, device lost) is kept when playable, and the banner says why it stopped.
        let stopped = error.map { " (stopped early: \($0.localizedDescription))" } ?? ""
        banner = "Saved \(url.lastPathComponent)\(stopped)"
        let makeVertical = settings.makeVerticalCopy
        let dest = FileNaming.verticalURL(for: url)
        let offset = settings.cropOffset
        let mainsHz = self.mainsHz
        Task { @MainActor in
            // The file says what was really recorded, whatever the camera reported: warn when it would show.
            let recorded = await TakeInspector.inspect(url)
            let problems = [AntiFlicker.takeWarning(recordedFps: recorded.videoFps, mainsHz: mainsHz),
                            RecordedAudio.warning(recordedSampleRate: recorded.audioSampleRate)].compactMap { $0 }
            let note = stopped + (problems.isEmpty ? "" : ". Check: " + problems.joined(separator: "; "))
            if !problems.isEmpty, url == lastSavedURL { banner = "Saved \(url.lastPathComponent)\(note)" }
            guard makeVertical else { takeIsReady(url); return }
            do {
                try await VerticalExporter.export(source: url, to: dest, offset: offset)
                // A newer take may have been saved meanwhile: its state and banner win.
                if url == lastSavedURL {
                    lastVerticalURL = dest
                    banner = "Saved \(url.lastPathComponent) + vertical copy\(note)"
                }
            } catch {
                if url == lastSavedURL {
                    banner = "Saved \(url.lastPathComponent)\(note); vertical copy failed: \(error.localizedDescription)"
                }
            }
            takeIsReady(url)
        }
    }

    /// The take (and its vertical copy, when one is made) is on disk: show the preview if the setting is on.
    private func takeIsReady(_ url: URL) {
        guard TakePreview.shouldAutoOpen(take: url, latestTake: lastSavedURL, enabled: settings.showPreviewAfterRecording,
                                         busy: isRecording || countdown != nil, previewOpen: previewURL != nil)
        else { return }
        playLastTake()
    }

    // MARK: Take preview

    /// Plays the last take in the app: its vertical copy once that is finished, else the original.
    func playLastTake() {
        guard let take = lastSavedURL, !isRecording, countdown == nil else { return }   // never play into a take
        previewURL = TakePreview.fileToPlay(take: take, finishedVertical: lastVerticalURL)
        applyPause()
    }

    func closePreview() {
        guard previewURL != nil else { return }
        previewURL = nil
        engine.discardHeardSpeech()   // the mic heard the playback: those words are not George reading
        applyPause()
    }

    /// Loads a .txt / .md script: UTF-8, else the encoding the file declares or Foundation detects. Says why if not.
    func importScript(from url: URL) {
        do {
            let text: String
            if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
                text = utf8
            } else {
                var encoding = String.Encoding.utf8
                text = try String(contentsOf: url, usedEncoding: &encoding)
            }
            setScript(text)
        } catch {
            banner = "Couldn't import \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    /// Shows a message in the main window's banner.
    func report(_ message: String) { banner = message }

    /// Shows the last take (and its vertical copy) in Finder.
    func revealLastTake() {
        guard let take = lastSavedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([take] + (lastVerticalURL.map { [$0] } ?? []))
    }
    func dismissBanner() { banner = nil }
}

/// Debug aid for building replay fixtures. When the app is started with PROMPTER_DUMP_TRANSCRIPT=1 it appends
/// one JSON line {t, epoch, text} per partial result to ~/Movies/Prompter/transcript-<start time>.jsonl.
enum TranscriptDump {
    static let url: URL? = ProcessInfo.processInfo.environment["PROMPTER_DUMP_TRANSCRIPT"] == "1"
        ? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Movies/Prompter/transcript-\(Int(Date().timeIntervalSince1970)).jsonl")
        : nil

    static func append(t: Double, epoch: Int, text: String) {
        guard let url, var line = try? JSONSerialization.data(withJSONObject: ["t": t, "epoch": epoch, "text": text])
        else { return }
        line.append(contentsOf: Data("\n".utf8))
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }
}
