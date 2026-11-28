import Foundation

/// Which file the in-app preview plays, and when it opens by itself after a take.
public enum TakePreview {
    /// The 9:16 copy once its export has finished and the file is there (while the export runs, the file on disk
    /// is incomplete), otherwise the original take.
    public static func fileToPlay(take: URL, finishedVertical: URL?,
                                  exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL {
        if let vertical = finishedVertical, exists(vertical) { return vertical }
        return take
    }

    /// Open the preview by itself when "Show preview after recording" is on, nothing is recording or counting
    /// down, `take` is still the newest take (a slow export of an older take must not pop up later), and no preview
    /// is open already (one George opened while the vertical copy was exporting is left playing).
    public static func shouldAutoOpen(take: URL, latestTake: URL?, enabled: Bool, busy: Bool, previewOpen: Bool = false) -> Bool {
        enabled && !busy && !previewOpen && take == latestTake
    }
}
