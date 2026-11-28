/// The "Anti-flicker" setting: which mains frequency the lights run on.
public enum AntiFlickerSetting: String, Sendable, CaseIterable, Codable {
    /// From the Mac's region.
    case auto
    case hz60
    case hz50

    /// 60 Hz: George records in the US.
    public static let standard = AntiFlickerSetting.hz60
}

/// Keeps light flicker from rolling through the picture (pure maths; CaptureController applies it).
///
/// Mains-powered lights flicker at twice the mains frequency: 120 Hz on 60 Hz mains, 100 Hz on 50 Hz. A camera
/// reads its sensor row by row, so the flicker shows as horizontal bands. When the frame rate divides the flicker
/// frequency the bands stand still (and an exposure of whole flicker cycles removes them); otherwise they roll.
/// The take of 2026-11-28 was 25 fps under 60 Hz lights: 120 / 25 = 4.8, a band rolling at 5 Hz.
public enum AntiFlicker {
    /// One frame-rate range of a camera format (mirrors AVFrameRateRange). Fixed rates have `min == max`.
    public struct FrameRateRange: Equatable, Sendable {
        public var min: Double
        public var max: Double
        public init(min: Double, max: Double) { self.min = min; self.max = max }
    }

    /// One camera format (mirrors AVCaptureDevice.Format).
    public struct Format: Equatable, Sendable {
        public var width: Int
        public var height: Int
        public var ranges: [FrameRateRange]
        public init(width: Int, height: Int, ranges: [FrameRateRange]) {
            self.width = width; self.height = height; self.ranges = ranges
        }
    }

    /// Which frame duration to give the camera for the chosen rate. A camera only accepts the exact durations of
    /// a fixed-rate range, so at an end of a range the range's own duration is used.
    public enum Duration: Equatable, Sendable {
        /// The range's shortest frame duration (its highest rate).
        case rangeMax
        /// The range's longest frame duration (its lowest rate).
        case rangeMin
        /// 1 / fps, inside a range.
        case exact
    }

    public struct Choice: Equatable, Sendable {
        public var formatIndex: Int
        public var rangeIndex: Int
        /// The rate the camera is asked for (the camera's own figure when it is a fixed rate such as 29.97).
        public var fps: Double
        public var duration: Duration
        /// False when the camera offers no rate that stands still under these lights.
        public var isSteady: Bool
    }

    /// A rate within this fraction of another counts as that rate (29.97 for 30).
    static let tolerance = 0.005
    /// Bands that take longer than this many seconds per cycle do not read as rolling.
    static let slowestVisibleBeatHz = 0.5

    // MARK: Mains

    /// Regions with 60 Hz mains (ISO 3166 codes). Everything else is 50 Hz.
    static let sixtyHertzRegions: Set<String> = [
        "US", "CA", "MX", "BR", "CO", "VE", "PE", "EC", "CR", "PA", "GT", "HN", "SV", "NI", "DO", "CU", "HT", "PR",
        "BS", "BM", "KY", "BZ", "SR", "GY", "TT", "PH", "KR", "TW", "SA", "LR", "GU", "VI", "AS", "MP",
    ]

    /// Mains frequency for the setting. `regionCode` is the Mac's region (e.g. "US"), used by `.auto`; an unknown
    /// region counts as 60 Hz.
    public static func mainsHz(_ setting: AntiFlickerSetting, regionCode: String?) -> Double {
        switch setting {
        case .hz60: return 60
        case .hz50: return 50
        case .auto:
            guard let region = regionCode?.uppercased() else { return 60 }
            return sixtyHertzRegions.contains(region) ? 60 : 50
        }
    }

    // MARK: Frame rate

    /// How fast the bands roll, in cycles per second: the part of a flicker cycle the pattern slips each frame,
    /// times the frame rate. 0 when the frame rate divides the flicker frequency.
    public static func beatHz(fps: Double, mainsHz: Double) -> Double {
        guard fps > 0 else { return 0 }
        let cyclesPerFrame = 2 * mainsHz / fps
        return abs(cyclesPerFrame - cyclesPerFrame.rounded()) * fps
    }

    /// True when the bands stand still (or crawl too slowly to notice) at this frame rate.
    public static func isSteady(fps: Double, mainsHz: Double) -> Bool {
        fps > 0 && beatHz(fps: fps, mainsHz: mainsHz) < slowestVisibleBeatHz
    }

    /// Frame rates that divide the flicker frequency, most wanted first: 30 then 60 on 60 Hz mains (25, 50 on
    /// 50 Hz), then the slower ones a camera might be limited to, faster before slower (24, 20, 15 on 60 Hz).
    /// 25 is never used on 60 Hz mains while the camera offers one of these.
    public static func steadyFrameRates(mainsHz: Double) -> [Double] {
        let flicker = 2 * mainsHz
        return [4.0, 2, 5, 6, 8].map { flicker / $0 }
    }

