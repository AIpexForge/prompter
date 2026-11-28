import AppKit
@preconcurrency import AVFoundation
import AVKit

/// AppKit player for a saved take: AVKit's `AVPlayerView` with its standard controls (play/pause, scrubber, volume).
///
/// Deliberately AppKit only. This file must not import SwiftUI and the app must not use SwiftUI's `VideoPlayer`:
/// that view lives in the `_AVKit_SwiftUI` overlay and aborts ("failed to demangle superclass of VideoPlayerView")
/// in an app that has not loaded AVKit.framework, which is what happened when nothing but `VideoPlayer` used AVKit.
/// Naming `AVPlayerView` here is also what makes the linker keep AVKit.framework (AVKitGuardTests checks both).
final class TakePlayerNSView: NSView {
    private let playerView: AVPlayerView

    override init(frame frameRect: NSRect) {
        playerView = AVPlayerView(frame: NSRect(origin: .zero, size: frameRect.size))
        super.init(frame: frameRect)
        playerView.controlsStyle = .inline   // the video keeps its aspect ratio (videoGravity default)
        playerView.autoresizingMask = [.width, .height]
        addSubview(playerView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("TakePlayerNSView is made in code") }

    /// The player shown by the view. Set it to nil when the preview closes, so the view lets go of the file.
    var player: AVPlayer? {
        get { playerView.player }
        set { if playerView.player !== newValue { playerView.player = newValue } }
    }
}
