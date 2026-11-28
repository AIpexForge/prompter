@preconcurrency import AVFoundation

/// Reads back what a finished take really contains. The camera can report one frame rate and deliver another
/// (the take of 2026-11-28 was 25 fps with 30 set, and its sound was 16 kHz), so the file is the evidence.
enum TakeInspector {
    struct Recorded: Sendable {
        /// Frames per second of the video track; 0 when it could not be read.
        var videoFps = 0.0
        /// Sample rate of the audio track in Hz; 0 when there is none or it could not be read.
        var audioSampleRate = 0.0
    }

    static func inspect(_ url: URL) async -> Recorded {
        let asset = AVURLAsset(url: url)
        var recorded = Recorded()
        if let video = try? await asset.loadTracks(withMediaType: .video).first,
           let rate = try? await video.load(.nominalFrameRate) {
            recorded.videoFps = Double(rate)
        }
        // An audio track's time scale is its sample rate.
        if let audio = try? await asset.loadTracks(withMediaType: .audio).first,
           let scale = try? await audio.load(.naturalTimeScale) {
            recorded.audioSampleRate = Double(scale)
        }
        return recorded
    }
}