    /// The camera format and frame rate to record with: the largest format that offers the most wanted steady
    /// rate (so 4K at 30 beats 1080p at 60; of equal sizes the first listed). When no format offers a steady rate,
    /// the largest format at its top rate, flagged `isSteady == false`. Nil when there is no usable format.
    public static func chooseFormat(_ formats: [Format], mainsHz: Double) -> Choice? {
        for fps in steadyFrameRates(mainsHz: mainsHz) {
            var best: Choice?
            var bestArea = -1
            for (i, format) in formats.enumerated() {
                guard let match = range(of: format, offering: fps) else { continue }
                let area = format.width * format.height
                if area > bestArea {
                    bestArea = area
                    // The camera's own figure decides: a fixed 30.14 is offered as "30" but still rolls.
                    best = Choice(formatIndex: i, rangeIndex: match.index, fps: match.fps, duration: match.duration,
                                  isSteady: isSteady(fps: match.fps, mainsHz: mainsHz))
                }
            }
            if let best { return best }
        }
        // Nothing steady: the largest format at its fastest rate.
        var fallback: Choice?
        var bestArea = -1
        for (i, format) in formats.enumerated() {
            guard let top = format.ranges.indices.max(by: { format.ranges[$0].max < format.ranges[$1].max }),
                  format.ranges[top].max > 0 else { continue }
            let area = format.width * format.height
            if area > bestArea {
                bestArea = area
                let fps = format.ranges[top].max
                fallback = Choice(formatIndex: i, rangeIndex: top, fps: fps, duration: .rangeMax,
                                  isSteady: isSteady(fps: fps, mainsHz: mainsHz))
            }
        }
        return fallback
    }

    /// The range of `format` that can run at `fps`, and how to ask for it. A range end within `tolerance` of the
    /// rate is taken as it is (29.97 for 30), because a camera refuses a duration it did not list.
    private static func range(of format: Format, offering fps: Double) -> (index: Int, fps: Double, duration: Duration)? {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= b * tolerance }
        if let i = format.ranges.firstIndex(where: { near($0.max, fps) }) { return (i, format.ranges[i].max, .rangeMax) }
        if let i = format.ranges.firstIndex(where: { near($0.min, fps) }) { return (i, format.ranges[i].min, .rangeMin) }
        if let i = format.ranges.firstIndex(where: { $0.min < fps && fps < $0.max }) { return (i, fps, .exact) }
        return nil
    }

    // MARK: Exposure

    /// Exposure times that take in whole flicker cycles (n / flicker frequency), shortest first, within the
    /// format's limits. With one of these the bands vanish instead of only standing still.
    ///
    /// Not applied by the Mac app: AVFoundation on macOS has no call to set a camera's exposure time (custom
    /// exposure is iOS only), so there the frame rate is the only control and the camera's own exposure decides.
    public static func steadyExposures(mainsHz: Double, minDuration: Double, maxDuration: Double) -> [Double] {
        let cycle = 1 / (2 * mainsHz)
        var result: [Double] = []
        var n = 1.0
        while n * cycle <= maxDuration * (1 + 1e-9) {
            if n * cycle >= minDuration { result.append(n * cycle) }
            n += 1
        }
        return result
    }

    /// The longest steady exposure that is not longer than `wanted`; the shortest steady one when `wanted` is
    /// shorter than a flicker cycle (a shorter exposure would band); nil when the format has none.
    public static func bestExposure(wanted: Double, mainsHz: Double, minDuration: Double, maxDuration: Double) -> Double? {
        let steady = steadyExposures(mainsHz: mainsHz, minDuration: minDuration, maxDuration: maxDuration)
        return steady.last(where: { $0 <= wanted * (1 + 1e-9) }) ?? steady.first
    }

    // MARK: Text

    /// "1920×1080 · 30 fps · Anti-flicker 60 Hz: frame rate only", shown next to the camera picker.
    public static func caption(width: Int, height: Int, fps: Double, mainsHz: Double) -> String {
        let state = isSteady(fps: fps, mainsHz: mainsHz) ? "frame rate only" : "not possible at \(rateText(fps)) fps"
        return "\(width)×\(height) · \(rateText(fps)) fps · Anti-flicker \(rateText(mainsHz)) Hz: \(state)"
    }

    /// What to tell George about a finished take whose real frame rate rolls under his lights; nil when it is fine
    /// or the rate could not be read (0).
    public static func takeWarning(recordedFps: Double, mainsHz: Double) -> String? {
        let fps = commonRate(recordedFps)
        guard fps > 0, !isSteady(fps: fps, mainsHz: mainsHz) else { return nil }
        return "recorded at \(rateText(fps)) fps: under \(rateText(mainsHz)) Hz lights a band rolls through the picture"
    }

    /// Frame rate for the vertical copy: the take's own, as a whole number (29.97 -> 30); 30 when unknown.
    public static func exportFrameRate(sourceFps: Double) -> Int {
        let rounded = commonRate(sourceFps).rounded()
        return rounded >= 1 && rounded <= 120 ? Int(rounded) : 30
    }

    /// A frame rate read from a file, as the usual rate it stands for. A file's rate is frames / duration, so a
    /// take with a few dropped frames reads 29.87 or 29.4 although the camera ran at 30: within 2% of a usual
    /// rate it is that rate. Anything else is left as measured.
    public static func commonRate(_ measured: Double) -> Double {
        let usual: [Double] = [24, 25, 30, 48, 50, 60, 120]
        guard let nearest = usual.min(by: { abs($0 - measured) < abs($1 - measured) }),
              abs(nearest - measured) <= nearest * 0.02 + 1e-9 else { return measured }
        return nearest
    }

    /// "30", "29.97", "12.5".
    static func rateText(_ value: Double) -> String {
        let hundredths = (value * 100).rounded()
        if hundredths.truncatingRemainder(dividingBy: 100) == 0 { return String(Int(hundredths / 100)) }
        let whole = Int(hundredths / 100), fraction = Int(hundredths) - whole * 100
        let digits = fraction % 10 == 0 ? String(fraction / 10) : (fraction < 10 ? "0\(fraction)" : String(fraction))
        return "\(whole).\(digits)"
    }
}
