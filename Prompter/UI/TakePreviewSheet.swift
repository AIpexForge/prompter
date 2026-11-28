@preconcurrency import AVFoundation
import AVKit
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
                if let player { VideoPlayer(player: player) }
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
