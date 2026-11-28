@preconcurrency import AVFoundation
import SwiftUI

/// Plays a saved take inside the app, with the standard player controls. The player is made when the sheet
/// appears and torn down when it goes away, so the file is not held open after the sheet closes.
struct TakePreviewSheet: View {
    let url: URL
    let onClose: () -> Void
    let onReveal: () -> Void
    @State private var player: AVPlayer?

    private var isVertical: Bool { url.deletingPathExtension().lastPathComponent.hasSuffix("-vertical") }

    var body: some View {
        VStack(spacing: 12) {
            Text(url.lastPathComponent).font(.headline)
            ZStack {
                Color.black
                if let player { TakePlayer(player: player) }
            }
            .frame(width: isVertical ? 360 : 720, height: isVertical ? 640 : 405)
            HStack {
                Button { onReveal() } label: { Label("Reveal in Finder", systemImage: "folder") }
                Spacer()
                Button("Close") { onClose() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .onAppear {
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
            player?.replaceCurrentItem(with: nil)   // releases the file
            player = nil
        }
    }
}

/// The AppKit take player (`TakePlayerNSView`, an `AVPlayerView`) in SwiftUI. Not SwiftUI's `VideoPlayer`, and no
/// AVKit import in this file: see `TakePlayerNSView` for why.
private struct TakePlayer: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> TakePlayerNSView {
        let view = TakePlayerNSView(frame: .zero)
        view.player = player
        return view
    }

    func updateNSView(_ nsView: TakePlayerNSView, context: Context) {
        nsView.player = player
    }

    static func dismantleNSView(_ nsView: TakePlayerNSView, coordinator: ()) {
        nsView.player = nil   // the view lets go of the player, and with it the file
    }
}
