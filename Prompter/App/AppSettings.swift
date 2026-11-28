import Foundation
import Observation
import PrompterCore

/// User preferences, persisted in UserDefaults. Injected `defaults` makes it testable.
@MainActor @Observable
final class AppSettings {
    private let defaults: UserDefaults

    var cameraID: String? { didSet { defaults.set(cameraID, forKey: "cameraID") } }
    var micID: String? { didSet { defaults.set(micID, forKey: "micID") } }
    var fontSize: Double { didSet { defaults.set(fontSize, forKey: "fontSize") } }
    var textColorHex: String { didSet { defaults.set(textColorHex, forKey: "textColorHex") } }
    var highlightColorHex: String { didSet { defaults.set(highlightColorHex, forKey: "highlightColorHex") } }
    var backgroundColorHex: String { didSet { defaults.set(backgroundColorHex, forKey: "backgroundColorHex") } }
    var backgroundOpacity: Double { didSet { defaults.set(backgroundOpacity, forKey: "backgroundOpacity") } }
    var lookAheadCount: Int { didSet { defaults.set(lookAheadCount, forKey: "lookAheadCount") } }
    var pauseAfter: Double { didSet { defaults.set(pauseAfter, forKey: "pauseAfter") } }
    var silenceThresholdDBFS: Double { didSet { defaults.set(silenceThresholdDBFS, forKey: "silenceThresholdDBFS") } }
    var countdownSeconds: Int { didSet { defaults.set(countdownSeconds, forKey: "countdownSeconds") } }
    var makeVerticalCopy: Bool { didSet { defaults.set(makeVerticalCopy, forKey: "makeVerticalCopy") } }
    var cropOffset: Double { didSet { defaults.set(cropOffset, forKey: "cropOffset") } }
    var hoverPauses: Bool { didSet { defaults.set(hoverPauses, forKey: "hoverPauses") } }
    var stopAtEnd: Bool { didSet { defaults.set(stopAtEnd, forKey: "stopAtEnd") } }
    var showPreviewAfterRecording: Bool { didSet { defaults.set(showPreviewAfterRecording, forKey: "showPreviewAfterRecording") } }
    /// Mains frequency of the room lights; decides the camera's frame rate (see `AntiFlicker`).
    var antiFlicker: AntiFlickerSetting { didSet { defaults.set(antiFlicker.rawValue, forKey: "antiFlicker") } }
    var followMode: FollowMode { didSet { defaults.set(followMode.rawValue, forKey: "followMode") } }
    var wordsPerMinute: Double { didSet { defaults.set(wordsPerMinute, forKey: "wordsPerMinute") } }
    var saveFolderPath: String { didSet { defaults.set(saveFolderPath, forKey: "saveFolderPath") } }
    var scriptText: String { didSet { defaults.set(scriptText, forKey: "scriptText") } }

    static let defaultScript = """
    I built my own teleprompter in one weekend with Claude Code. \
    It listens to me on device, follows my voice, and stops when I stop. Here is how it works.
    """

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cameraID = defaults.string(forKey: "cameraID")
        micID = defaults.string(forKey: "micID")
        fontSize = defaults.object(forKey: "fontSize") as? Double ?? 34
        textColorHex = defaults.string(forKey: "textColorHex") ?? "#FFFFFF"
        highlightColorHex = defaults.string(forKey: "highlightColorHex") ?? "#FFD60A"
        backgroundColorHex = defaults.string(forKey: "backgroundColorHex") ?? "#000000"
        backgroundOpacity = defaults.object(forKey: "backgroundOpacity") as? Double ?? 0.85
        lookAheadCount = defaults.object(forKey: "lookAheadCount") as? Int ?? 4
        pauseAfter = defaults.object(forKey: "pauseAfter") as? Double ?? 1.2
        silenceThresholdDBFS = defaults.object(forKey: "silenceThresholdDBFS") as? Double ?? -45
        countdownSeconds = defaults.object(forKey: "countdownSeconds") as? Int ?? 3
        makeVerticalCopy = defaults.object(forKey: "makeVerticalCopy") as? Bool ?? true
        cropOffset = defaults.object(forKey: "cropOffset") as? Double ?? 0
        hoverPauses = defaults.object(forKey: "hoverPauses") as? Bool ?? true
        stopAtEnd = defaults.object(forKey: "stopAtEnd") as? Bool ?? false
        showPreviewAfterRecording = defaults.object(forKey: "showPreviewAfterRecording") as? Bool ?? true
        antiFlicker = AntiFlickerSetting(rawValue: defaults.string(forKey: "antiFlicker") ?? "") ?? .standard
        followMode = FollowMode(rawValue: defaults.string(forKey: "followMode") ?? "") ?? .voice
        wordsPerMinute = defaults.object(forKey: "wordsPerMinute") as? Double ?? 150
        saveFolderPath = defaults.string(forKey: "saveFolderPath")
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Prompter").path
        scriptText = defaults.string(forKey: "scriptText") ?? Self.defaultScript
    }

    var followConfig: FollowEngine.Config {
        var c = FollowEngine.Config()
        c.lookAheadCount = lookAheadCount
        c.pauseAfter = pauseAfter
        c.silenceThresholdDBFS = silenceThresholdDBFS
        c.wordsPerMinute = wordsPerMinute
        return c
    }
}
