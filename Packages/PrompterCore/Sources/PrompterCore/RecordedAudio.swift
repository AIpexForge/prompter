/// The sound written into a take. The speech recognizer listens to its own 16 kHz mono feed; the file must not
/// inherit that (the take of 2026-11-28 did: AAC 16 kHz mono at 46 kbit/s).
public enum RecordedAudio {
    public struct Settings: Equatable, Sendable {
        public var sampleRate: Double
        public var channels: Int
        public var bitRate: Int
    }

    /// AAC at 48 kHz, with the mic's channel count kept to mono or stereo: 128 kbit/s mono, 192 kbit/s stereo.
    public static func settings(inputChannels: Int?) -> Settings {
        let channels = min(max(inputChannels ?? 1, 1), 2)
        return Settings(sampleRate: 48_000, channels: channels, bitRate: channels == 1 ? 128_000 : 192_000)
    }

    /// What to tell George about a finished take whose sound is below 44.1 kHz; nil when it is fine or unreadable (0).
    public static func warning(recordedSampleRate: Double) -> String? {
        guard recordedSampleRate > 0, recordedSampleRate < 44_100 else { return nil }
        return "audio recorded at \(AntiFlicker.rateText(recordedSampleRate / 1000)) kHz instead of 48 kHz"
    }
}
